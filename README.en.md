English | [简体中文](README.md)

# CloudDock (云坞)

The Flutter client for pfm (Android / iOS / HarmonyOS NEXT / Windows / macOS / Linux), plus an optional
BLAKE3 native acceleration library; the SQLite inside the HarmonyOS package uses a separately compiled
native library. HarmonyOS supports only NEXT 5.x and above (API 17+); use the Android APK on 4.x and
earlier systems.

**The web frontend is not in this repository**: the browser UI is built into the `pfm` backend (`server/webui/`, native HTML/CSS/JS, embedded into the binary with `//go:embed`, no build step), in the same
repository and the same release as the backend. The `web/` in this repository is only a leftover from
the Flutter template and is not used by the product.

The API is REST/JSON, and the server is in [`pfm`](https://github.com/jenken827/pfm); application-side
protobuf data structures are in the separate contract repository [`pfm-proto`](https://github.com/jenken827/pfm-proto), which this repository depends on by tag as
`package:pfm_proto` (no clone, no copied proto sources).

```
lib/            # application code (blocs / pages / router / api / models …)
  api/          # HTTP client and proto3 JSON encoding/decoding
  blocs/        # flutter_bloc state
  pages/        # pages
native/         # Rust implementation of BLAKE3 (dart:ffi acceleration, optional) and SQLite source for OHOS
test/           # widget / unit tests
android|ios|ohos|macos|linux|windows   # platform projects
dev.sh          # unified entry point for dependencies / running / building / releasing
```

## Dependencies

| Component | Requirement |
|---|---|
| Flutter / Dart | Flutter 3.47+, Dart `^3.13.0` (SDK versions are managed uniformly with `puro`) |
| pfm-proto | fetched by git tag (`git: ref:` in `pubspec.yaml`), no clone needed |
| Rust + Android NDK | optional, affects only upload hashing throughput (falls back to pure Dart BLAKE3 if missing) |
| Flutter OHOS + HarmonyOS SDK | needed only to build the HarmonyOS HAP; `OHOS_FLUTTER` points to the `bin/flutter` of OHOS Flutter, and the SDK is provided via `HOS_SDK_HOME` / `OHOS_SDK_HOME` / `DEVECO_SDK_HOME` |

```bash
puro flutter pub get          # or ./dev.sh get
```

## Common commands

```bash
./dev.sh get              # fetch dependencies
./dev.sh gen-l10n         # generate l10n
./dev.sh build_runner     # generate router / Hive adapters and other *.g.dart files
./dev.sh analyze          # static analysis (must report No issues found)
./dev.sh test             # widget / unit tests
./dev.sh run              # run (optionally specify a device)
./dev.sh build android    # build APK; a copy of the artifact is also placed in release/
./dev.sh build ohos       # build HarmonyOS HAP (requires OHOS_FLUTTER / HarmonyOS SDK)
./dev.sh sign-ohos        # manually sign an unsigned HAP (needs AGC materials under ohos/.sign/)
./dev.sh native android   # optional: build BLAKE3 native libraries (host / android / android-multi / ohos / sqlite-ohos)
./dev.sh all              # dependencies → code generation → analysis → build
```

`build` / `all` automatically fills the version in `pubspec.yaml` as "semantic version + date build number",
and copies deliverables to `release/` as
`clouddock_<version>_<YYYYMMDD>-<shortcommit8>_<platform>.<extension>` (that directory is not version-controlled).

Run at least the analysis before pushing; `.github/workflows/ci.yml` runs analyze and test on every push / PR,
matching the local commands.

## HarmonyOS NEXT (OHOS) build

The HarmonyOS side uses the Flutter OHOS edition and produces Stage-model `.hap` files. It supports only
HarmonyOS NEXT 5.x and above (API 17+); 4.x and earlier systems continue to use the Android APK.

```bash
export OHOS_FLUTTER=/path/to/flutter/bin/flutter      # OHOS edition of Flutter
export HOS_SDK_HOME=/path/to/command-line-tools/sdk   # or OHOS_SDK_HOME / DEVECO_SDK_HOME
bash dev.sh build ohos
```

- Requires HarmonyOS Command Line Tools (or the toolchain bundled with DevEco Studio) and JDK 17+;
  `ohpm`, `hvigorw`, `hdc`, and `node` should be in `PATH`.
- `build_ohos` uses OHOS Flutter to run `pub get` automatically; the environment variable `PUB_HOSTED_URL` affects
  only this resolution (it still defaults to pub.dev, to avoid drift in the shared repository's `pubspec.lock`). It rewrites
  `.dart_tool/package_config.json`, so run `bash dev.sh get` before running ordinary `analyze` / `test`.
- The optional BLAKE3 native library is built with `bash dev.sh native ohos` or `bash native/build_native.sh ohos`,
  which requires the Rust target `aarch64-unknown-linux-ohos` to be installed; if Rust or the native toolchain is
  missing, it automatically falls back to pure Dart hashing.
- The SQLite inside the HarmonyOS HAP does not use the prebuilt library from the Dart `sqlite3` package (which
  treats OHOS as Linux and downloads the glibc version); instead, the source in `native/sqlite` is compiled with
  OHOS LLVM and substituted in by `build ohos` before signing.
  See [`native/sqlite/README.md`](native/sqlite/README.md) for details.
- To verify compilation without signing materials, run `OHOS_CODESIGN=0 bash dev.sh build ohos`; the artifacts are in
  `build/ohos/hap/` and cannot be installed on a physical device.

### Signing and installation

Installing on a physical device requires certificates and Profiles issued by Huawei AGC; the default debug
certificate from the OpenHarmony community is not trusted by NEXT. Local installation with `hdc` accepts only a
**debug certificate + debug Profile** (the Profile must include the device UDID, and
`bundle-name` must match `bundleName` in `ohos/AppScope/app.json5`); release certificates/Profiles are used only
for AGC distribution. The project bundle name is `com.shifangyuan.pfm`.

```bash
OHOS_CODESIGN=0 bash dev.sh build ohos   # produce an unsigned HAP
bash dev.sh sign-ohos                    # read ohos/.sign/manual-sign.json, output to release/
```

`ohos/.sign/` is not tracked. Put `.p12`, `.cer`, and `.p7b` in it, and create
`manual-sign.json` (relative paths, contains plaintext passwords, `chmod 600`):

```json
{
  "keystore": "debug.p12",
  "keystorePassword": "***",
  "keyAlias": "debug",
  "keyPassword": "***",
  "certificate": "debug.cer",
  "profile": "debug.p7b"
}
```

`sign-ohos` calls the SDK's `hap-sign-tool.jar` directly (looked up under `HOS_SDK_HOME` by default; override with
`OHOS_SIGN_TOOL`). Before signing, it checks the Profile's `bundle-name` against the HAP's `bundleName`; a mismatch
fails immediately. If the Profile is a release type, it warns that `hdc` usually accepts only debug Profiles. For the
final installation package, use `build ohos` (which signs internally with `OHOS_SIGN_CONFIG`) or `sign-ohos`: the
SQLite substitution happens before signing, and DevEco Studio's automatic signing does not perform this step;
`sign-ohos` also does not read the encrypted `ohos/.sign/sign-config.json5` generated by DevEco.

`READ_IMAGEVIDEO` is a restricted permission and must be included in the Profile's `acls.allowed-acls`; otherwise
`hdc install` fails at the authorization stage with `9568289`. To enable automatic gallery backup, add this
restricted permission to the debug Profile in AGC.

### Platform differences and known limitations

- Permissions: `INTERNET`, `GET_NETWORK_INFO`, `READ_IMAGEVIDEO`; no gallery write access is requested.
  `network_config.json` allows cleartext HTTP to make connecting to self-hosted services easier; it can be turned off
  if only HTTPS is used.
- Unsupported or degraded features: contacts backup, SMS/call log/recording backup, iOS/Android background keep-alive and local notifications,
  in-app video playback (replaced by a prompt + external player), whole-directory upload, opening downloaded files. The first version of gallery backup backs up images only;
  the HarmonyOS side backs up only locally readable images, does not request cloud gallery permission, and skips resources the current app cannot read when counting media library items.
- The HarmonyOS file picker returns an app cache copy; on HarmonyOS, gallery backup and file-picker cache copies are deleted after a successful upload.
  Other platforms still use `file_picker`; do not switch globally to `file_selector` (the Android implementation reads the entire file into memory).
  Because the first version cannot open downloaded files, downloaded files remain only in the app's private download directory.
- HarmonyOS-specific dependencies: `flutter_secure_storage_ohos`, `url_launcher_ohos`, `webview_flutter_ohos`,
  `file_selector_harmonyos`, `share_plus_ohos`, `package_info_plus_harmonyos`, and the OHOS adaptation branch of
  `path_provider`.
- HarmonyOS secure storage uniformly goes through `AppSecureStorage` in `lib/services/secure_storage.dart`: the upstream
  `flutter_secure_storage` Dart layer's platform selection does not cover OHOS, so the HarmonyOS implementation directly uses
  `flutter_secure_storage_ohos`, while other platforms still use upstream. Business code must not directly construct the upstream
  `FlutterSecureStorage`.
- `sqlite3` native library: HarmonyOS uses the self-built version from `native/sqlite`; Android / iOS / Linux / Windows / macOS
  continue to use the prebuilt libraries downloaded per platform by the `sqlite3` package.
- Compatibility pins and local patches: `hive_ce_flutter` pinned to 2.3.4, `talker_flutter` pinned to 5.3.0 (newer versions
  introduce `material_ui`/`cupertino_ui` that do not cover OHOS); `third_party/flex_color_scheme` adds a default branch to the
  `TargetPlatform` switch; `third_party/file_selector_harmonyos` fixes inconsistent casing in `.ets` filenames and removes the logic that reads the selected file entirely into memory. That package's Pigeon-generated file
  `lib/src/file_selector_api.g.dart` is upstream bundled source; `third_party/.gitignore` has an exception added, and it must be committed.
  Before upgrading these dependencies, confirm that both Android/Web and HAP can build.
- Shared Dart code uses `isOhos()` to identify the platform and does not directly reference `TargetPlatform.ohos`.

## Relationship with the backend and proto contract

- **proto is a separate contract, belonging neither to this repository nor to the backend**: `.proto` sources, generated Go structs / GORM
  entities / Dart packages are all generated and committed in `pfm-proto`. This repository depends only on the `dart/` subpackage it publishes (`pubspec.yaml`
  `ref` uses a tag, and the actual commit is pinned in `pubspec.lock`); it does not clone, keep `.proto`, or hand-write generated code.
- **The API is REST/JSON, with field names following proto3 JSON conventions** (`driver_id` ↔ `driverId`), parsed via
  `mergeFromProto3Json`. When adding or changing a page, `curl` the real API first, then write the view and tests.
- **Order of protocol changes**: change `.proto` in `pfm-proto` → publish a new tag → bump the `ref` in this repository's `pubspec.yaml`
  → bump `go.mod` in the backend.
- For the backend's architecture, API conventions, and deployment, see the README in the `pfm` repository.

## License

AGPL-3.0 (see the LICENSE in the `pfm` repository).
