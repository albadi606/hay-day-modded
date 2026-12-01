#!/bin/bash
# analyze_so9.sh — control: .dynamic of libscid_sdk.so + resolve libg NEEDED names
cd "${HAYDAY_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}" || exit 1
SO="work/so_extracted"
OUT="work/analysis"
mkdir -p "$OUT"
exec > "$OUT/so9.log" 2>&1

python3 - <<'PYEOF'
import struct, zipfile, os
APK="apk/split_config.arm64_v8a.apk"
z=zipfile.ZipFile(APK)
names=[n for n in z.namelist() if n.endswith(".so")]
print("libs in arm64 split:", names)

def dyn_dump(data, label):
    e_phoff=struct.unpack_from("<Q",data,0x20)[0]
    e_phentsize=struct.unpack_from("<H",data,0x36)[0]
    e_phnum=struct.unpack_from("<H",data,0x38)[0]
    for i in range(e_phnum):
        o=e_phoff+i*e_phentsize
        p_type,p_flags=struct.unpack_from("<II",data,o)
        if p_type==2:
            off=struct.unpack_from("<Q",data,o+8)[0]; sz=struct.unpack_from("<Q",data,o+32)[0]
            print(f"\n##### {label} .dynamic @ {off:#x} ({sz}B) #####")
            o2=off; i2=0
            while o2<off+sz:
                tag,val=struct.unpack_from("<qQ",data,o2)
                if tag==0: break
                print(f"[{i2}] tag={tag:#x} val={val:#x}")
                o2+=16; i2+=1

# control lib
ctrl=z.read("lib/arm64-v8a/libscid_sdk.so")
open("/tmp/scid.so","wb").write(ctrl)
dyn_dump(ctrl,"libscid_sdk.so (CONTROL)")

# resolve libg NEEDED + SONAME names via its real strtab (vaddr 0x1608218 -> fileoff 0x1600218, size 0x2a60)
d=open("work/so_extracted/libg.so","rb").read()
st_off=0x1600218; st=d[st_off:st_off+0x2a60]
def cstr(x):
    e=st.find(b"\0",x); return st[x:e].decode("latin1","replace") if 0<=x<len(st) else f"<oob {x:#x}>"
print("\n=== libg.so NEEDED/SONAME (via strtab @ fileoff 0x1600218) ===")
for off in [0x47b2,0x47c1,0x47cf,0x47d9,0x478d,0x47ee,0x47f9,0x480a,0x4814,0x4829,0x479b,0x4836,0x47a3]:
    print(f"  NEEDED: {cstr(off)}")
print("  SONAME:", cstr(0x4847))

# also dump the strtab fully for later reference (it's only 10.8KB)
open("work/analysis/libg_dynstr.txt","w").write("\n".join(s.decode('latin1') for s in st.split(b"\0") if s))
print("dynstr dumped -> libg_dynstr.txt")

# sanity: is fileoff 0x278a00 really JMPREL (RELA entries)? show first 4
print("\n=== first 4 words at vaddr/fileoff 0x278a00 (should be R_AARCH64_JMP_SLOT relocations) ===")
for i in range(4):
    r_off,r_info=struct.unpack_from("<QQ",d,0x278a00+i*24)
    print(f"  rel[{i}]: offset={r_off:#x} info={r_info:#x} (type={(r_info&0xffffffff):#x}, sym={(r_info>>32)})")

# and first 1 of DT_RELA @ 0x8850
r_off,r_info=struct.unpack_from("<QQ",d,0x8850)
print(f"  rela[0] @0x8850: offset={r_off:#x} info={r_info:#x}")
PYEOF

echo ""
echo "=== DONE ==="
