#!/usr/bin/env python3
"""Replace the SQLite library that Flutter bundled into an OHOS HAP.

The Dart `sqlite3` native-assets hook resolves OHOS as Linux arm64 and downloads
a glibc SQLite (`ld-linux-aarch64.so.1`), which HarmonyOS cannot load. The
HarmonyOS build therefore compiles `native/sqlite` with the OHOS LLVM toolchain
and uses this script to write that library into the unsigned HAP. Sign the HAP
after this step; replacing a file in a signed HAP invalidates its signature.
"""

from __future__ import annotations

import argparse
import os
import stat
import struct
import sys
import tempfile
import zipfile
from pathlib import Path
from typing import NoReturn

TARGET = "libs/arm64-v8a/libsqlite3.so"
AARCH64_EM = 183


def fail(message: str) -> NoReturn:
    print(f"error: {message}", file=sys.stderr)
    raise SystemExit(1)


def validate_library(data: bytes, path: Path) -> None:
    if len(data) < 64 or data[:4] != b"\x7fELF":
        fail(f"{path} is not an ELF file")
    if data[4] != 2:
        fail(f"{path} is not a 64-bit ELF file")
    machine = struct.unpack_from("<H", data, 0x12)[0]
    if machine != AARCH64_EM:
        fail(f"{path} is not an AArch64 ELF file")
    # The dependency strings are enough to catch the glibc prebuilt binary.
    # The intended OHOS build only needs libc.so and contains none of these.
    for marker in (b"ld-linux", b"libc.so.6"):
        if marker in data:
            fail(f"{path} looks like a glibc build ({marker.decode()})")


def patch(hap: Path, library: Path, out: Path | None) -> None:
    if not hap.is_file():
        fail(f"HAP not found: {hap}")
    if not library.is_file():
        fail(f"library not found: {library}")

    library_data = library.read_bytes()
    validate_library(library_data, library)

    with zipfile.ZipFile(hap) as archive:
        entries = archive.infolist()
        matches = [entry for entry in entries if entry.filename == TARGET]
        if len(matches) != 1:
            fail(f"{hap} contains {len(matches)} entries named {TARGET}; expected 1")
        old_size = matches[0].file_size

    output = hap if out is None else out
    output.parent.mkdir(parents=True, exist_ok=True)
    mode = stat.S_IMODE(hap.stat().st_mode)
    temp_name: str | None = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="wb",
            prefix=f".{output.name}.",
            suffix=".tmp",
            dir=output.parent,
            delete=False,
        ) as temp:
            temp_name = temp.name

        with zipfile.ZipFile(temp_name, "w") as target, zipfile.ZipFile(hap) as source:
            for entry in source.infolist():
                data = (
                    library_data
                    if entry.filename == TARGET
                    else source.read(entry)
                )
                target.writestr(entry, data)
            target.comment = source.comment

        with zipfile.ZipFile(temp_name) as check:
            if check.read(TARGET) != library_data:
                fail("replacement did not survive the ZIP rewrite")

        os.chmod(temp_name, mode)
        os.replace(temp_name, output)
        temp_name = None
    finally:
        if temp_name:
            try:
                os.unlink(temp_name)
            except OSError:
                pass

    print(
        f"replaced {TARGET} in {output} "
        f"({old_size} -> {len(library_data)} bytes)"
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--hap", required=True, type=Path)
    parser.add_argument("--lib", required=True, type=Path)
    parser.add_argument(
        "--out",
        type=Path,
        help="write to a new HAP instead of replacing --hap in place",
    )
    args = parser.parse_args()
    patch(args.hap, args.lib, args.out)


if __name__ == "__main__":
    main()
