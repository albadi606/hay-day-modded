#!/bin/bash
# analyze_so6.sh — unpacker follow-up + PH[10] data dump + hayday dynstr
cd "${HAYDAY_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}" || exit 1
SO="work/so_extracted"
OUT="work/analysis"
mkdir -p "$OUT"
exec > "$OUT/so6.log" 2>&1

echo "=== A. statistical test: is fileoff 0x15F9E74 real code or encrypted? ==="
python3 - <<'PYEOF'
import struct
d=open("work/so_extracted/libg.so","rb").read()
def branch_stats(off,n=64):
    br=0; cond=0
    for i in range(n):
        w=struct.unpack_from("<I",d,off+i*4)[0]
        op=w>>26
        if op==0b000101: br+=1          # unconditional b
        elif 0b010100<=op<=0b010111: cond+=1  # conditional b
    return br,cond
print("thunk region 0x15F9E74:",branch_stats(0x15F9E74))
print("control ENC 0x800000 :",branch_stats(0x800000))
print("control ENC 0x900000 :",branch_stats(0x900000))
print("DT_INIT stub 0x15FE340:",branch_stats(0x15FE340,16))
PYEOF

echo ""
echo "=== B. disasm vaddr 0x1605b68 (fileoff 0x15FFB68) — first thunk target ==="
python3 - <<'PYEOF'
from capstone import Cs, CS_ARCH_ARM64, CS_MODE_ARM
d=open("work/so_extracted/libg.so","rb").read()
md=Cs(CS_ARCH_ARM64,CS_MODE_ARM)
chunk=d[0x15FFB68:0x15FFB68+0x600]
for i in md.disasm(chunk,0x1605b68):
    print(f"0x{i.address:x}: {i.mnemonic} {i.op_str}")
PYEOF

echo ""
echo "=== C. dump ALL strings in PH[10] (file 0x1600000..0x1604d84) with offsets ==="
python3 - <<'PYEOF'
import re
d=open("work/so_extracted/libg.so","rb").read()
seg=d[0x1600000:0x1604d84]
out=[]
for m in re.finditer(rb"[\x20-\x7e]{5,}", seg):
    out.append(f"file 0x{0x1600000+m.start():08x}: {m.group().decode('latin1')}")
open("work/analysis/libg_ph10_strings.txt","w").write("\n".join(out))
print(len(out),"strings; first 120:")
print("\n".join(out[:120]))
PYEOF

echo ""
echo "=== D. hayday lib .dynstr full dump + symtab raw re-parse ==="
python3 - <<'PYEOF'
import struct
p="work/so_extracted/libsupercell_hayday.so"
d=open(p,"rb").read()
st=d[0x24d0:0x24d0+2726]
strs=[s.decode("latin1") for s in st.split(b"\0") if len(s)>=3]
print(len(strs),"dynstr strings; full list:")
for i,s in enumerate(strs): print(i,repr(s))
print("--- raw symtab entries from 0x2f8 (no skip) ---")
def cstr(o):
    e=st.find(b"\0",o); return st[o:e].decode("latin1","replace") if o<len(st) else "<oob>"
for i in range(12):
    off=0x2f8+i*24
    name,info,other,shndx = struct.unpack_from("<IBBH", d, off)
    value,size = struct.unpack_from("<QQ", d, off+8)
    print(f"idx {i}: name_off={name} ({cstr(name)}) info=0x{info:x} shndx={shndx} value=0x{value:x} size={size}")
PYEOF

echo ""
echo "=== DONE ==="
