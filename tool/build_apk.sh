#!/usr/bin/env bash
# Builds an APK and copies it to dist/ with the version and build number from
# pubspec.yaml in its name. Every run first raises the build number (the `+N`
# in `version:`) by one, so no two builds share a number or versionCode:
#   tool/build_apk.sh          -> dist/swaiva-<version>-build<N>-release-arm64.apk
#   tool/build_apk.sh x64      -> dist/swaiva-<version>-build<N>-release-x64.apk
#   tool/build_apk.sh universal -> dist/swaiva-<version>-build<N>-release-universal.apk
#   tool/build_apk.sh debug    -> dist/swaiva-<version>-build<N>-debug.apk
# Commit the pubspec.yaml change with the work the build ships.
set -euo pipefail
cd "$(dirname "$0")/.."

mode="${1:-release}"
case "$mode" in
  release | x64 | universal | debug) ;;
  *)
    echo "usage: $0 [release|x64|universal|debug]" >&2
    exit 2
    ;;
esac

# Release APKs (release, x64, universal) must carry the shared key (D-051), or
# they will not install over a copy built on another machine. Checked before
# the build number is raised.
if [[ "$mode" != debug && ! -f android/key.properties ]]; then
  echo "android/key.properties is missing: copy it and the keystore it names" >&2
  echo "from the team's safe copy (see android/key.properties.example)." >&2
  exit 1
fi

full=$(grep -m1 -E '^version:' pubspec.yaml | sed 's/^version:[[:space:]]*//' | tr -d '[:space:]')
if [[ ! "$full" =~ ^([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)$ ]]; then
  echo "pubspec.yaml version must look like 1.2.3+4, got: '$full'" >&2
  exit 1
fi
version="${BASH_REMATCH[1]}"
build=$((BASH_REMATCH[2] + 1))
sed -i -E "0,/^version:.*/s//version: ${version}+${build}/" pubspec.yaml
echo "Build number: ${BASH_REMATCH[2]} -> ${build} (version ${version}+${build})"

case "$mode" in
  release)
    flutter build apk --release --target-platform android-arm64
    suffix=release-arm64
    ;;
  x64)
    # x86_64 release, for the emulator.
    SWAIVA_ABIS=x86_64 flutter build apk --release --target-platform android-x64
    suffix=release-x64
    mode=release
    ;;
  universal)
    # One release APK for arm64 phones and the x86_64 emulator.
    SWAIVA_ABIS=arm64-v8a,x86_64 flutter build apk --release --target-platform android-arm64,android-x64
    suffix=release-universal
    mode=release
    ;;
  debug)
    flutter build apk --debug
    suffix=debug
    ;;
esac

mkdir -p dist
out="dist/swaiva-${version}-build${build}-${suffix}.apk"
cp "build/app/outputs/flutter-apk/app-${mode}.apk" "$out"
echo "APK: $out ($(du -h "$out" | cut -f1))"
