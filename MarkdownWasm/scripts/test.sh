#!/usr/bin/env bash
# Builds the Wasm module and the native reference renderer, then runs all
# CommonMark and GFM specification examples through Wasm and diffs every one
# against native output. Needs Node 18+.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
scripts/build.sh
swift build -c release --product markdown-native
node Tests/spec.mjs --native
