#!/usr/bin/env bash
# Builds the Embedded Swift WebAssembly module and copies it into web/.
# Needs the Swift 6.4.3 toolchain and its Wasm SDK (see README.md).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SDK="${SWIFT_SDK:-swift-6.4.3-RELEASE_wasm-embedded}"
cd "$ROOT"

[ -d Vendor/GMSetzer ] || scripts/fetch-gmsetzer.sh

# --strip-debug drops ~5.7 MB of DWARF; the shipped module is ~1.2 MB (~420 KB gzipped).
swift build -c release --swift-sdk "$SDK" --product MarkdownWasm -Xlinker --strip-debug

BIN="$(swift build -c release --swift-sdk "$SDK" --show-bin-path)/MarkdownWasm.wasm"
cp "$BIN" web/markdown.wasm

# wasm-opt (Binaryen) is optional; it shrinks the module noticeably when present.
if command -v wasm-opt >/dev/null 2>&1; then
  wasm-opt -Os --strip-debug --enable-bulk-memory --enable-sign-ext --enable-mutable-globals \
    web/markdown.wasm -o web/markdown.wasm
fi

ls -l web/markdown.wasm
