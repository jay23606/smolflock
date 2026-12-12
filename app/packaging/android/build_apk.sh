#!/bin/bash
# Builds the signed Android app: build/SmolFlock-<version>-android.apk
#
# Needs android/key.properties with the release key. Every release must use the same
# key, or people cannot update.
set -euo pipefail
cd "$(dirname "$0")/../.."

[[ -f android/key.properties ]] || { echo 'android/key.properties is missing' >&2; exit 1; }
version=$(sed -nE 's/^version: ([0-9.]+).*/\1/p' pubspec.yaml)
apk=build/SmolFlock-$version-android.apk

# One processor type per file: 64-bit ARM, which is almost every phone since 2017.
flutter build apk --release --split-per-abi --target-platform android-arm64
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk "$apk"

tools=$(ls -d "${ANDROID_HOME:-$HOME/Library/Android/sdk}"/build-tools/* | sort -V | tail -1)
signer=$("$tools/apksigner" verify --print-certs "$apk" | sed -nE 's/.*certificate SHA-256 digest: //p' | head -1)
expected=fdb0f99af09dcaee88c422a9dff64c05b322a99d98dbe1799a730d0e3d5f1f51
[[ $signer == "$expected" ]] || { echo "Signed with the wrong key: $signer" >&2; exit 1; }
echo "$apk"
