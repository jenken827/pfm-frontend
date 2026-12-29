# vendored SQLite (OHOS)

`sqlite3.c` / `sqlite3.h` are the SQLite 3.55.0 amalgamation, vendored so a
HarmonyOS build does not depend on downloading a prebuilt SQLite library.

- Source: <https://sqlite.org/2026/sqlite-amalgamation-3550000.zip>
- `sqlite3.c` SHA-256: `d16663a4682aed21b2e595c68d94758b94c1efba655636093cf18f12b4c1df5a`
- `sqlite3.h` SHA-256: `40f64c4288bb9ec835d5f8926bfcbb610e715af625d4041a4d82beaaa3945ed6`

SQLite is in the public domain. See the dedication at the top of `sqlite3.c`.

The Dart `sqlite3` package's native-assets hook downloads a glibc Linux binary
for OHOS builds, which cannot be loaded by HarmonyOS. `dev.sh build ohos`
therefore builds this source with the OHOS LLVM toolchain and replaces the
bundled `libs/arm64-v8a/libsqlite3.so` before signing the HAP.

Build it with:

```bash
bash native/build_native.sh sqlite-ohos
```

The result is written to `build/native/ohos-arm64/libsqlite3.so` and is ignored
by git. The SQLite compile flags mirror the `sqlite3` Dart package's defaults:

```
SQLITE_ENABLE_DBSTAT_VTAB
SQLITE_ENABLE_FTS5
SQLITE_ENABLE_RTREE
SQLITE_ENABLE_MATH_FUNCTIONS
SQLITE_DQS=0
SQLITE_DEFAULT_MEMSTATUS=0
SQLITE_TEMP_STORE=2
SQLITE_MAX_EXPR_DEPTH=0
SQLITE_STRICT_SUBTYPE=1
SQLITE_OMIT_AUTHORIZATION
SQLITE_OMIT_DECLTYPE
SQLITE_OMIT_DEPRECATED
SQLITE_OMIT_PROGRESS_CALLBACK
SQLITE_OMIT_SHARED_CACHE
SQLITE_OMIT_TCL_VARIABLE
SQLITE_USE_ALLOCA
SQLITE_ENABLE_SESSION
SQLITE_ENABLE_PREUPDATE_HOOK
SQLITE_UNTESTABLE
SQLITE_HAVE_ISNAN
SQLITE_HAVE_LOCALTIME_R
SQLITE_HAVE_LOCALTIME_S
SQLITE_HAVE_MALLOC_USABLE_SIZE
SQLITE_HAVE_STRCHRNUL
```
