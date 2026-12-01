#!/bin/bash
# analyze_so8.sh — raw .dynamic dump for libg.so + hayday lib dynamic check
cd "${HAYDAY_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}" || exit 1
SO="work/so_extracted"
OUT="work/analysis"
mkdir -p "$OUT"
exec > "$OUT/so8.log" 2>&1

python3 - <<'PYEOF'
import struct
def dump_dyn(path, dyn_off, size):
    d=open(path,"rb").read()
    print(f"\n##### {path} — raw .dynamic @ fileoff {dyn_off:#x}, {size} bytes #####")
    o=dyn_off; i=0
    while o<dyn_off+size:
        tag,val=struct.unpack_from("<qQ",d,o)
        if tag==0: print(f"[{i}] DT_NULL  (table ends, {o-dyn_off}/{size} bytes consumed)"); break
        print(f"[{i}] tag={tag:#x} val={val:#x}")
        o+=16; i+=1

# libg.so: PT_DYNAMIC at fileoff 0x1604a68 size 608 (from so7.log)
dump_dyn("work/so_extracted/libg.so", 0x1604a68, 608)

# hayday lib: find PT_DYNAMIC properly
p="work/so_extracted/libsupercell_hayday.so"
d=open(p,"rb").read()
e_phoff=struct.unpack_from("<Q",d,0x20)[0]
e_phentsize=struct.unpack_from("<H",d,0x36)[0]
e_phnum=struct.unpack_from("<H",d,0x38)[0]
for i in range(e_phnum):
    o=e_phoff+i*e_phentsize
    p_type,p_flags=struct.unpack_from("<II",d,o)
    if p_type==2:
        off=struct.unpack_from("<Q",d,o+8)[0]; sz=struct.unpack_from("<Q",d,o+32)[0]
        dump_dyn(p,off,sz)
PYEOF

echo ""
echo "=== DONE ==="
