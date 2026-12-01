#!/bin/bash
SO=/tmp/scid/libsupercell_hayday.so
echo "=== FULL dynsym table ==="
readelf --dyn-syms "$SO" 2>&1 | head -100
echo "=== .dynstr raw content (all strings) ==="
dd if="$SO" bs=1 skip=$((0x24d0)) count=$((0xaa6)) 2>/dev/null | tr '\0' '\n' | grep -v '^$' | head -80
echo "=== init_array pointers (53 x u64 at fileoff 0x6f7d88) ==="
python3 - "$SO" <<'PYEOF'
import struct, sys
data = open(sys.argv[1],'rb').read()
base = 0x6f7d88
ptrs = struct.unpack_from('<53Q', data, base)
for i,p in enumerate(ptrs):
    print(f"init_array[{i:2d}] = {p:#x}")
PYEOF
echo "=== disasm init_array[0] first 0x600 bytes ==="
python3 - "$SO" <<'PYEOF' > /tmp/scid/init0_addr.txt
import struct, sys
data = open(sys.argv[1],'rb').read()
p0 = struct.unpack_from('<Q', data, 0x6f7d88)[0]
print(hex(p0))
PYEOF
ADDR=$(cat /tmp/scid/init0_addr.txt)
END=$(( $(cat /tmp/scid/init0_addr.txt) + 0x600 ))
objdump -d --start-address=$ADDR --stop-address=$END "$SO" > /tmp/scid/init0_disasm.txt 2>&1
wc -l /tmp/scid/init0_disasm.txt
head -80 /tmp/scid/init0_disasm.txt
echo "=== PLT calls in init0 region ==="
grep -oE 'bl\s+0x[0-9a-f]+ <[^>]*>' /tmp/scid/init0_disasm.txt | sort | uniq -c | sort -rn | head -20
