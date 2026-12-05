#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[[ "$(uname -s)" == Darwin ]] || { echo "macOS is required." >&2; exit 1; }
command -v swift >/dev/null || { echo "Install Xcode or Command Line Tools." >&2; exit 1; }
exec swift run --package-path "$ROOT/MacEditor" -c release CarCanvasEditor
