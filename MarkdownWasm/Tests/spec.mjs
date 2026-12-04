// Runs the CommonMark 0.31.2 (652) and GFM 0.29 (672) specification examples
// through the Embedded Swift Wasm module, the way GMSetzer's own suite does.
// With --native, also renders every example through the native reference build
// and requires byte-identical output, for spec mode and the production flags.
//
//   node Tests/spec.mjs [--native]
import { readFileSync } from "node:fs";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import { loadMarkdown, Flags } from "../web/markdown.js";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const resources = join(root, "Vendor/GMSetzer/Tests/SetzerSpecTests/Resources");
const { renderMarkdown, renderSpecExample } = await loadMarkdown(readFileSync(join(root, "web/markdown.wasm")));

// Bit order of BuiltinExtension.allCases; mirrors SpecTests.gfmProfile(for:).
const Bit = { table: 1, taskList: 2, strikethrough: 4, autolink: 8, tagFilter: 16, collapseNestedStrong: 32 };
function gfmMask(example) {
  const extra = { table: Bit.table, strikethrough: Bit.strikethrough, autolink: Bit.autolink,
                  tagfilter: Bit.tagFilter, disabled: Bit.taskList }[example.extension] ?? 0;
  return Bit.collapseNestedStrong | extra;
}

let native = null;
if (process.argv.includes("--native")) {
  const binPath = spawnSync("swift", ["build", "-c", "release", "--show-bin-path"], { cwd: root, encoding: "utf8" }).stdout.trim();
  const tool = join(binPath, "markdown-native");
  native = (input, args) => {
    const run = spawnSync(tool, args, { input, encoding: "utf8" });
    if (run.status !== 0) throw new Error(`markdown-native failed: ${run.stderr}`);
    return run.stdout;
  };
}

let failures = 0;
const corpora = [
  ["commonmark-0.31.2.json", () => 0],
  ["gfm-0.29.json", gfmMask],
];
for (const [file, maskFor] of corpora) {
  const examples = JSON.parse(readFileSync(join(resources, file), "utf8"));
  let pass = 0, nativeSame = 0;
  for (const example of examples) {
    const mask = maskFor(example);
    const actual = renderSpecExample(example.markdown, mask);
    if (actual === example.html) pass++;
    else if (failures++ < 10) console.log(`FAIL ${file} #${example.example}\n  expected ${JSON.stringify(example.html)}\n  actual   ${JSON.stringify(actual)}`);

    if (native) {
      let same = native(example.markdown, ["--spec", String(mask)]) === actual;
      for (const flags of [Flags.commonMark, Flags.gfm, Flags.gfm | Flags.extras]) {
        same &&= native(example.markdown, [String(flags)]) === renderMarkdown(example.markdown, flags);
      }
      if (same) nativeSame++;
      else if (failures++ < 10) console.log(`DIFF native vs wasm ${file} #${example.example}`);
    }
  }
  console.log(`${file}: ${pass}/${examples.length} match the specification` +
              (native ? `; ${nativeSame}/${examples.length} byte-identical to native in all 4 modes` : ""));
}
process.exit(failures === 0 ? 0 : 1);
