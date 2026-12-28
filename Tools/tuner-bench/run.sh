#!/bin/bash
# Compares the app's tuner with the web tuner on the same audio. Needs node and swiftc;
# no simulator. Usage: ./run.sh [seed] [extra score.mjs arguments]
set -euo pipefail
cd "$(dirname "$0")"
seed="${1:-1}"; shift || true
work=.work; mkdir -p "$work"
root=../../StrumKit
if [ ! -f WebTuna.wasm ]; then
  curl -fsSL https://guitartuna.com/webtuna/WebTuna.wasm -o WebTuna.wasm
fi
swiftc -O -swift-version 6 -o "$work/strumkit-bench" main.swift \
  $root/Algorithm/*.swift $root/Domain/*.swift $root/Tuning/*.swift $root/Analysis/ReadingEngine.swift
corpus="$work/corpus-$seed"
if [ ! -f "$corpus/manifest.json" ] || [ corpus.mjs -nt "$corpus/manifest.json" ]; then
  rm -rf "$corpus"; node corpus.mjs "$corpus" "$seed"
fi
if [ ! -f "$corpus/web.json" ] || [ reference.mjs -nt "$corpus/web.json" ] || [ "$corpus/manifest.json" -nt "$corpus/web.json" ]; then
  node reference.mjs "$corpus" WebTuna.wasm "$corpus/web.json"
fi
"$work/strumkit-bench" "$corpus" "$corpus/app.json"
node score.mjs "$corpus" web="$corpus/web.json" app="$corpus/app.json" "$@"
