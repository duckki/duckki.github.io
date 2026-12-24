---
layout: post
title: "Analyzing Anthropic’s Rattle"
date: 2026-12-23 00:00:00 -0800
description: "How Rattle integrates AnTT contracts into a Rust-like language, how much Rust MIR fits into Rattle, and where borrowing and execution safety diverge."
tags:
  - Rust
  - Lean
  - Formal methods
  - Programming languages
---

<!-- cspell:words AnTT RefinedRust Rocq RustBelt rustc reborrow reborrows Verus Vermilion Miri Mathlib vstd usize elem gname -->

If Rust and Lean got married and had twins, I'd expect them to look a lot like
[Rattle][rattle] and [AnTT][antt].

Rust checks ownership and borrowing at compile time. In `unsafe` code,
the programmer must justify operations such as dereferencing a raw pointer.
[Lean]({% post_url 2026-10-15-rust-engineer-guide-to-lean %}) is a functional
programming language and proof assistant that can check such arguments
against a formal model of the program.

Anthropic developed Rattle, a Rust-like systems language, together with
AnTT, its proof assistant. AnTT uses cubical type theory, a newer foundation
than the one Lean uses. The research behind it goes back [at least a decade][cubical].

How deep does the resemblance to Rust go? Can Rattle express everything
Rust can? Do the two languages agree on which programs are safe?

I started [rattle-lean][project] to investigate. I [ported Rattle's
execution model and safety judgment][port] from AnTT to Lean, then
formalized Rust-style typing and borrowing in the same model.

## How Rattle integrates AnTT

Rattle accepts [AnTT expressions][guide] directly in function signatures.
Compare how three systems specify a mutable borrow of a vector element.

### Rattle + AnTT

```rust
#[total]
pub fn at_mut(&mut self, i: usize) -> &mut T
    requires { i < length self.old }
    ensures is_element { specs.IsAt self.old i result.old }
    ensures writes_back { self.new ≡ specs.set self.old i result.new }
{
    unsafe { &mut *self.buffer.as_ptr().add(i) }
}
```

- In [Rattle's vector implementation][at-mut], `requires` and `ensures`
  give AnTT access to the arguments, result, and initial and final states.
- `specs.set` is an ordinary AnTT definition.

### Rust + Verus

```rust
use vstd::prelude::*;

verus! {
    fn vec_index_mut<T>(v: &mut Vec<T>, i: usize) -> (elem: &mut T)
        requires i < v.len(),
        ensures
            *elem == old(v)@[i as int],
            final(v)@ == old(v)@.update(i as int, *final(elem)),
    {
        &mut v[i]
    }
}
```

- Rust [tokenizes the input][tokens] before the [`verus!` macro][macro]
  parses Verus's grammar. This [adapted example][verus] uses vector indexing.
- [Vermilion] lets you prove Verus obligations in separate Lean files.

### Rust + RefinedRust

```rust
#[rr::params("items" : "list (bor {math_type T})", "vec_loan" : "gname")]
#[rr::args("(#items, vec_loan)", "k")]
#[rr::requires("k < length items")]
#[rr::exists("elem_loan")]
#[rr::returns("(items !!! k, elem_loan)")]
#[rr::ensures(#iris "Res vec_loan (<[k := *elem_loan]> items)")]
unsafe fn get_unchecked_mut<'a>(&'a mut self, index: usize) -> &'a mut T {
    unsafe {
        let ptr = self.buf.ptr().add(index);
        &mut *ptr
    }
}
```

- In this adaptation of the [vector case study][refined], Rust attributes
  carry quoted expressions in Rocq, a proof assistant.
- [RefinedRust's frontend][frontend] reads the attributes and compiler
  output to generate Rocq specifications and proof templates. Definitions
  and handwritten proofs live in Rocq modules.

Try writing `lean! { ∀ ... }` in Rust. The tokenizer rejects `∀` before
the macro sees it. Rattle and AnTT were designed together. The compiler
recognizes AnTT syntax and binds expressions to the surrounding Rattle
function's typed arguments and result.

## Rattle's expressiveness

The signatures look familiar. Can we translate the function bodies too?

I tested this at the level of MIR, the compilers' mid-level intermediate
representation. [lean-miri] supplies the Lean data types for Rust MIR.
I wrote [`embedCrate`][embedding] to translate functions in that
representation into Rattle typed bodies.

<svg viewBox="0 0 540 354" width="100%" style="display:block; max-width:28em; margin:1.25em auto" role="img" aria-labelledby="mir-title mir-desc" xmlns="http://www.w3.org/2000/svg">
  <title id="mir-title">Translating Rust MIR into Rattle typed bodies</title>
  <desc id="mir-desc">rustc produces runtime MIR. Given that MIR in lean-miri's data types, my embedCrate translator builds Rattle typed bodies. Rattle's lowering rules produce execution MIR. My graph function recovers the Rust control-flow graph.</desc>
  <g fill="#272727" stroke="#787878" stroke-width="1.5">
    <rect x="8" y="8" width="180" height="64" rx="7"/>
    <rect x="282" y="8" width="250" height="64" rx="7"/>
    <rect x="129" y="152" width="282" height="50" rx="7" stroke="#4ec9b0"/>
    <rect x="6" y="300" width="253" height="46" rx="7"/>
    <rect x="281" y="300" width="253" height="46" rx="7"/>
  </g>
  <path d="M188 40H276 M407 72V83H270V94 M270 133V146 M270 202V227H132V239 M132 282V294 M270 227H408V239 M408 282V294" fill="none" stroke="#a0a0a0" stroke-width="2"/>
  <path d="M282 40l-10 -5v10z M270 152l-5 -10h10z M132 300l-5 -10h10z M408 300l-5 -10h10z" fill="#a0a0a0"/>
  <g text-anchor="middle" font-family="system-ui,sans-serif" font-size="19" fill="#ddd">
    <text x="98" y="47">Rust source</text>
    <text x="407" y="34">Runtime Rust MIR</text>
    <text x="407" y="57" font-size="16" fill="#bbb">in lean-miri's data types</text>
    <text x="270" y="184" fill="#4ec9b0">Rattle typed bodies</text>
    <text x="132" y="330">Rattle execution MIR</text>
    <text x="408" y="330">Rust control-flow graph</text>
    <g font-size="18" fill="#9cdcfe">
      <text x="234" y="30">rustc</text>
      <text x="270" y="109">My translator</text>
      <text x="270" y="129" font-family="monospace">embedCrate</text>
      <text x="132" y="253">Rattle's</text>
      <text x="132" y="275">lowering rules</text>
      <text x="408" y="253">My graph</text>
      <text x="408" y="275">extractor</text>
    </g>
  </g>
</svg>

I proved the following [embedding theorem][crate] in Lean. Every Rust
runtime MIR body admitted by the translator's input conditions embeds
into Rattle's typed body IR, which Rattle's own rules then lower to
execution MIR.

```lean
open Miri.MIR Rattle Rust Rust.Structural Rust.Embedding in
theorem Rust.Structural.crate_embedding :
  ∀ (c : Array Miri.MIR.Body) (env : Nat → Interface),
    (∀ b ∈ c, runtime b = true)
    → ∃ (typed : TypedBody.Module) (lowered : List Language.Function),
        embedCrate c env = some typed
        ∧ typed.first = c.size
        ∧ typed.items.length = c.size
        ∧ lowered.length = c.size
        ∧ typed.lower = lowered.map some
        ∧ ∀ i src,
            c[i]? = some src
            → let e := {env i with first := c.size}
              ∃ item,
                typed.items[i]? = some item
                ∧ item.pc = some src.argumentCount
                ∧ embed e src = some item.body
                ∧ LocalHomes e src item.body
                ∧ PreservesBlocks e src item.body
                ∧ PreservesSites e src item.body
                ∧ PreservesReports src item.body
                ∧ CallSlots e src item.body
                ∧ graph item.body = some (sourceGraph src)
```

**The theorem suggests that Rattle's IR is as expressive as Rust's IR
for runtime control flow.** Lowering succeeds for any choice of call
signatures and layouts. The last equation says we can recover each Rust
control-flow graph from the corresponding Rattle typed body alone.

The [`runtime` guard][guard] checks the source phase and shape, excluding
coroutines that still contain `Yield`, for example. I expect the embedding
to cover all runtime MIR emitted by rustc, but haven't proved completeness.
The proof establishes structural preservation. Behavioral fidelity still
requires [review][differences].

A [second theorem][erasures] shows what lowering erases. Copying and
moving the same local produce identical execution MIR. So do borrowing
a place and taking its address. That simplifies functional verification.
A proof about the value a function returns can handle a copy and a move
in one case. But how do we check whether the function can use the local again?

## Rattle's semantics

I kept Rattle's execution model fixed and [recorded the source accesses
separately][projection]. In Lean, I defined Rust-style `WellTyped` and
[`BorrowSafe`][borrow] judgments over the Rattle MIR bodies and those
source facts. I then compared them with Rattle's `Checker.Safe` judgment
on the same bodies.

### A shared reborrow that Rust rejects

```rust
fn last_child(x: &mut bool) -> bool {
    let child = &*x;
    *x = true;
    *child
}
```

Rust 1.100.1 rejects [this function][rust-fixture] with [E0506][e0506].
The shared reborrow `child` must remain live through the final read.
While it's live, Rust forbids the write through `x`.

Rust rejects this function before emitting runtime MIR. I [built the
Rattle MIR body by hand][fixture] and used synthetic Rust MIR to supply
the same sequence of source accesses. Moving the read before the write
gave me a control case that [rustc accepted][accepted].

### Borrow safety vs. execution safety

Both bodies satisfy `WellTyped`. The [safety judgments diverge][comparison]
when the write comes first.

| Check | Write first | Read first |
| --- | --- | --- |
| Rust 1.100.1 | E0506 | Accepts |
| `BorrowSafe` | No | Yes |
| `Checker.Safe` | Yes | Yes |

**Borrow safety** requires a valid lifetime for the shared loan. End it
before the write and the final read loses its permission. Keep it live
through the read and it blocks the write.

**Execution safety** in Rattle follows from one writable permission for
the Boolean. Both pointers reach the same byte. The proof uses that
permission for both accesses.

### What I proved in Lean

The [compatibility theorem][compat] and the [counterexample][witness]
establish an asymmetric relationship. Here's the result in shorthand.

```text
WellTyped ∧ ValidInputs ∧ SoundCalls ∧ BorrowSafe
    ⟹ Checker.Safe

Checker.Safe ⇏ BorrowSafe
```

**Forward.** For a well-typed body with valid inputs and sound call
contracts, borrow safety implies safety at function entry. The theorem
assumes Rattle's ownership laws and covers single-threaded partial
correctness with no outstanding obligations.

**Reverse.** The write-first body satisfies `Checker.Safe` at a realizable
entry state. The proof rules out every possible `BorrowSafe` witness for
the same body and source accesses.

Extending entry safety to a [whole-program no-fault guarantee][adequacy]
requires [world and frame assumptions][triple], proofs for all linked
functions, and an initialized invocation.

**How much safe Rust do these judgments cover?** Over a few days, I
extended `WellTyped` and `BorrowSafe` as far as my time and token budget
allowed. [Tests on MIR emitted by rustc][coverage-tests] cover a range of
cases, including nested reborrows, slice updates, and ownership transfers
in recursive data structures. I haven't proved that every safe Rust
program accepted by rustc satisfies both judgments.

### The research behind Rattle

[Rattle credits][lineage] RustBelt for its lifetime logic and its account
of ownership and sharing. [RustBelt's proof of `Cell::set`][RustBelt]
justifies mutation through a shared `&Cell<T>` using the sharing rules
specific to `Cell`. The counterexample above uses an ordinary `&bool`.

Rattle draws on MiniRust and Miri for execution semantics and CompCert for
compiler verification. The [program proofs and verified native backends][workflow]
meet at MIR. The [research preview][trust] trusts the source frontend and
limits its native guarantee to verified builds without foreign code under
its model of x86-64 Linux.

<details markdown="1">
<summary>How precise can a static borrow checker be?</summary>

The [Borrow Calculus prototype][calculus] accepted some programs that
the rustc checkers in its evaluation rejected, including one that drops a
`RefCell` after dropping its borrow guard. I used the paper's [linked-list
cursor][cursor] to test `BorrowSafe`.

</details>

## What Rust can learn from Rattle

**Make proof-language contracts part of Rust signatures.** I'd like to
use Lean and Mathlib directly in a signature, with typed access to arguments,
results, and the initial and final values of borrowed data.

**Specify Rust execution separately from static borrowing.** One route
is to extend [Radium][radium], RefinedRust's byte-level execution model
with a [rustc frontend][frontend]. Another is to adopt Rattle's lowering
strategy while retaining Rust's rules for layout, provenance, aliasing,
and unwinding.

Either route would let us repeat my experiment directly on Rust MIR.
A checker or a handwritten proof could supply the loan witness for
`BorrowSafe`. We could then establish when that evidence guarantees
safe execution under Rust's own semantics.

What impresses me most about Rattle and AnTT is how the design holds
together. A programmer writes a contract in a function signature. The
proof of that contract and the compiler's proof about the generated
machine code meet at the same MIR.

Anthropic drew on decades of research to build a systems language and a
powerful proof assistant together from first principles. The goal of verifying
programs from their specifications down to native code shaped both designs.

<details markdown="1">
<summary>Porting AnTT computation trees to Lean</summary>

AnTT uses a potentially infinite tree to describe how a computation can
unfold. In [the Lean port][tree], I represent the tree by what you can
observe up to any finite depth. Looking one step deeper has to agree
with everything you already saw. I proved the observation laws in Lean
and [compared observations][checks] of a branching tree in both systems.
This was a way to port the definitions I needed. A general translation
of cubical proofs would be a different project.

</details>

<details markdown="1">
<summary>Where AI fits into Rattle and AnTT</summary>

Anthropic designed [AnTT][antt] with large, agent-assisted verification
projects in mind. The release includes [agent skills][skills] for both
tools. Anthropic also describes [using agents to audit Rattle][audit].

</details>

*Research snapshot, December 24, 2026. [Rattle `3237c14`][rattle] and
[rattle-lean `23617db`][project].*

[cubical]: https://arxiv.org/abs/1611.02108
[lineage]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/RELATED_WORK.md
[calculus]: https://arxiv.org/html/2612.35978v1#S4.SS2
[coverage-tests]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/docs/rust-compatibility.md#tests-on-compiler-output
[cursor]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/docs/rust-compatibility.md#linked-list-cursor
[rust-fixture]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/tests/rust/borrow.rs#L155
[triple]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/Rattle/Logic/Checker/Proofs.lean#L16-L29
[tree]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/Rattle/AnTT/M.lean
[skills]: https://github.com/anthropics/rattle/tree/3237c1496bb7566637d2bacf51c67d8c984d4e56/skills
[audit]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/docs/THREAT_MODEL.md#testing
[rattle]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/README.md#overview

[antt]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/antt/README.md
[guide]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/docs/GUIDE.md
[at-mut]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/third_party/nomicon/tests/programs/vec/vec/src/lib.rt#L77-L84
[workflow]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/README.md#how-it-works
[trust]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/docs/THREAT_MODEL.md
[verus]: https://verus-lang.github.io/verus/guide/mutable-references.html#more-examples
[macro]: https://verus-lang.github.io/verus/guide/verus_macro_intro.html
[refined]: https://plv.mpi-sws.org/refinedrust/paper-refinedrust.pdf#page=10
[frontend]: https://plv.mpi-sws.org/refinedrust/paper-refinedrust.pdf#page=19
[radium]: https://plv.mpi-sws.org/refinedrust/paper-refinedrust.pdf#page=13
[RustBelt]: https://plv.mpi-sws.org/rustbelt/popl18/paper.pdf#page=26
[tokens]: https://doc.rust-lang.org/reference/macros.html#macro-invocation
[Vermilion]: https://github.com/ilyasergey/vermilion
[lean-miri]: https://github.com/proofs-rs/lean-miri/blob/main/STATUS.md
[e0506]: https://doc.rust-lang.org/error_codes/E0506.html
[project]: https://github.com/duckki/rattle-lean/tree/23617db78e143c38031db79d24052a50c0e10f64
[port]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/docs/logic-audit.md
[checks]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/docs/plan.md#independent-validation-of-anttm
[embedding]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/docs/rust-embedding.md#theorems-and-scope
[erasures]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/Rust/Correctness/Embedding.lean#L112-L118
[crate]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/Rust/Correctness/Embedding.lean#L89-L110
[guard]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/Rust/Translation/Structural.lean#L651
[differences]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/docs/rust-embedding.md#semantic-discrepancies-and-remaining-obligations
[comparison]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/docs/rust.md#last-use-across-locals
[witness]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/tests/Checks/Resources.lean#L2340-L2354
[fixture]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/tests/Checks/Resources.lean#L2005-L2155
[accepted]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/tests/rust/Borrow.lean.in#L69
[compat]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/Rust/Correctness/Compatibility.lean#L17-L28
[adequacy]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/Rust/Proofs/Adequacy.lean#L20
[projection]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/docs/rust-coverage.md#from-open-mir-to-borrowsafe
[borrow]: https://github.com/duckki/rattle-lean/blob/23617db78e143c38031db79d24052a50c0e10f64/Rust/BorrowSafety/Function.lean#L794
