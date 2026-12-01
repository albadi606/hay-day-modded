#!/bin/bash
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
D="$ROOT/work/dex_surgery/_smtest4"
cd "$D" || exit 1

t() { # $1=name $2=body
cat > enc_$1.smali <<EOF
.class public Lenc$1;
.super Ljava/lang/Object;

.field private static fL:J
.field private static fI:I

.method public static m(II)Z
    .registers 8

$2
    const/4 v0, 0x1
    return v0
.end method
EOF
rm -f enc_$1.dex
smali a enc_$1.smali -o enc_$1.dex >enc_$1.out 2>&1
if [ -f enc_$1.dex ]; then echo "$1: OK"; else echo "$1: FAIL $(head -1 enc_$1.out)"; fi
}

t sgetw "    sget-wide v0, Lencsgetw;->fL:J"
t sgeti "    sget v0, Lencsgeti;->fI:I"
t putw  "    const-wide/16 v2, 0x5
    put-static-wide {v2}, Lencputw;->fL:J"
t puti  "    const/4 v2, 0x5
    put-static {v2}, Lencputi;->fI:I"
t invrng "    invoke-static/range {p0 .. p1}, Ljava/lang/Math;->max(II)I"
t movof16 "    move-object/from16 v16, p0"
t const16hi "    const/16 v20, 0x5"
t constwide16hi "    const-wide/16 v20, 0x5"
