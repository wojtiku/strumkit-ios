#!/bin/bash
# How often each tuner shows a note for sounds that are not a string. Run ./run.sh first.
# Usage: ./falsenotes.sh [seed]
set -euo pipefail
cd "$(dirname "$0")"
d=".work/false-${1:-1}"
if [ ! -f "$d/manifest.json" ] || [ falsenotes.mjs -nt "$d/manifest.json" ]; then node falsenotes.mjs make "$d" "${1:-1}"; fi
if [ ! -f "$d/web.json" ] || [ "$d/manifest.json" -nt "$d/web.json" ]; then node reference.mjs "$d" WebTuna.wasm "$d/web.json"; fi
.work/strumkit-bench "$d" "$d/app.json"
node falsenotes.mjs score "$d" web="$d/web.json" app="$d/app.json"
