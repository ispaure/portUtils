#!/bin/bash
# Compile-checks every Apple module for Macs (Mac Catalyst, iOS 16 target), warnings as errors.
# Usage: apple/Ports/tests/check_mac.sh [output-dir]
set -euo pipefail
ports="$(cd "$(dirname "$0")/.." && pwd)"
core="$(cd "$ports/../../ports" && pwd)"
out="${1:-${TMPDIR:-/tmp}/cu-mac-check}"
mkdir -p "$out"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
support="$sdk/System/iOSSupport"
includes=()
for folder in "$core"/*/include "$ports"/*/include; do includes+=(-I "$folder"); done
running=()
for file in "$ports"/*/src/*.m; do
    xcrun clang -target arm64-apple-ios16.0-macabi -isysroot "$sdk" -iframework "$support/System/Library/Frameworks" \
        -isystem "$support/usr/include" -fobjc-arc -Wall -Wextra -Werror -Wunguarded-availability "${includes[@]}" \
        -c "$file" -o "$out/$(basename "$file").o" &
    running+=("$!:$(basename "$file")")
done
status=0
for one in "${running[@]}"; do
    if wait "${one%%:*}"; then echo "ok   ${one#*:}"; else echo "FAIL ${one#*:}"; status=1; fi
done
exit $status
