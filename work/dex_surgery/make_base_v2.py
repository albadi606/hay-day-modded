#!/usr/bin/env python3
"""Surgical rebuild of base.apk v2:
  - replace classes4.dex (gadget load injected at top of TitanApplication.onCreate)
  - replace classes2.dex (Promon y.C.a fatal-exit neutralized -> log only;
                          v6: y.N.a(ApplicationInfo, ClassLoader) RESTORED in y.A.attachBaseContext
                          for full Promon worker init — fixes v5 dlopen hang)
  - replace classes3.dex (v6: IronSourceInitializer <clinit> loadLibrary NOP'd + create() -> null)
  - add lib/arm64-v8a/libfrida-gadget.so
All other entries copied byte-identical, per-entry compression preserved.
Output is unsigned; run zipalign + apksigner after."""
import os, pathlib, zipfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC_APK  = ROOT / "apk" / "base.apk"
NEW_DEX2 = ROOT / "work" / "dex_surgery" / "classes2_new.dex"   # v6: Promon fatal-exit neutralized + y.N.a(AppInfo,CL) restored
NEW_DEX3 = ROOT / "work" / "dex_surgery" / "classes3_new.dex"   # v6: ironsource loadLibrary NOP'd, create()->null
NEW_DEX4 = ROOT / "work" / "dex_surgery" / "classes4_new.dex"   # gadget load injected
GADGET   = ROOT / "work" / "apktool_base" / "lib" / "arm64-v8a" / "libfrida-gadget.so"
OUT_APK  = ROOT / "build" / "base_gadget_v2_unsigned.apk"

REPLACES = {
    "classes2.dex": NEW_DEX2,
    "classes3.dex": NEW_DEX3,
    "classes4.dex": NEW_DEX4,
}
ADD_ENTRY = "lib/arm64-v8a/libfrida-gadget.so"

new_dexes = {}
for entry, path in REPLACES.items():
    with open(path, "rb") as f:
        data = f.read()
    assert data[:4] == b"dex\n", f"{path} bad magic"
    new_dexes[entry] = data

with open(GADGET, "rb") as f:
    gadget = f.read()
assert gadget[:4] == b"\x7fELF", "gadget not ELF"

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
    zi = zipfile.ZipInfo(ADD_ENTRY, date_time=(2026, 11, 29, 19, 45, 0))
    zi.compress_type = zipfile.ZIP_DEFLATED
    zi.external_attr = 0o755 << 16
    zout.writestr(zi, gadget)

print("wrote", OUT_APK)
print("size:", os.path.getsize(OUT_APK))
