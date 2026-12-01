#!/bin/bash
# analyze_so4.sh — symbol tables, entropy map, capstone disasm. Logs to analysis/so4.log
cd "${HAYDAY_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}" || exit 1
SO="work/so_extracted"
OUT="work/analysis"
mkdir -p "$OUT"
exec > "$OUT/so4.log" 2>&1

echo "=== A. libg.so REAL .dynstr (fileoff 0x1600218, size 18511) ==="
python3 - <<'PYEOF'
d = open("work/so_extracted/libg.so","rb").read()
blob = d[0x1600218:0x1600218+18511]
open("work/analysis/libg_dynstr.txt","wb").write(blob)
strs=[s.decode("latin1") for s in blob.split(b"\0") if len(s)>=3]
print(len(strs),"strings; full list:")
for i,s in enumerate(strs): print(i,repr(s))
PYEOF

echo ""
echo "=== B. libg.so per-4KB entropy map ==="
python3 - <<'PYEOF'
import math, collections
d = open("work/so_extracted/libg.so","rb").read()
n=len(d); CH=0x1000
def ent(b):
    if not b: return 0.0
    c=collections.Counter(b); e=0.0; L=len(b)
    for v in c.values():
        p=v/L; e-=p*math.log2(p)
    return e
runs=[]; cur=None
for off in range(0,n,CH):
    b=d[off:off+CH]; e=ent(b)
    tag = "PLAIN" if e<6.5 else ("MID  " if e<7.3 else "ENC  ")
    if cur and cur[2]==tag: cur[1]=off+CH
    else:
        if cur: runs.append(cur)
        cur=[off,off+CH,tag]
if cur: runs.append(cur)
for a,b,t in runs: print(f"0x{a:08x}-0x{b:08x} {t}")
print("--- spot checks ---")
for name,off,sz in [("symtab@0x2f8",0x2f8,0x1000),("rela@0x8850",0x8850,0x4000),("eh_frame@0x4b60d0",0x4b60d0,0x4000)]:
    print(name,"entropy",round(ent(d[off:off+sz]),3))
PYEOF

echo ""
echo "=== C. parse libg.so .dynsym (vaddr 0x2f8 = file 0x2f8; STRTAB file 0x1600218) ==="
python3 - <<'PYEOF'
import struct
d=open("work/so_extracted/libg.so","rb").read()
strtab=d[0x1600218:0x1600218+18511]
def cstr(o):
    if o>=len(strtab): return "<oob>"
    e=strtab.find(b"\0",o); return strtab[o:e].decode("latin1","replace")
syms=[]; off=0x2f8
for i in range(4000):
    name,info,other,shndx = struct.unpack_from("<IBBH", d, off)
    value,size = struct.unpack_from("<QQ", d, off+8)
    if name==0 and value==0: break
    syms.append((name,info,value,size)); off+=24
print(len(syms),"syms parsed; first 15 raw:")
for s in syms[:15]: print(" ",s[3],cstr(s[0]),hex(s[2]))
print("--- defined functions (value!=0) ---")
cnt=0
for name,info,value,size in syms:
    if value and (info&0xf)==2:
        nm=cstr(name); print(f"vaddr 0x{value:08x} size={size:<7d} {nm}")
        cnt+=1
print("total defined funcs:",cnt)
PYEOF

echo ""
echo "=== D. libsupercell_hayday.so sections + JNI_OnLoad address ==="
python3 - <<'PYEOF'
import struct
p="work/so_extracted/libsupercell_hayday.so"
d=open(p,"rb").read()
e_shoff=struct.unpack_from("<Q",d,0x28)[0]
e_shentsize=struct.unpack_from("<H",d,0x3A)[0]
e_shnum=struct.unpack_from("<H",d,0x3C)[0]
e_shstrndx=struct.unpack_from("<H",d,0x3E)[0]
secs=[]
for i in range(e_shnum):
    o=e_shoff+i*e_shentsize
    secs.append(struct.unpack_from("<IIQQQQIIB",d,o))  # name,type,flags,addr,offset,size,link,info,addralign
shstr=d[secs[e_shstrndx][4]:]
def secname(n):
    e=shstr.find(b"\0",n); return shstr[n:e].decode()
print("sections:",[(secname(s[0]),hex(s[3]),s[5]) for s in secs])
dynsym=[s for s in secs if secname(s[0])==".dynsym"]
dynstr=[s for s in secs if secname(s[0])==".dynstr"]
if dynsym and dynstr:
    st=d[dynstr[0][4]:dynstr[0][4]+dynstr[0][5]]
    def cstr(o):
        e=st.find(b"\0",o); return st[o:e].decode("latin1","replace") if o<len(st) else "?"
    print("--- exported / JNI symbols ---")
    for i in range(dynsym[0][5]//24):
        off=dynsym[0][4]+i*24
        name,info,other,shndx=struct.unpack_from("<IBBH",d,off)
        value,size=struct.unpack_from("<QQ",d,off+8)
        nm=cstr(name) if name else ""
        if "JNI" in nm or (value and (info&0xf)==2):
            print(f"{nm} -> vaddr 0x{value:x}")
PYEOF

echo ""
echo "=== E. disasm libsupercell_hayday.so JNI_OnLoad (first ~64 insns) ==="
python3 - <<'PYEOF'
import struct, subprocess
from capstone import Cs, CS_ARCH_ARM64, CS_MODE_ARM
p="work/so_extracted/libsupercell_hayday.so"
d=open(p,"rb").read()
# reuse section parse to find JNI_OnLoad vaddr (code segment is identity-mapped: fileoff==vaddr)
e_shoff=struct.unpack_from("<Q",d,0x28)[0]
e_shentsize=struct.unpack_from("<H",d,0x3A)[0]
e_shnum=struct.unpack_from("<H",d,0x3C)[0]
e_shstrndx=struct.unpack_from("<H",d,0x3E)[0]
secs=[]
for i in range(e_shnum):
    o=e_shoff+i*e_shentsize
    secs.append(struct.unpack_from("<IIQQQQIIB",d,o))
shstr=d[secs[e_shstrndx][4]:]
def secname(n):
    e=shstr.find(b"\0",n); return shstr[n:e].decode()
dynsym=[s for s in secs if secname(s[0])==".dynsym"][0]
ds=[s for s in secs if secname(s[0])==".dynstr"][0]
st=d[ds[4]:ds[4]+ds[5]]
target=None
for i in range(dynsym[5]//24):
    off=dynsym[4]+i*24
    name,info,other,shndx=struct.unpack_from("<IBBH",d,off)
    value,size=struct.unpack_from("<QQ",d,off+8)
    e=st.find(b"\0",name); nm=st[name:e].decode("latin1","replace") if name else ""
    if nm=="JNI_OnLoad": target=value; break
if not target:
    print("JNI_OnLoad vaddr not found"); raise SystemExit
print(f"disassembling JNI_OnLoad @ 0x{target:x}")
md=Cs(CS_ARCH_ARM64,CS_MODE_ARM)
for i in md.disasm(d[target:target+0x280],target):
    print(f"0x{i.address:x}: {i.mnemonic} {i.op_str}")
PYEOF

echo ""
echo "=== F. disasm libg.so DT_INIT stub (fileoff 0x15fe340 = vaddr 0x1606340) ==="
python3 - <<'PYEOF'
from capstone import Cs, CS_ARCH_ARM64, CS_MODE_ARM
d=open("work/so_extracted/libg.so","rb").read()
md=Cs(CS_ARCH_ARM64,CS_MODE_ARM)
chunk=d[0x15fe340:0x15fe340+0x800]
print("NOTE: PH[9] ends at file 0x15fe3d4; bytes beyond are PH[10] data")
for i in md.disasm(chunk,0x1606340):
    print(f"0x{i.address:x}: {i.mnemonic} {i.op_str}")
PYEOF

echo ""
echo "=== G. readelf sanity on hayday lib ==="
readelf -h "$SO/libsupercell_hayday.so" 2>&1 | head -15
ls -la "$OUT/hayday_dynsyms.txt" 2>&1

echo ""
echo "=== DONE ==="
