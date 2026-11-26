#!/usr/bin/env bash
# Builds an APK and copies it to dist/ with the version and build number from
# pubspec.yaml in its name:
#   tool/build_apk.sh          -> dist/swaiva-<version>-build<N>-release-arm64.apk
#   tool/build_apk.sh debug    -> dist/swaiva-<version>-build<N>-debug.apk
set -euo pipefail
cd "$(dirname "$0")/.."

mode="${1:-release}"
full=$(grep -m1 -E '^version:' pubspec.yaml | sed 's/^version:[[:space:]]*//' | tr -d '[:space:]')
if [[ ! "$full" =~ ^([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)$ ]]; then
  echo "pubspec.yaml version must look like 1.2.3+4, got: '$full'" >&2
  exit 1
fi
version="${BASH_REMATCH[1]}"
build="${BASH_REMATCH[2]}"

case "$mode" in
  release)
    # Release APKs must carry the shared key (D-049), or they will not install
    # over a copy built on another machine.
    if [[ ! -f android/key.properties ]]; then
      echo "android/key.properties is missing: copy it and the keystore it names" >&2
      echo "from the team's safe copy (see android/key.properties.example)." >&2
      exit 1
    fi
    flutter build apk --release --target-platform android-arm64
    suffix=release-arm64
    ;;
  debug)
    flutter build apk --debug
    suffix=debug
    ;;
  *)
    echo "usage: $0 [release|debug]" >&2
    exit 2
    ;;
esac

mkdir -p dist
out="dist/swaiva-${version}-build${build}-${suffix}.apk"
cp "build/app/outputs/flutter-apk/app-${mode}.apk" "$out"
echo "APK: $out ($(du -h "$out" | cut -f1))"
