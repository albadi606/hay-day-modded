#!/bin/bash
# analyze_so11.sh — PH[9] protector segment: fine-grained entropy + full disasm of key regions
cd "${HAYDAY_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}" || exit 1
SO="work/so_extracted"
OUT="work/analysis"
mkdir -p "$OUT"
exec > "$OUT/so11.log" 2>&1

python3 - <<'PYEOF'
import struct, math
from collections import Counter
d=open("work/so_extracted/libg.so","rb").read()

def ent(b):
    if not b: return 0.0
    c=Counter(b); n=len(b)
    return -sum((v/n)*math.log2(v/n) for v in c.values())

print("=== A. PH[9] fine-grained entropy (1KB blocks, fileoff 0x15a4000..0x15fe3d4) ===")
start,end=0x15a4000,0x15fe3d4
runs=[]; cur=None
for off in range(start,end,0x400):
    e=ent(d[off:off+0x400])
    cls="ENC" if e>7.5 else ("ZERO" if e<0.01 else "PLAIN")
    if cur and cur[2]==cls: cur[1]=off+0x400
    else:
        if cur: runs.append(cur)
        cur=[off,off+0x400,cls]
runs.append(cur)
for a,b,c in runs:
    print(f"  file {a:#010x}..{b:#010x} ({(b-a)//0x400}KB) {c}")

print("\n=== B. DT_INIT stub raw bytes @ fileoff 0x15fe340 (vaddr 0x1606340) ===")
chunk=d[0x15fe340:0x15fe340+0x80]
for i in range(0,len(chunk),4):
    w=struct.unpack_from("<I",d,0x15fe340+i)[0]
    print(f"  fileoff {0x15fe340+i:#010x} (vaddr {0x1606340+i:#010x}): 0x{w:08x}")

print("\n=== C. disasm vaddr 0x1606340 (DT_INIT) — 24 insns ===")
from capstone import Cs, CS_ARCH_ARM64, CS_MODE_ARM
md=Cs(CS_ARCH_ARM64,CS_MODE_ARM)
for i in md.disasm(d[0x15fe340:0x15fe340+96],0x1606340):
    print(f"  0x{i.address:x}: {i.mnemonic} {i.op_str}")

print("\n=== D. disasm vaddr 0x1601e74 (bl target) — first 24 insns ===")
for i in md.disasm(d[0x15f9e74:0x15f9e74+96],0x1601e74):
    print(f"  0x{i.address:x}: {i.mnemonic} {i.op_str}")

print("\n=== E. what's around the zero region? scan fileoff 0x15fa000..0x15fe340 for non-zero runs ===")
seg=d[0x15fa000:0x15fe340]
nz=[i for i,b in enumerate(seg) if b]
if nz:
    print(f"  {len(nz)} nonzero bytes; first at fileoff {0x15fa000+nz[0]:#x}, last at {0x15fa000+nz[-1]:#x}")
else:
    print("  ALL ZERO from 0x15fa000 to 0x15fe340")

print("\n=== F. full disasm of PH[9] PLAIN code regions (skip zeros/ENC) ===")
# find contiguous non-zero, low-entropy executable-looking areas and disasm them
import re
for a,b,c in runs:
    if c=="PLAIN":
        sub=d[a:b]
        # only disasm if it looks like code (has some branch density)
        br=0; n=len(sub)//4
        for i in range(n):
            w=struct.unpack_from("<I",sub,i*4)[0]
            if (w>>26)==0b000101: br+=1
        print(f"\n--- PLAIN region file {a:#x}..{b:#x} (vaddr {a+0x8000:#x}) branch-density={br}/{n} ---")
        if n>0 and br>=2 or ent(sub)<5:
            for i in md.disasm(sub,a+0x8000):
                print(f"  0x{i.address:x}: {i.mnemonic} {i.op_str}")
PYEOF

echo ""
echo "=== DONE ==="
