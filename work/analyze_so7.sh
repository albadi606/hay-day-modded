#!/bin/bash
# analyze_so7.sh — RIGOROUS ELF vaddr->fileoff mapping + .dynamic ground truth
cd "${HAYDAY_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}" || exit 1
SO="work/so_extracted"
OUT="work/analysis"
mkdir -p "$OUT"
exec > "$OUT/so7.log" 2>&1

python3 - <<'PYEOF'
import struct, sys
P="work/so_extracted/libg.so"
d=open(P,"rb").read()
print("file size:",hex(len(d)))

# ELF64 header
assert d[:4]==b"\x7fELF", "not ELF"
e_shoff=struct.unpack_from("<Q",d,0x28)[0]
e_phoff=struct.unpack_from("<Q",d,0x20)[0]
e_phentsize=struct.unpack_from("<H",d,0x36)[0]
e_phnum=struct.unpack_from("<H",d,0x38)[0]
print("phoff",hex(e_phoff),"phnum",e_phnum,"shoff",hex(e_shoff))

# Program headers
def v2f(vaddr):
    for i in range(e_phnum):
        o=e_phoff+i*e_phentsize
        p_type,p_flags=struct.unpack_from("<II",d,o)
        p_offset,p_vaddr,p_paddr=struct.unpack_from("<QQQ",d,o+8)
        p_filesz,p_memsz,align=struct.unpack_from("<QQQ",d,o+32)
        if p_type==1 and vaddr>=p_vaddr and vaddr<p_vaddr+p_filesz:
            return p_offset+(vaddr-p_vaddr),i,p_offset-(p_vaddr),p_flags,p_filesz,p_memsz
    return None,None,None,None,0,0

print("\n=== PROGRAM HEADERS (PT_LOAD only) ===")
for i in range(e_phnum):
    o=e_phoff+i*e_phentsize
    p_type,p_flags=struct.unpack_from("<II",d,o)
    p_offset,p_vaddr,p_paddr=struct.unpack_from("<QQQ",d,o+8)
    p_filesz,p_memsz,align=struct.unpack_from("<QQQ",d,o+32)
    if p_type==1:
        flg="R" if p_flags&4 else "-"
        flg+="W" if p_flags&2 else "-"
        flg+="X" if p_flags&1 else "-"
        print(f"PH[{i}] off={p_offset:#010x} vaddr={p_vaddr:#010x} filesz={p_filesz:#010x} memsz={p_memsz:#010x} {flg} delta(off-vaddr)={p_offset-p_vaddr:#x}")

# .dynamic: find PT_DYNAMIC
dyn_off=None; dyn_size=0
for i in range(e_phnum):
    o=e_phoff+i*e_phentsize
    p_type,p_flags=struct.unpack_from("<II",d,o)
    if p_type==2:
        dyn_off=struct.unpack_from("<Q",d,o+8)[0]
        dyn_size=struct.unpack_from("<Q",d,o+32)[0]
print("\nPT_DYNAMIC at fileoff",hex(dyn_off),"size",dyn_size)

tags={}
o=dyn_off
while o<dyn_off+dyn_size:
    tag,val=struct.unpack_from("<qQ",d,o)
    if tag==0: break
    tags.setdefault(tag,[]).append(val)
    o+=16
N={0x1:"NEEDED",0xe:"SONAME",0x10:"SYMTAB",0x11:"STRTAB",0xa:"PLTGOT",0xb:"PLTREL",
   0xd:"HASH",0x19:"GNU_HASH",0x2:"STRSZ",0x3:"SYMENT",0x6:"INIT",0x7:"FINI",
   0x13:"INIT_ARRAY",0x14:"INIT_ARRAYSZ",0x15:"FINI_ARRAY",0x16:"FINI_ARRAYSZ",
   0x1a:"VERDEF",0x23:"VERNEED"}
print("\n=== .dynamic (ground truth) ===")
for t in sorted(tags):
    nm=N.get(t,hex(t))
    vals=tags[t]
    if t==0x1:
        # NEEDED -> strtab names
        st=tags[0x11][0]; ssz=tags[0x2][0]
        def cstr(x):
            e=d.find(b"\0",x); return d[x:e].decode("latin1","replace")
        vals=[cstr(v) for v in vals]
    print(f"DT_{nm}: {[hex(v) if isinstance(v,int) else v for v in vals]}")

symtab=tags[0x10][0]; strtab=tags[0x11][0]; strsz=tags[0x2][0]
init=tags.get(0x6,[None])[0]
initarr=tags.get(0x13,[None])[0]; initarsz=tags.get(0x14,[0])[0]

def cstr(x):
    e=d.find(b"\0",x); return d[x:e].decode("latin1","replace") if x<len(d) else "<oob>"

print("\n=== ADDRESS RESOLUTION (vaddr -> fileoff via PH map) ===")
for label,v in [("DT_INIT",init),("DT_INIT_ARRAY",initarr),("JNI_OnLoad?",None)]:
    if v is None: continue
    o,i,delta,flg,fsz,msz=v2f(v)
    print(f"{label}: vaddr={v:#010x} -> PH[{i}] fileoff={o:#010x} (delta {delta:#x}) flags={flg}")

# JNI_OnLoad from symtab
print("\n=== exported defined functions (symtab) ===")
symsize=tags[0x3][0]
nsym=(struct.unpack_from("<Q",d,symtab+0)[0])  # not reliable; iterate
cnt=0; out=[]
i=1
while True:
    off=symtab+i*symsize
    if off+24>len(d): break
    name,info,other,shndx=struct.unpack_from("<IBBH",d,off)
    value,size=struct.unpack_from("<QQ",d,off+8)
    if name==0 and value==0: break
    if (info&0xf)==2 and shndx!=0 and 0<value<len(d):
        nm=cstr(strtab+name)
        out.append((value,nm,size))
    i+=1; cnt+=1
    if cnt>4000: break
out.sort()
for v,nm,sz in out:
    o,pi,delta,flg,fsz,msz=v2f(v)
    print(f"  {nm:55s} vaddr={v:#010x} fileoff={(o if pi is not None else -1):#010x} size={sz}")
print("total defined funcs:",len(out))
PYEOF

echo ""
echo "=== DONE ==="
