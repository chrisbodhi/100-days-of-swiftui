# MarkdownWasm

Markdown → HTML in the browser with [GMSetzer](https://github.com/kerker00/GMSetzer)
compiled by **Embedded Swift** to WebAssembly. The page fetches Markdown from an
API (GitHub's REST API by default) and renders it client-side; there is no server code.

![Demo rendering GMSetzer's README fetched from the GitHub API](screenshot.png)

## Verdict: does GMSetzer work with Embedded Swift?

**Yes, with a small patch.** Tested 4 December 2026 with **Swift 6.4.3** (released
19 November 2026, the latest at the time of testing) and its official Wasm SDK
(`swift-6.4.3-RELEASE_wasm-embedded`), against GMSetzer **v1.0.0**.

| Check | Result |
| --- | --- |
| GMSetzer 1.0.0 builds unmodified for `wasm-embedded` | **No**: key-path literals are not allowed in Embedded Swift |
| After the patch (key paths → closures, 10 call sites in 7 files) | All six modules build |
| Links into a Wasm executable | Yes, once `libswiftUnicodeDataTables.a` is linked (see below) |
| CommonMark 0.31.2 spec, in Wasm | **652 / 652** exact |
| GFM 0.29 spec, in Wasm | **672 / 672** exact |
| Wasm vs. native build, same code, all 1,324 examples × 4 modes | **Byte-identical** |
| Optional extensions (footnotes, alerts, callouts, math, front matter) | Work; identical to native |
| Real browser (headless Chromium), real API fetch | Works |
| Module size | 1,178,550 bytes; ≈ 420 KB gzip -9 |
| Speed: 100 KB GFM document, parse + render | ≈ 25 ms median in Node 22 (V8); native Linux ≈ 20 ms (rough comparison) |
| JavaScript imports required | One: `wasi_snapshot_preview1.random_get` (Swift hash seeding), shimmed with `crypto.getRandomValues` |

Why it goes well: GMSetzer imports nothing outside the standard library (no Foundation),
uses no existentials or protocols, and represents its extension API with structs and
closures. These are all things Embedded Swift supports. Untyped `throws` in its public API
also works under 6.4.3.

### What it took

1. **Key paths** (library side). Embedded Swift rejects key-path expressions
   (`cannot use key path in embedded Swift`). GMSetzer uses them only as
   `.map(\.property)`; [`patches/gmsetzer-1.0.0-embedded.patch`](patches/gmsetzer-1.0.0-embedded.patch)
   rewrites each as `.map { $0.property }`. No behavior change: the native build of the
   patched code produces the same output, and the spec suites pass. A good candidate to upstream.
2. **Unicode tables** (consumer side). GMSetzer uses `String`/`Character` Unicode
   operations (normalization, grapheme breaking). In Embedded Swift their data lives in
   `libswiftUnicodeDataTables.a`, which the SDK's toolset does not link by default; without
   it the link fails with `undefined symbol: _swift_stdlib_getNormData` and similar.
   `Package.swift` adds `.linkedLibrary("swiftUnicodeDataTables")`.
3. **Pitfall: globals in `main.swift` of a reactor module.** The module is built with
   `-mexec-model=reactor` so JavaScript can call exports without `main()` running. Top-level
   variables in `main.swift` are initialized *by* `main()`, so they silently stay
   zeroed. My first version kept the extension list there, and extensions quietly did nothing.
   Globals now live in the `MarkdownRender` library target, where they are lazily initialized.

## Layout

```
Package.swift                SwiftPM package (depends on Vendor/GMSetzer)
Sources/MarkdownRender/      Shared render code: profiles, extensions, HTML policy
Sources/MarkdownWasm/        Wasm exports (gms_alloc, gms_render, gms_free, gms_render_spec)
Sources/markdown-native/     Same render code built natively, the reference for diff tests
patches/                     Embedded Swift patch for GMSetzer 1.0.0
scripts/fetch-gmsetzer.sh    Clones GMSetzer v1.0.0 into Vendor/ and applies the patch
scripts/build.sh             Builds web/markdown.wasm
scripts/test.sh              Build + spec corpora + native diff
Tests/spec.mjs               Spec runner (Node)
web/                         index.html demo, markdown.js loader, markdown.wasm (prebuilt)
```

## Build and run

Requires the Swift 6.4.3 toolchain from swift.org plus the Wasm SDK:

```sh
swift sdk install \
  https://download.swift.org/swift-6.4.3-release/wasm-sdk/swift-6.4.3-RELEASE/swift-6.4.3-RELEASE_wasm.artifactbundle.tar.gz \
  --checksum 5f24408dc9737ce4cb23b7e3ed4306cabfa02cc02f22ab260b14579b955d4b12

scripts/build.sh                         # fetches + patches GMSetzer, writes web/markdown.wasm
python3 -m http.server -d web 8000       # then open http://localhost:8000
scripts/test.sh                          # optional: full spec + native diff (~1 min)
```

A prebuilt `web/markdown.wasm` is committed, so `web/` can be served (or published to
GitHub Pages) without a Swift toolchain.

## Using it

```js
import { loadMarkdown, Flags } from "./markdown.js";

const { renderMarkdown } = await loadMarkdown();           // fetches ./markdown.wasm
const markdown = await (await fetch(apiURL)).text();
element.innerHTML = renderMarkdown(markdown, Flags.gfm);   // or Flags.gfm | Flags.extras
```

GMSetzer's default HTML policy escapes raw HTML, omits comments, and empties
`javascript:`/`data:`-style URLs (only `http`, `https`, `mailto` and relative URLs pass).
That makes the output reasonable to insert from an untrusted API. Verified in the browser:
`<img src=x onerror=…>` comes out escaped and `[x](javascript:…)` becomes `href=""`.
`Flags.rawHTML` turns that off; use it only for Markdown you trust.

The bridge is a hand-written C ABI (`@_expose(wasm)` + `@_cdecl`) that passes UTF-8
through linear memory, so there is no JavaScriptKit dependency. JavaScript does the
networking, Swift only transforms bytes.

## Not covered

- Only Chromium (Playwright) and Node 22 were tested; Safari and Firefox were not.
- Binaryen's `wasm-opt` was not run, so its size savings are unmeasured. `build.sh` uses it if installed.
- `SetzerAnalysis`, progressive rendering and custom renderer hooks compile but were not
  exercised beyond the front-matter hook.
- The size is dominated by GMSetzer itself (the HTML named-entity table initializer alone
  is ≈ 177 KB of code). `-Osize` saved under 2%.
