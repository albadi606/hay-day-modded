#!/usr/bin/env python3
"""v7: Restore y.aI.a(Class,int) RegisterNatives binder calls in smali_classes2/y/*.smali.

In v5 these were NOP'd together with y.N.b() (the RASP barrier). Session-13/v6 evidence
proved the NOP of aI.a is what caused `UnsatisfiedLinkError: y.p.d(int)` — libsupercell_hayday.so
registers all y.* native methods via RegisterNatives when y.aI.a(Class,int) runs.

Per the v7 post-mortem (docs/SHIELD_FORENSICS.md section 4): restore ONLY the aI.a invokes; keep y.N.b() NOP'd (it is the
blocking RASP barrier that caused the v1-v4 hangs).
"""
import re
import pathlib

BASE = pathlib.Path(__file__).resolve().parents[1]
MOD_DIR = BASE / "smali_classes2" / "y"
PRI_DIR = BASE / "smali_classes2_pristine" / "y"

NOP_RE = re.compile(
    r"^(\s*)nop  # \[haydaymod\] Promon aI\.a\(Class,I\) neutralized \(ANR fix v5\)\s*$",
    re.M,
)
INVOKE_RE = re.compile(
    r"^\s*invoke-static \{[^}]*\}, Ly/aI;->a\(Ljava/lang/Class;I\)V\s*$",
    re.M,
)

restored, skipped, failed = [], [], []
for mf in sorted(MOD_DIR.glob("*.smali")):
    text = mf.read_text(encoding="utf-8")
    if "Promon aI.a(Class,I) neutralized" not in text:
        continue
    pf = PRI_DIR / mf.name
    if not pf.exists():
        failed.append((mf.name, "no pristine counterpart"))
        continue
    ptext = pf.read_text(encoding="utf-8")
    m = INVOKE_RE.search(ptext)
    if not m:
        failed.append((mf.name, "no aI.a invoke found in pristine"))
        continue
    invoke = m.group(0).strip()
    new_text, n = NOP_RE.subn(lambda mm: f"{mm.group(1)}{invoke}\n{mm.group(1)}# [haydaymod v7] RESTORED aI.a RegisterNatives binder (was NOP'd in v5)", text)
    if n != 1:
        failed.append((mf.name, f"expected 1 nop match, got {n}"))
        continue
    mf.write_text(new_text, encoding="utf-8")
    restored.append(mf.name)

print(f"restored ({len(restored)}):")
for r in restored:
    print("  ", r)
if skipped:
    print("skipped:", skipped)
if failed:
    print("FAILED:")
    for name, why in failed:
        print("  ", name, "->", why)
