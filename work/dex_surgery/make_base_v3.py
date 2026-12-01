#!/usr/bin/env python3
"""Surgical rebuild of base.apk v7:
  - replace classes2.dex (v7: y.aI.a(Class,int) RegisterNatives binder calls RESTORED in all
    24 y/* <clinit>s — fixes v6 UnsatisfiedLinkError y.p.d(int); y.N.b() RASP barrier stays NOP'd;
    y.C fatal-exit neutralization + y.A.attachBaseContext y.N.a restore from v6 kept)
  - replace classes3.dex (v6: IronSourceInitializer <clinit> loadLibrary NOP'd + create() -> null, kept)
  - replace classes4.dex (v7: frida-gadget load block REMOVED from TitanApplication.onCreate;
    LibsSideload.loadLibG rewritten as pure-Java /proc/self/mem dumper of the unpacked libg.so)
  - NO gadget .so added (Promon scans /proc/self/maps for "frida"; pure-Java dump needs none).
All other entries copied byte-identical, per-entry compression preserved.
Output is unsigned; run zipalign + apksigner after."""
import os, pathlib, zipfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC_APK  = ROOT / "apk" / "base.apk"
NEW_DEX2 = ROOT / "work" / "dex_surgery" / "classes2_new.dex"   # v7: aI.a RegisterNatives restored (24 files)
NEW_DEX3 = ROOT / "work" / "dex_surgery" / "classes3_new.dex"   # v6: ironsource loadLibrary NOP'd, create()->null (kept)
NEW_DEX4 = ROOT / "work" / "dex_surgery" / "classes4_new.dex"   # v7: gadget block removed; LibsSideload dumper
OUT_APK  = ROOT / "build" / "base_v7_unsigned.apk"

REPLACES = {
    "classes2.dex": NEW_DEX2,
    "classes3.dex": NEW_DEX3,
    "classes4.dex": NEW_DEX4,
}

new_dexes = {}
for entry, path in REPLACES.items():
    with open(path, "rb") as f:
        data = f.read()
    assert data[:4] == b"dex\n", f"{path} bad magic"
    new_dexes[entry] = data

zin = zipfile.ZipFile(SRC_APK, "r")
names = zin.namelist()
for e in REPLACES:
    assert e in names, f"{e} missing from base.apk"
assert not any(n.startswith("lib/") for n in names), "base.apk unexpectedly has lib/ entries"

OUT_APK.parent.mkdir(parents=True, exist_ok=True)
with zipfile.ZipFile(OUT_APK, "w") as zout:
    for info in zin.infolist():
        data = new_dexes.get(info.filename) or zin.read(info.filename)
        zi = zipfile.ZipInfo(info.filename, date_time=info.date_time)
        zi.compress_type = info.compress_type
        zi.external_attr = info.external_attr
        zi.create_system = info.create_system
        zout.writestr(zi, data)

print("wrote", OUT_APK)
print("size:", os.path.getsize(OUT_APK))
