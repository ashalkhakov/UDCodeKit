#!/usr/bin/env bash
# scripts/fetch-xcode-framework.sh
#
# Builds libs-xcode's XCode.framework (GNUstep's, LGPL; what reads an
# .xcodeproj for CFamily's Xcode groups navigator) for macOS into
# .deps/XCode.xcframework, universal: libs-xcode at its commit in
# scripts/grammars.lock, with gnustep-patches' libs-xcode patches at the
# stack version .github/pins.env names, as the GNUstep stack builds it.
#
# USAGE
#   bash scripts/fetch-xcode-framework.sh
#
#   GNUSTEP_PATCHES_REF=<branch or tag>   gnustep-patches at that ref instead
#
# REQUIREMENTS
#   git, Xcode
# ─────────────────────────────────────────────────────────────────────────────

set -euo pipefail

LIBS_XCODE_URL="https://github.com/gnustep/libs-xcode.git"
PATCHES_URL="https://github.com/ashalkhakov/gnustep-patches.git"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="$REPO_ROOT/.deps/XCode.xcframework"

version=$(awk -F= '$1 == "GNUSTEP_PATCHES_VERSION" { print $2 }' "$REPO_ROOT/.github/pins.env")
patches_ref=${GNUSTEP_PATCHES_REF:-v$version}

echo "==> Building XCode.framework → .deps/XCode.xcframework"

work_dir="$(mktemp -d)"
trap "rm -rf '$work_dir'" EXIT

"$REPO_ROOT/scripts/fetch-pinned.sh" libs-xcode "$LIBS_XCODE_URL" "$work_dir/libs-xcode"
src="$work_dir/libs-xcode"
echo "  libs-xcode = $(git -C "$src" rev-parse HEAD)"

git clone -q --depth=1 --branch "$patches_ref" "$PATCHES_URL" "$work_dir/gnustep-patches"
echo "  gnustep-patches = $patches_ref"
bash "$work_dir/gnustep-patches/Scripts/apply-patches.sh" libs-xcode "$src"

xcodebuild -project "$src/libs-xcode.xcodeproj" -target XCodeNative \
    -configuration Release ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
    SYMROOT="$work_dir/build" CODE_SIGNING_ALLOWED=NO build -quiet

# its licence (LGPL) inside it, so the app that embeds it carries it
framework="$work_dir/build/Release/XCode.framework"
cp "$src/COPYING.LIB" "$framework/Versions/A/Resources/COPYING.LIB"

rm -rf "$DEST"
mkdir -p "$REPO_ROOT/.deps"
xcodebuild -create-xcframework -framework "$framework" -output "$DEST"

echo "  OK — XCode.xcframework written to .deps/"
