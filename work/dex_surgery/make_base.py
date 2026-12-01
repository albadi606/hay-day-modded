#!/usr/bin/env python3
"""Surgical rebuild of base.apk: replace classes4.dex (gadget load injected) and add
lib/arm64-v8a/libfrida-gadget.so. All other entries are copied byte-identical,
preserving per-entry compression method. Output is unsigned; run zipalign + apksigner after."""
import pathlib, sys, zipfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC_APK  = ROOT / "apk" / "base.apk"
NEW_DEX  = ROOT / "work" / "dex_surgery" / "classes4_new.dex"
GADGET   = ROOT / "work" / "apktool_base" / "lib" / "arm64-v8a" / "libfrida-gadget.so"
OUT_APK  = ROOT / "build" / "base_gadget_unsigned.apk"

REPLACE_ENTRY = "classes4.dex"
ADD_ENTRY     = "lib/arm64-v8a/libfrida-gadget.so"

with open(NEW_DEX, "rb") as f:
    new_dex = f.read()
assert new_dex[:4] == b"dex\n", "new dex bad magic"
with open(GADGET, "rb") as f:
    gadget = f.read()
assert gadget[:4] == b"\x7fELF", "gadget not ELF"

zin = zipfile.ZipFile(SRC_APK, "r")
names = zin.namelist()
dexes = [n for n in names if n.endswith(".dex")]
print("dex entries:", dexes)
assert REPLACE_ENTRY in names, "classes4.dex missing from base.apk"
assert not any(n.startswith("lib/") for n in names), "base.apk unexpectedly has lib/ entries"

OUT_APK.parent.mkdir(parents=True, exist_ok=True)
with zipfile.ZipFile(OUT_APK, "w") as zout:
    for info in zin.infolist():
        data = zin.read(info.filename)
        if info.filename == REPLACE_ENTRY:
            data = new_dex
        # preserve original ZipInfo (compress_type, date_time, attrs)
        zi = zipfile.ZipInfo(info.filename, date_time=info.date_time)
        zi.compress_type = info.compress_type
        zi.external_attr = info.external_attr
        zi.create_system = info.create_system
        zout.writestr(zi, data)
    # append gadget (deflated to keep APK small; extractNativeLibs=true so loader extracts it)
    zi = zipfile.ZipInfo(ADD_ENTRY, date_time=(2026, 11, 29, 19, 35, 0))
    zi.compress_type = zipfile.ZIP_DEFLATED
    zi.external_attr = 0o755 << 16
    zout.writestr(zi, gadget)

print("wrote", OUT_APK)
import os
print("size:", os.path.getsize(OUT_APK))
