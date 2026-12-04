#!/usr/bin/env bash
# Fetches GMSetzer at a pinned tag into Vendor/GMSetzer and applies the
# Embedded Swift patch. GMSetzer 1.0.0 as published does not compile in
# Embedded mode (it uses key-path literals); the patch rewrites them as closures.
set -euo pipefail

TAG="${GMSETZER_TAG:-v1.0.0}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$ROOT/Vendor/GMSetzer"
PATCH="$ROOT/patches/gmsetzer-1.0.0-embedded.patch"

if [ -d "$DEST/.git" ]; then
  echo "Vendor/GMSetzer already present; delete it to fetch again."
  exit 0
fi

mkdir -p "$ROOT/Vendor"
git clone --quiet --depth 1 --branch "$TAG" https://github.com/kerker00/GMSetzer.git "$DEST"
git -C "$DEST" apply "$PATCH"
echo "GMSetzer $TAG fetched and patched for Embedded Swift."
