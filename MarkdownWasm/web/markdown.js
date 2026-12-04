// Loads the Embedded Swift GMSetzer module and exposes renderMarkdown().
// Works in browsers and in Node 18+ (pass the wasm bytes to loadMarkdown).

export const Flags = Object.freeze({
  commonMark: 0,
  gfm: 1 << 0,
  extras: 1 << 1, // footnotes, alerts, callouts, math, front matter (hidden)
  rawHTML: 1 << 2, // only for trusted Markdown
});

const encoder = new TextEncoder();
const decoder = new TextDecoder();

/**
 * @param {BufferSource | Response | Promise<Response> | URL | string} source
 *   wasm bytes, a fetch Response, or a URL (defaults to ./markdown.wasm).
 */
export async function loadMarkdown(source = new URL("./markdown.wasm", import.meta.url)) {
  let memory;
  // The module's only import. Swift's Set/Dictionary ask for a random hash seed.
  const imports = {
    wasi_snapshot_preview1: {
      random_get(pointer, length) {
        crypto.getRandomValues(new Uint8Array(memory.buffer, pointer, length));
        return 0; // __WASI_ERRNO_SUCCESS
      },
    },
  };

  let instance;
  if (source instanceof URL || typeof source === "string") {
    source = fetch(source);
  }
  if (source instanceof Response || source instanceof Promise) {
    const response = await source;
    if (!response.ok) throw new Error(`Could not load markdown.wasm: HTTP ${response.status}`);
    if (response.headers.get("Content-Type")?.startsWith("application/wasm")) {
      ({ instance } = await WebAssembly.instantiateStreaming(response, imports));
    } else {
      // Streaming compilation needs the application/wasm MIME type; fall back.
      ({ instance } = await WebAssembly.instantiate(await response.arrayBuffer(), imports));
    }
  } else {
    ({ instance } = await WebAssembly.instantiate(source, imports));
  }

  const exports = instance.exports;
  memory = exports.memory;
  exports._initialize(); // reactor modules run static constructors here

  // Copies a string into Wasm memory, calls `render`, and decodes the result block.
  function call(render, markdown, argument) {
    const bytes = encoder.encode(markdown);
    const input = exports.gms_alloc(bytes.length);
    new Uint8Array(memory.buffer, input, bytes.length).set(bytes);

    const result = render(input, bytes.length, argument); // frees input
    // Re-read memory.buffer: rendering may have grown (and detached) it.
    const view = new DataView(memory.buffer, result, 8);
    const length = view.getUint32(0, true);
    const status = view.getUint32(4, true);
    const text = decoder.decode(new Uint8Array(memory.buffer, result + 8, length));
    exports.gms_free(result);

    if (status !== 0) throw new Error(text);
    return text;
  }

  /**
   * Renders Markdown to an HTML fragment. Raw HTML is escaped and unsafe URL
   * schemes are dropped unless Flags.rawHTML is set.
   * @param {string} markdown
   * @param {number} [flags=Flags.gfm]
   * @returns {string}
   */
  const renderMarkdown = (markdown, flags = Flags.gfm) => call(exports.gms_render, markdown, flags);

  /**
   * Test aid: GMSetzer's specification-suite rendering (raw HTML kept). Not for
   * untrusted input. `extensionMask` bits: table, taskList, strikethrough,
   * autolink, tagFilter, collapseNestedStrong.
   */
  const renderSpecExample = (markdown, extensionMask) => call(exports.gms_render_spec, markdown, extensionMask);

  return { renderMarkdown, renderSpecExample, Flags };
}
