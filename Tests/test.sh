#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/maodu-tests.XXXXXX")"
maodu_developer_dir="${DEVELOPER_DIR:-/Library/Developer/CommandLineTools}"
if [[ ! -d "$maodu_developer_dir" ]]; then maodu_developer_dir="$(xcode-select -p)"; fi
DEVELOPER_DIR="$maodu_developer_dir" xcrun swiftc -swift-version 5 -parse-as-library -D MAODU_LOGIC_TEST \
  -module-cache-path "$test_dir/cache" -framework AppKit -framework ServiceManagement \
  Sources/*.swift Tests/drag-motion-tests.swift Tests/edge-tests.swift -o "$test_dir/drag-motion-tests"
"$test_dir/drag-motion-tests"
