#!/bin/bash
# analyze_so5.sh — real unpacker disasm + fixed symtab parses + raw string scan
cd "${HAYDAY_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}" || exit 1
SO="work/so_extracted"
OUT="work/analysis"
mkdir -p "$OUT"
exec > "$OUT/so5.log" 2>&1

echo "=== A. disasm REAL unpacker @ vaddr 0x1601e74 (fileoff 0x15F9E74) ==="
python3 - <<'PYEOF'
from capstone import Cs, CS_ARCH_ARM64, CS_MODE_ARM
d=open("work/so_extracted/libg.so","rb").read()
md=Cs(CS_ARCH_ARM64,CS_MODE_ARM)
# disasm 0x15F9E74 .. end of PH[9] (file 0x15FE3D4), then a bit into next region
chunk=d[0x15F9E74:0x15FE3D4+0x200]
for i in md.disasm(chunk,0x1601e74):
    print(f"0x{i.address:x}: {i.mnemonic} {i.op_str}")
PYEOF

echo ""
echo "=== B. libg.so .dynsym (skip null idx0; symtab file 0x2f8, strtab file 0x1600218) ==="
python3 - <<'PYEOF'
import struct
d=open("work/so_extracted/libg.so","rb").read()
strtab=d[0x1600218:0x1600218+18511]
def cstr(o):
    if o>=len(strtab): return "<oob>"
    e=strtab.find(b"\0",o); return strtab[o:e].decode("latin1","replace")
syms=[]; off=0x2f8+24  # skip null entry 0
end=0x8850            # .rela starts here (vaddr==fileoff in PH[1])
while off+24<=end:
    name,info,other,shndx = struct.unpack_from("<IBBH", d, off)
    value,size = struct.unpack_from("<QQ", d, off+8)
    if name==0 and value==0: break
    syms.append((name,info,value,size)); off+=24
print(len(syms),"syms")
defined=[s for s in syms if s[2] and (s[1]&0xf)==2]
print(len(defined),"defined functions; ALL of them:")
for name,info,value,size in sorted(defined,key=lambda s:s[2]):
    print(f"vaddr 0x{value:08x} size={size:<7d} {cstr(name)}")
PYEOF

echo ""
echo "=== C. libsupercell_hayday.so .dynsym (file 0x2f8, strtab file 0x24d0 sz 2726) ==="
python3 - <<'PYEOF'
import struct
p="work/so_extracted/libsupercell_hayday.so"
d=open(p,"rb").read()
strtab=d[0x24d0:0x24d0+2726]
def cstr(o):
    if o>=len(strtab): return "<oob>"
    e=strtab.find(b"\0",o); return strtab[o:e].decode("latin1","replace")
syms=[]; off=0x2f8+24
# .text starts at vaddr 0x16edc0; symtab must end before next section data. Scan with validation.
for i in range(3000):
    if off+24>len(d): break
    name,info,other,shndx = struct.unpack_from("<IBBH", d, off)
    value,size = struct.unpack_from("<QQ", d, off+8)
    if name==0 and value==0: break
    if name>=len(strtab) or value>0x720000: 
        print("validation stop at idx",i); break
    syms.append((name,info,value,size)); off+=24
print(len(syms),"syms")
for name,info,value,size in syms:
    if (info&0xf)==2 and value:  # defined functions
        print(f"vaddr 0x{value:08x} size={size:<7d} {cstr(name)}")
PYEOF

echo ""
echo "=== D. raw byte scan libg.so for protocol strings (definitive plaintext check) ==="
python3 - <<'PYEOF'
d=open("work/so_extracted/libg.so","rb").read()
needles=[b"haydaygame",b"hayday",b".com",b"ClientHello",b"ServerHello",b"LoginMessage",
         b"OwnHomeData",b"KeepAlive",b"OutOfSync",b"9339",b"pepper",b"nacl",b"crypto",
         b"frida",b"/proc/",b"ptrace",b"supercell",b"titan",b"tcp",b"udp"]
for n in needles:
    idx=d.find(n)
    if idx>=0:
        # count occurrences (cap 50)
        cnt=0; pos=0
        while True:
            pos=d.find(n,pos)
            if pos<0 or cnt>=50: break
            cnt+=1; pos+=1
        print(f"FOUND {n!r} x{cnt}, first @ file 0x{idx:x}")
    else:
        print(f"absent {n!r}")
PYEOF

echo ""
echo "=== E. hayday lib .init_array raw dump (fileoff 0x6F7D88, size 552) ==="
python3 - <<'PYEOF'
import struct
p="work/so_extracted/libsupercell_hayday.so"
d=open(p,"rb").read()
base=0x6F7D88
ptrs=[struct.unpack_from("<Q",d,base+i*8)[0] for i in range(552//8)]
nz=[p for p in ptrs if p]
print("total slots:",len(ptrs),"nonzero:",len(nz))
for i,p in enumerate(ptrs):
    if p: print(f"slot {i}: 0x{p:x}")
PYEOF

echo ""
echo "=== DONE ==="
