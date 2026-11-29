#!/bin/bash
# Builds NetworkCompatibility.dylib for iOS (arm64) and ad-hoc signs it.
# Requires Xcode with the iPhoneOS SDK.
set -euo pipefail
cd "$(dirname "$0")"

SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
OUT="NetworkCompatibility.dylib"

clang -target arm64-apple-ios15.0 \
  -isysroot "$SDK" \
  -dynamiclib -O2 -Wall \
  -framework CoreFoundation -framework CFNetwork -framework Foundation \
  -Wl,-install_name,@rpath/NetworkCompatibility.dylib \
  SpecNetworkCompat.m SpecFakeJailbreak.s fishhook.c \
  -o "$OUT"

codesign --force --sign - "$OUT"

echo "== built $OUT =="
otool -L "$OUT"
