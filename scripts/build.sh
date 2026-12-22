#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
xcrun --sdk macosx swiftc App/Launcher.swift App/Workspace.swift App/Diagnostics.swift Tests/main.swift -o build/tests
build/tests
version=$(xcrun --sdk iphoneos --show-sdk-version)
if (( ${version%%.*} < 26 )); then
  echo "Se necesita el SDK de iOS 26 o posterior" >&2
  exit 1
fi
stage=$(mktemp -d "$PWD/build/package.XXXXXX")
app="$stage/Payload/LavOS.app"
bash scripts/compile.sh iphoneos arm64 "$stage/products"
mkdir -p "$stage/Payload"
ditto "$stage/products/LavOS.app" "$app"
plutil -lint "$app/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
(cd "$stage" && zip -qr LavOS.ipa Payload)
mv "$stage/LavOS.ipa" build/LavOS.ipa
