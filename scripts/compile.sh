#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
sdk=$1
arch=$2
products=$3
plutil -lint LavOS.xcodeproj/project.pbxproj
xcodebuild -quiet -project LavOS.xcodeproj -target LavOS -configuration Release \
  -sdk "$sdk" ARCHS="$arch" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO \
  OBJROOT="$PWD/build/objects/$sdk" SYMROOT="$PWD/build/products/$sdk" \
  CONFIGURATION_BUILD_DIR="$products" build
test -x "$products/LavOS.app/LavOS"
test -s "$products/LavOS.app/Assets.car"
