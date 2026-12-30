#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

binary=.build/release/WindowSwitcher
if [[ ! -x "$binary" ]]; then
    echo "Run bash compile.sh before packaging." >&2
    exit 1
fi

mkdir -p Dist
app="Dist/WindowSwitcher Clean.app"
staging="$(mktemp -d "Dist/.stage.XXXXXXXX")"
trap 'rm -rf "$staging"' EXIT
bundle="$staging/WindowSwitcher Clean.app"
root="$bundle/Contents"
mkdir -p "$root/MacOS" "$root/Resources"
cp "$binary" "$root/MacOS/WindowSwitcher"
cp Sources/WindowSwitcher/AppIcon.icns Sources/WindowSwitcher/DefaultRules.json LICENSE "$root/Resources/"
cp Sources/WindowSwitcher/Info.plist "$root/"
plutil -lint "$root/Info.plist"
codesign --force --sign - "$bundle"
codesign --verify --strict --verbose "$bundle"
if [[ -e "$app" ]]; then
    mv "$app" "$staging/previous.app"
fi
if ! mv "$bundle" "$app"; then
    if [[ -d "$staging/previous.app" ]]; then mv "$staging/previous.app" "$app"; fi
    exit 1
fi
echo "Built $app"
