# AGENTS.md

## Task folder (`_coder/`)

- `_coder/` holds issues, plans, docs, reports, specs and benchmarks as `<folder>/NNN_<type>_<slug>.md`. Not source truth (code wins); read only when asked. "Issues" means `_coder/issues/` unless GitHub is named.
- `_coder/README.md` governs naming and frontmatter. `_coder/INDEX.md` is generated: run `node _coder/index.mjs` after any change there; `node _coder/index.mjs next <type>` prints the next number. Search with `node _coder/index.mjs find <word>…` or `open` instead of reading `INDEX.md`.
- Plans are written before the first code edit (`status: wip`), updated after each step or commit (decisions, results, commit hashes, what is open), and closed when done.

## Building APKs

- Build APKs with `tool/build_apk.sh` (release, arm64-only) or `tool/build_apk.sh debug`, not bare `flutter build apk`. Every APK name carries the version and build number from `version:` in `pubspec.yaml` (`1.0.1+2` = version 1.0.1, build 2): `dist/swaiva-1.0.1-build2-release-arm64.apk`, `dist/swaiva-1.0.1-build2-debug.apk`. `dist/` is git-ignored.
- The release APK is arm64-only and will not install on the x86_64 emulator; use the debug APK there.
- Release APKs are signed with the shared key in `android/key.properties` + `android/swaiva-release.jks` (git-ignored, D-049); the script refuses a release build without them. Never commit or regenerate the key.
