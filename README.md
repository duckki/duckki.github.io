# Love Formal

Source for [duckki.github.io](https://duckki.github.io/), a personal Jekyll blog about software engineering, programming languages, program analysis, and formal verification.

## Local development

The repository uses direct, locked Jekyll, Minima, and plugin dependencies. The
publishing workflow builds the site itself instead of using GitHub Pages' bundled
Jekyll environment.

1. Install Ruby from `.ruby-version` and Node.js from `.nvmrc`.
2. Install dependencies with `bundle install` and `npm ci`.
3. Start the site with `bundle exec jekyll serve --livereload`.
4. Open <http://127.0.0.1:4000/>.

Drafts belong in `_drafts/`. Preview them with:

```sh
bundle exec jekyll serve --drafts --livereload
```

Local notes that should never be published belong in `.scratch/`.

## Rich content

Use GitHub-style dollar delimiters for math. Put display math between `$$`
delimiters on their own lines; inline math can use `$...$`.

Use a fenced `mermaid` code block for diagrams. MathJax and Mermaid are loaded
only on pages that contain the corresponding notation.

## Checks

```sh
npm run lint
npm test
JEKYLL_ENV=production bundle exec rake test
git diff --check
```

The test task runs unit tests, builds production HTML, validates internal links and
GraphQL highlighting, and checks analytics in production and development builds.
Production pages must contain the analytics beacon exactly once; development
pages must not contain it. Test helpers and fixtures are excluded from the site.

`npm test` checks inline/display math, macros, error handling, and linter
compatibility. A temporary scoped override selects patched KaTeX 0.18.2 for the
linter's math extension. Remove it when that extension supports a patched version
directly. This does not change the site's MathJax renderer.

`bundle exec rake links` additionally checks external links. The monthly link-check
workflow limits request concurrency and retries transient failures twice with
backoff. Persistent failures and broken links still fail the check.

Security checks also run weekly and on pushes that change dependencies:

```sh
npm run audit
bundle exec bundler-audit check --update
```

The npm check includes development tooling, reports all severities, and fails on
moderate or higher findings. The Ruby check fails on any reported gem advisory.
These checks use current advisory databases and are separate from deterministic
site validation. Dependabot checks for dependency updates weekly.

Actions are pinned to upstream commit SHAs, with version comments maintained by
Dependabot. If installed, run `actionlint` when editing workflow files; unit tests
also verify the action pins, timeouts, credential settings, and deployment gates.

## Publishing

No pull request is required. Work on a branch, push it, and wait for the GitHub
Actions checks **Content quality** and **Build and validate** to pass. Then
fast-forward `main` to that exact tested commit and push `main`. Branch protection
requires those checks for administrators too; force-pushes and branch deletion
are disabled. If `main` advances, incorporate it into the working branch and
rerun CI before publishing.

Branch pushes and pull requests validate the site without deploying it. Only
`main` publishes the generated artifact through GitHub Pages. Deployments are
restricted to `main` both in the workflow and the Pages environment. Monitor the
deployment and verify the live site after publishing.
