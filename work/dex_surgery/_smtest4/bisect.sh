#!/bin/bash
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
D="$ROOT/work/dex_surgery/_smtest4"
F="$ROOT/work/dex_surgery/smali_classes4/com/supercell/titan/LibsSideload.smali"
cd "$D" || exit 1

# --- Part 1: individual instruction tests (isolated methods) ---
mk() { # $1=name $2=body-instructions
cat > iso_$1.smali <<EOF
.class public Liso$1;
.super Ljava/lang/Object;

.method public static f(JJ)V
    .registers 6

$2
    return-void
.end method
EOF
}
mk ml "    move-long v0, p0"
mk mww "    move-wide v0, p0"
mk cwl "    const-wide/16 v0, 0x1"
mk nal "    new-array v0, p2, [B"
mk cpl "    cmp-long v0, p0, p1"
mk sl  "    sub-long v0, p0, p1"
mk al  "    add-long v0, p0, p1"
mk itl "    int-to-long v0, p2"
mk lti "    long-to-int v0, p0"
for t in ml mww cwl nal cpl sl al itl lti; do
  rm -f iso_$t.dex
  smali a iso_$t.smali -o iso_$t.dex >iso_$t.out 2>&1
  if [ -f iso_$t.dex ]; then st=OK; else st=FAIL; fi
  echo "iso $t: $st $(head -1 iso_$t.out)"
done

# --- Part 2: bisect the real file by truncation + .end method ---
for N in 60 83 100 120 140 150 160 170 180 190 200 210 220 230 236; do
  head -n $N "$F" > trunc_$N.smali
  echo "" >> trunc_$N.smali
  echo ".end method" >> trunc_$N.smali
  rm -f trunc_$N.dex
  smali a trunc_$N.smali -o trunc_$N.dex >trunc_$N.out 2>&1
  if [ -f trunc_$N.dex ]; then st=PARSE_OK; else st="FAIL: $(head -1 trunc_$N.out)"; fi
  echo "N=$N $st"
done
