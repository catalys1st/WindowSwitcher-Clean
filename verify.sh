#!/bin/bash
# Run from a logged-in macOS session. All cards and keyboard events are synthetic.
set -eu
cd "$(dirname "$0")"
mkdir -p .local/modules
cp Sources/WindowSwitcher/DefaultRules.json .local/
sources=()
while IFS= read -r -d '' path; do
  sources+=("$path")
done < <(find Sources -name '*.swift' ! -name 'WindowSwitcherApp.swift' -print0)

swiftc -O -whole-module-optimization -module-cache-path .local/modules \
  -parse-as-library -module-name WindowSwitcher "${sources[@]}" \
  Checks.swift ShortcutChecks.swift -o .local/checkv2 \
  > .local/checkv2.log 2>&1 || { tail -50 .local/checkv2.log; exit 1; }
.local/checkv2
.local/checkv2 stress
