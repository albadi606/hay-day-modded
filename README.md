# Hay Day Moded
## Results at a glance

| Track | Target | Outcome |
| :--- | :--- | :--- |
| **A — Private server** | Hay Day **v1.43.150 (build 1598)** + `hd-server` / `hd-dumper` / `hd-patcher` | ✅ **Complete.** Full handshake, farm load, and gameplay turns verified end-to-end in **two hosting modes**: remote server (SSH tunnel + `adb reverse`) and **local-only** (server runs on the phone itself, zero external infrastructure). |
| **B — Promon SHIELD bypass** | Hay Day **v1.73.91** (SHIELD-protected) | 📦 **Archived, not bypassed.** ~95% architectural understanding achieved; **0% functional bypass**. Seven on-device builds (`v1`–`v7`), every failure root-caused. Two complete `v8` designs documented but unbuilt. |

The honest summary of Track B: the protection was fully *mapped* — packing layout, unpacker
call chain, native-registration chain, and the exact signature-check barrier — but a working
bypass was never achieved, and the effort was deliberately archived in favor of Track A,
which targets an older, unprotected client version.

## Key technical findings

Details and evidence references: [`PROMON_SHIELD_RESEARCH.md`](PROMON_SHIELD_RESEARCH.md)
and [`docs/SHIELD_FORENSICS.md`](docs/SHIELD_FORENSICS.md).

- **`libg.so` is packed on disk.** Only 5 ELF sections remain; the main code segment
  (`PH[1]`, ~22.8 MB) is encrypted (entropy 7.53–7.99). A dedicated protector segment
  `PH[9]` (R-X, entropy 7.993) holds the unpacker; the `DT_INIT` stub sits at
  vaddr `0x01606340` (fileoff `0x15fe340`).
- **The unpacker is a two-library chain.** Proven by Unicorn ARM64 emulation of `DT_INIT`:
  it calls `mprotect`, decrypts the strings `"/proc/self/maps"` and
  `"libsupercell_hayday.so"`, parses the SHIELD runtime's load base from
  `/proc/self/maps`, then calls **`libsupercell_hayday.so + 0x68d9c0`** (via the pointer at
  `[0x716618]`, initialized by the runtime's single `.init_array` constructor at
  `0x68e218`) to unpack `libg.so` **in RAM only**. The on-disk file never becomes a clean
  ELF — runtime dumping is mandatory.
- **Promon SHIELD lives in the obfuscated `y.*` package** (~104 classes) plus
  `libsupercell_hayday.so` (~7.4 MB). A full census found **1,186 `y.aI.a(Class, int)`
  call sites across 423 smali files** — each triggers `RegisterNatives` for that class's
  native methods (e.g. `y.p`, ID `0x6c30 = 27696`, binds the native string decryptor
  `y.p.d(int)`).
- **`y.N.b()` is the hard barrier.** It is the native function that registers
  `y.aI.a(Class, int)` itself, and it verifies the APK signature using **raw `svc #0`
  syscalls** (no libc hooks to intercept). NOP-ing its call sites avoids a >14 s
  signature-check hang (ANR), but then stage-2 natives are never registered →
  `UnsatisfiedLinkError`. Smali-only edits cannot satisfy both constraints at once.
- **The ad SDK is packed too.** `libironsource-ads.so` uses the same Promon packing and
  its `DT_INIT` hangs unless the full SHIELD worker init
  (`y.N.a(ApplicationInfo, ClassLoader)`) has run — neutralizing ads requires keeping
  SHIELD's worker initialization intact.
- **Smali assembler semantics were pinned down empirically** (micro-tests included in
  `work/dex_surgery/_smtest1..4/`): `.registers N` counts *total* registers including
  parameters; every plain-form operand — *including `pN`* — must resolve to ≤ `v15`;
  high registers require `/from16` or `/range` forms; some invalid instructions are
  *silently skipped* rather than rejected. These constraints explain several "mystery"
  assembly failures during the project.
- **`eliaswen` toolchain mechanics were documented** from source: 16-limb `MOVZ` X25519
  key patching in `libg.so`, a 128-byte XOR-encoded `/env_settings` bootstrap URL, the
  private-IPv4 connect-filter bypass, a 73,829-record delta-encoded integrity VM, and a
  build-independent ARM64 data-type registry scanner (`hd-dumper`).

## The bypass attempt story (v1–v7)

All builds targeted v1.73.91, re-signed splits + injected Frida gadget + a custom
thread-dump watchdog (`com.haydaymod.Watchdog`, included here) that captured every
thread's Java stack at T+8 s / T+14 s — before the system killed the ANR-ing process.

| Build | Change | Result | Root cause |
| :--- | :--- | :--- | :--- |
| v1–v4 | Gadget + watchdog injection only | Main thread hung >14 s in `y.N.b()` | SHIELD signature check via raw syscalls blocks on modified APK |
| v5 | NOP'd `y.N.b()` + `y.aI.a` call sites; skipped `y.N.a(AppInfo, CL)` | Hung in `System.loadLibrary("ironsource-ads")` | Packed ad lib's `DT_INIT` needs full SHIELD worker init |
| v6 | Restored `y.N.a(AppInfo, CL)`; NOP'd IronSource initializer | SHIELD init completed cleanly in **90 ms** — then `UnsatisfiedLinkError: y.p.d(int)` | `y.aI.a` still NOP'd → string-decryptor native never registered |
| v7 | Restored all 24 `y.aI.a` invokes in `y/*.smali`; kept `y.N.b()` NOP'd; pure-Java `/proc/self/mem` dumper in `LibsSideload.loadLibG` | `UnsatisfiedLinkError: y.aI.a(Class, int)` | `y.N.b()` is exactly what registers `y.aI.a` — restoring the calls without the barrier is impossible |

**Conclusion:** a smali-only bypass is a dead end. Two `v8` designs were specified but
never built (a Java lookup-table replacement for `y.p.d(int)` with `y.aI.a` re-NOP'd, and
a native-patch route); both are described in `PROMON_SHIELD_RESEARCH.md` §4. The project
then pivoted to Track A.

## Repository layout

```
├── README.md                      ← this file
├── PROMON_SHIELD_RESEARCH.md      ← full SHIELD research archive (findings + v1–v7 post-mortem)
├── docs/
│   ├── SHIELD_FORENSICS.md        ← startup chain, y.* map, DT_INIT emulation, toolchain mechanics
│   ├── PRIVATE_SERVER_GUIDE.md    ← Track A: 4-step deployment guide (generic infrastructure)
│   └── LOCAL_ONLY_MODE.md         ← running the server on the phone itself (Termux / adb shell)
├── local-server/
│   ├── start.sh / stop.sh         ← on-phone server lifecycle scripts (generic)
└── work/
    ├── analyze_so.sh … analyze_so11.sh   ← static ELF forensics scripts (headers, entropy,
    │                                       symtab/dynamic parsing, capstone disasm)
    ├── analysis/check_scid*.sh           ← SHIELD runtime library triage
    ├── frida/dump_libg.{js,py}           ← Frida-gadget runtime dumper for unpacked libg.so
    └── dex_surgery/
        ├── make_base*.py                 ← surgical APK rebuild (dex swap + gadget, zip-preserving)
        ├── scripts/restore_ai_a.py       ← v7 RegisterNatives-binder restoration
        ├── scripts/build_v7.sh           ← smali assemble + baksmali round-trip verification
        ├── smali_classes2/com/haydaymod/Watchdog.smali        ← injected ANR thread-dump watchdog
        ├── smali_classes4/com/supercell/titan/LibsSideload.smali ← injected pure-Java runtime dumper
        └── _smtest1..4/                  ← smali assembler micro-tests + output evidence
```

## Reproducing the analysis

Requirements: Linux or WSL, `binutils` (`readelf`/`objdump`) or `llvm-objdump`,
Python 3 with `capstone`, `jadx`, `apktool` + `smali`/`baksmali`, Android build-tools
(`zipalign`, `apksigner`), `adb`, and optionally `frida-tools` + a Frida gadget binary.

1. Obtain the original APKs yourself (see legal note below). For the SHIELD research the
   target is v1.73.91 (split APKs); for Track A it is the monolithic v1.43.150 build 1598
   (`lib/arm64-v8a/libg.so` SHA-256
   `cf8d193c080fc21bb1dbfc97d7bbef8f161a1ce6608c06e4ef616d4e00c6175b`).
2. Recreate the working layout the scripts expect: `apk/` (original APKs),
   `work/so_extracted/` (extracted `libg.so`, `libsupercell_hayday.so`),
   `work/jadx_out/` (jadx decompile), `work/apktool_base/` (apktool decode),
   `work/dex_surgery/smali_classes*/` (baksmali of each dex) and a pristine copy
   `smali_classes2_pristine/` for diffing.
3. Run the scripts from the project root (or set `HAYDAY_ROOT`):
   `work/analyze_so*.sh` regenerate the static forensics; `work/frida/dump_libg.py`
   dumps the unpacked `libg.so` from a running process via gadget;
   `work/dex_surgery/scripts/build_v7.sh` shows the assemble/verify pipeline.

All scripts are path-independent (relative to the project root); nothing phones home.

## Private-server deployment

See **[`docs/PRIVATE_SERVER_GUIDE.md`](docs/PRIVATE_SERVER_GUIDE.md)** for the full
4-step pipeline (dump resources → run `hd-server` → patch APK → install + port-forward),
and **[`docs/LOCAL_ONLY_MODE.md`](docs/LOCAL_ONLY_MODE.md)** for the fully on-phone mode.
Both were verified end-to-end: `ClientHello(10100)` → `ServerHello(20100)` → encrypted
`Login/LoginOk` → `PostLoginReady(10366)` → `OwnHomeDataMessage(26017)` → gameplay turns.

## What is not included (and why)

- **No APKs, game code, or assets.** The original and patched APKs, decompiled sources,
  full smali trees, extracted `.so` files, and dumped resource tables are Supercell
  copyrighted material and are **not redistributed**. The two injected smali files
  included here are original research code (a watchdog thread and a runtime dumper).
- **No personal data of any kind.** Device identifiers, PC/phone logs, thread-dump
  captures, screenshots, account data, cryptographic keys, and private infrastructure
  details were stripped. Analysis scripts were rewritten to be path-independent.
- **No third-party tools or prebuilt binaries.** Everything used is linked below;
  download it from upstream.
- **Raw analysis logs are not bundled** — they are regenerable with the included scripts,
  and the load-bearing results are written up in the two research documents.

## Tools used (not bundled)

| Tool | Role in this project | Upstream |
| :--- | :--- | :--- |
| `hd-server` | Rust Hay Day private server (wire protocol, admin, dev cheats) | [eliaswen/hd-server](https://github.com/eliaswen/hd-server) |
| `hd-patcher` | Pure-Rust APK patcher (key/bootstrap/host patching, integrity VM) | [eliaswen/hd-patcher](https://github.com/eliaswen/hd-patcher) |
| `hd-dumper` | Resource-table extractor + build-independent ARM64 scanner | [eliaswen/hd-dumper](https://github.com/eliaswen/hd-dumper) |
| `hd-mobile` | On-device Tauri/Rust/Kotlin server+patcher app (reference) | [eliaswen/hd-mobile](https://github.com/eliaswen/hd-mobile) |
| jadx | Java decompilation of the client | [skylot/jadx](https://github.com/skylot/jadx) |
| apktool + smali/baksmali | Decode/assemble dex, surgical dex swaps | [iBotPeaches/Apktool](https://github.com/iBotPeaches/Apktool) |
| Android build-tools | `zipalign`, `apksigner`, `adb` | Android SDK |
| Frida + frida-gadget | Runtime instrumentation / memory dumping | [frida/frida](https://github.com/frida/frida) |
| Unicorn Engine | ARM64 emulation of the `DT_INIT` unpacker | [unicorn-engine/unicorn](https://github.com/unicorn-engine/unicorn) |
| capstone | ARM64 disassembly in analysis scripts | [capstone-engine/capstone](https://github.com/capstone-engine/capstone) |
| SoFixer | Packed-ELF repair reference | [F8LEFT/SoFixer](https://github.com/F8LEFT/SoFixer) |
| REA / universal-modder / android-modding | Reverse-engineering & modding skill/reference collections | (skill collections, used as methodology references) |

## Timeline (milestones)

1. **Triage** — split APKs pulled; `libg.so` packing and SHIELD runtime confirmed statically.
2. **Forensics** — startup chain mapped; `y.*` census (1,186 call sites); Unicorn emulation
   proved the two-library unpacker chain.
3. **v1–v6** — iterative on-device builds; watchdog thread dumps root-caused each hang;
   SHIELD worker init eventually completed cleanly (90 ms).
4. **v7** — final smali-only attempt; definitive root cause (`y.N.b()` registers
   `y.aI.a`); Track B archived with two unbuilt v8 designs documented.
5. **Track A** — 4-step pipeline on v1.43.150: resources dumped, server running, APK
   patched/signed/installed, handshake + farm load verified; a 5-second proxy timeout bug
   (vs the server's 7-second deferred `OwnHomeData`) found and fixed along the way.
6. **Local-only mode** — Android `hd-server` binary proven on-device; full game session
   verified with the server running on the phone itself, no PC or external server.

## Legal notice

This repository is published for **security research and educational purposes only**.
It contains no Supercell copyrighted assets, binaries, or game data. *Hay Day* is a
trademark of Supercell Oy; this project is not affiliated with or endorsed by Supercell.
The private-server toolchain referenced here is third-party open-source software
(eliaswen) — consult its license and your local laws, and the game's Terms of Service,
before using it. Use any of this material only on devices and accounts you own, and at
your own risk.
