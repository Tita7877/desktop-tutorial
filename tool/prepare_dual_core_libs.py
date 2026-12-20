#!/usr/bin/env python3
"""Prepare the two gomobile cores so they can live in one Android APK.

Both ``libv2ray.aar`` (Xray-core) and ``libbox.aar`` (sing-box) are gomobile
bindings: each one ships its own ``go/*`` Java classes plus a Go runtime. D8
refuses to build an APK that contains ``go.Seq`` twice, and two Go runtimes
cannot be loaded into the same process.

This script makes exactly one Java copy of ``go/*`` (sing-box's) and makes the
native library load explicit:

* ``android/app/libs/libv2ray-nogo.aar`` - Xray bindings without ``go/*``
  classes; the native ``libgojni.so`` is still inside.
* ``android/libs/libbox-patched.aar`` - sing-box with the automatic
  ``System.loadLibrary("box")`` removed from ``go.Seq``'s static initializer.
* ``android/app/libs/go-stubs.jar`` - compile-only ``go/*`` classes from the
  patched libbox, so the Xray bindings compile against the same API.

At runtime only one runtime is ever loaded (see ``CoreManager.init`` and the
``loadSingBox`` method channel call), selected by the "core" setting and
applied on the next app start.

Usage:
    python tool/prepare_dual_core_libs.py
"""

from __future__ import annotations

import io
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
XRAY_SRC = ROOT / "android" / "app" / "libs" / "libv2ray.aar"
XRAY_DST = ROOT / "android" / "app" / "libs" / "libv2ray-nogo.aar"
BOX_SRC = ROOT / "android" / "libs" / "libbox.aar"
BOX_DST = ROOT / "android" / "libs" / "libbox-patched.aar"
STUBS_DST = ROOT / "android" / "app" / "libs" / "go-stubs.jar"

# ldc "box" (0x12 0x5c) + invokestatic System.loadLibrary (0xb8 0x00 0x5e)
LOAD_BOX = bytes([0x12, 0x5C, 0xB8, 0x00, 0x5E])


def _read_zip(data: bytes) -> dict[str, tuple[zipfile.ZipInfo, bytes]]:
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        return {info.filename: (info, archive.read(info.filename)) for info in archive.infolist()}


def _write_zip(entries: dict[str, tuple[zipfile.ZipInfo, bytes]]) -> bytes:
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as archive:
        for info, data in entries.values():
            archive.writestr(info, data)
    return out.getvalue()


def _require(path: Path) -> None:
    if not path.is_file():
        raise SystemExit(
            f"missing {path}\n"
            "Download libv2ray.aar and libbox.aar first "
            "(see tool/fetch_android_libs.ps1 and README)."
        )


def strip_go_from_xray() -> None:
    _require(XRAY_SRC)
    with zipfile.ZipFile(XRAY_SRC) as zin:
        entries = {i.filename: (i, zin.read(i.filename)) for i in zin.infolist()}

    classes = _read_zip(entries["classes.jar"][1])
    kept = {name: value for name, value in classes.items() if not name.startswith("go/")}
    removed = len(classes) - len(kept)
    if kept == classes:
        raise SystemExit("libv2ray.aar has no go/* classes - already patched?")

    entries["classes.jar"] = (entries["classes.jar"][0], _write_zip(kept))
    with zipfile.ZipFile(XRAY_DST, "w", zipfile.ZIP_DEFLATED) as zout:
        for info, data in entries.values():
            zout.writestr(info, data)
    print(f"libv2ray-nogo.aar: removed {removed} go/* classes, kept {len(kept)}")


def patch_libbox() -> dict[str, tuple[zipfile.ZipInfo, bytes]]:
    _require(BOX_SRC)
    with zipfile.ZipFile(BOX_SRC) as zin:
        entries = {i.filename: (i, zin.read(i.filename)) for i in zin.infolist()}

    classes = _read_zip(entries["classes.jar"][1])
    seq_info, seq_data = classes["go/Seq.class"]
    position = seq_data.find(LOAD_BOX)
    if position < 0:
        if seq_data.count(LOAD_BOX) == 0:
            print("libbox.aar: go.Seq has no automatic loadLibrary call, nothing to patch")
        else:  # pragma: no cover - defensive
            raise SystemExit("unexpected go.Seq bytecode")
    else:
        patched = bytearray(seq_data)
        patched[position : position + len(LOAD_BOX)] = b"\x00" * len(LOAD_BOX)
        classes["go/Seq.class"] = (seq_info, bytes(patched))
        entries["classes.jar"] = (entries["classes.jar"][0], _write_zip(classes))

    with zipfile.ZipFile(BOX_DST, "w", zipfile.ZIP_DEFLATED) as zout:
        for info, data in entries.values():
            zout.writestr(info, data)
    print(f"libbox-patched.aar: {BOX_DST.stat().st_size / 1024 / 1024:.1f} MB")

    with zipfile.ZipFile(STUBS_DST, "w", zipfile.ZIP_DEFLATED) as zout:
        for name, (info, data) in classes.items():
            if name.startswith("go/"):
                zout.writestr(info, data)
    print(f"go-stubs.jar: {STUBS_DST.stat().st_size / 1024:.1f} KB")
    return classes


def main() -> int:
    strip_go_from_xray()
    patch_libbox()
    print("done - rebuild with: flutter build apk --release --split-per-abi")
    return 0


if __name__ == "__main__":
    sys.exit(main())
