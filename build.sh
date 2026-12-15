#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
build_dir="${1:-$(mktemp -d "${TMPDIR:-/tmp}/maodu-build.XXXXXX")}"
maodu_developer_dir="${DEVELOPER_DIR:-/Library/Developer/CommandLineTools}"
if [[ ! -d "$maodu_developer_dir" ]]; then maodu_developer_dir="$(xcode-select -p)"; fi
mkdir -p "$build_dir/Maodu.app/Contents/MacOS" "$build_dir/Maodu.app/Contents/Resources" "$build_dir/cache"
cp -X Info.plist "$build_dir/Maodu.app/Contents/Info.plist"
for resource in Resources/*; do
  cp -X "$resource" "$build_dir/Maodu.app/Contents/Resources/"
done
for arch in arm64 x86_64; do
  DEVELOPER_DIR="$maodu_developer_dir" xcrun swiftc -swift-version 5 -parse-as-library -O -module-cache-path "${MAODU_CACHE:-$build_dir/cache}" \
    -target "$arch-apple-macos13.0" -framework AppKit -framework ServiceManagement \
    Sources/*.swift -o "$build_dir/Maodu-$arch"
done
DEVELOPER_DIR="$maodu_developer_dir" xcrun lipo -create "$build_dir/Maodu-arm64" "$build_dir/Maodu-x86_64" -output "$build_dir/Maodu.app/Contents/MacOS/Maodu"
xattr -cr "$build_dir/Maodu.app"
codesign --force --sign - "$build_dir/Maodu.app"
codesign --verify --deep --strict "$build_dir/Maodu.app"
echo "Built $build_dir/Maodu.app (universal, ad-hoc signed, not notarized)."
