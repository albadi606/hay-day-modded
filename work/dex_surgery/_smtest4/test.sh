#!/bin/bash
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
D="$ROOT/work/dex_surgery/_smtest4"
cd "$D" || exit 1

# T1: trailing comment after instruction
cat > t1.smali <<'EOF'
.class public Lt1;
.super Ljava/lang/Object;

.method public static f()V
    .registers 2

    const/4 v0, 0x1   # trailing comment here
    return-void
.end method
EOF

# T2: control, no trailing comment
cat > t2.smali <<'EOF'
.class public Lt2;
.super Ljava/lang/Object;

.method public static f()V
    .registers 2

    const/4 v0, 0x1
    return-void
.end method
EOF

# T3: register-form shift (pristine-style) + high registers with proper .registers
cat > t3.smali <<'EOF'
.class public Lt3;
.super Ljava/lang/Object;

.method public static g(JJ)J
    .registers 6

    shr-long v0, p0, p1
    ushr-long v2, p0, v0
    add-long v4, v2, p0
    return-wide v4
.end method
EOF

for t in t1 t2 t3; do
  rm -f $t.dex
  smali a $t.smali -o $t.dex >$t.out 2>&1
  rc=$?
  if [ -f $t.dex ]; then st=DEX_OK; else st=NO_DEX; fi
  echo "== $t rc=$rc $st"
  head -5 $t.out
done

echo "=== pristine trailing-comment count ==="
P="$ROOT/work/dex_surgery/smali_classes2_pristine"
grep -rlE '^\s+\S[^#]*\s+#' "$P" --include='*.smali' 2>/dev/null | head -3
echo "files-with-trailing-comments: $(grep -rlE '^\s+\S[^#]*\s+#' "$P" --include='*.smali' 2>/dev/null | wc -l)"

echo "=== our file: parse method names ==="
F="$ROOT/work/dex_surgery/smali_classes4/com/supercell/titan/LibsSideload.smali"
grep -n 'parse' "$F"

echo "=== our file: label defs vs refs ==="
grep -oE '^\s*:[a-z_0-9]+' "$F" | sed 's/^ *//' | sort -u > defs.txt
grep -oE '(goto|if-[a-z]+)\s+:[a-z_0-9]+' "$F" | awk '{print $2}' | sort -u > refs.txt
echo "-- defined:"; cat defs.txt
echo "-- referenced but NOT defined:"; comm -13 defs.txt refs.txt

echo "=== our file: line 237 context ==="
sed -n '230,245p' "$F" | cat -n
