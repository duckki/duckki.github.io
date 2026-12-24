import assert from "node:assert/strict";
import { test } from "node:test";
import { lint } from "markdownlint/promise";
import { micromark } from "micromark";
import { math, mathHtml } from "micromark-extension-math";

function render(source, options = {}) {
  return micromark(source, {
    extensions: [math()],
    htmlExtensions: [mathHtml({ throwOnError: true, trust: false, ...options })],
  });
}

test("the math extension renders inline math with the patched KaTeX", () => {
  const output = render("A formula: $x^2 + y^2 = z^2$.\n");
  assert.match(output, /class="math math-inline"/);
  assert.match(output, /class="katex"/);
  assert.match(output, /<annotation encoding="application\/x-tex">x\^2 \+ y\^2 = z\^2<\/annotation>/);
  assert.doesNotMatch(output, /katex-error/);
});

test("display math supports fractions, roots, and aligned equations", () => {
  const expression = String.raw`\begin{aligned} f(x) &= \frac{1}{1+x^2} \\ g(x) &= \sqrt{1+x} \end{aligned}`;
  const output = render(`$$\n${expression}\n$$\n`);
  assert.match(output, /class="math math-display"/);
  assert.match(output, /class="katex-display"/);
  assert.match(output, /<math\b[^>]*display="block"/);
  assert.doesNotMatch(output, /katex-error/);
});

test("the extension still passes custom macros to KaTeX", () => {
  const output = render(String.raw`$x \in \R$`, {
    macros: { "\\R": "\\mathbb{R}" },
  });
  assert.match(output, /class="katex"/);
  assert.doesNotMatch(output, /katex-error/);
});

test("invalid math still respects throwOnError", () => {
  assert.throws(
    () => render(String.raw`$\notARealCommand{x}$`),
    /Undefined control sequence/,
  );
});

test("currency and math inside code remain ordinary Markdown", () => {
  const output = render("The amount is $5.\n\n`$x$`\n");
  assert.match(output, /The amount is \$5\./);
  assert.match(output, /<code>\$x\$<\/code>/);
  assert.doesNotMatch(output, /class="katex"/);
});

test("the current linter accepts inline and display math together", async () => {
  const source = [
    "# Math support",
    "",
    "An inline formula: $x^2 + y^2 = z^2$.",
    "",
    "$$",
    String.raw`\frac{1}{1+x^2}`,
    "$$",
    "",
  ].join("\n");
  const result = await lint({
    strings: { "math.md": source },
    config: { default: true, MD013: false },
  });
  assert.deepEqual(result["math.md"], []);
});
