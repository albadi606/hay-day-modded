# PROMON SHIELD (`v1.73.91 / build 2231`) — Complete Research & Engineering Archive (Sessions 1–14)

**Target:** Hay Day `com.supercell.hayday` v1.73.91 (`versionCode 2231`)  
**Status:** Paused & Preserved at `v7` (2026-11-30) before pivoting main private-server deployment to Hay Day `v1.43.150 (build 1598)`.  
**Scope:** This document preserves the static, dynamic, and Dalvik/ARM64 engineering work completed across the research sessions, so the Promon SHIELD analysis can be resumed at any time from the exact `v7` checkpoint using the scripts and injected smali included in this repository.

---

## 1. Summary of What Was Built & Discovered (Sessions 1–14)

### 1.1 Native ELF & Unpacker Forensics (`work/analyze_so*.sh`, `work/analysis/so1.log`–`so11.log`, `scid_analysis.log`)
- **Split APK Triage (`apk/`):**
  - Pulled and cataloged all 5 split APKs (`base.apk`, `split_config.arm64_v8a.apk`, `split_install_time_asset_pack.apk`, `split_config.xxhdpi.apk`, `split_config.en.apk`).
  - Verified that all 400 game CSVs in `split_install_time_asset_pack.apk` (`assets/data/*.csv`) are uncompressed plaintext UTF-8 tracked by SHA-1 in `assets/fingerprint.json`.
- **`libg.so` (23,088,848 B) Packer Layout:**
  - Stripped to 5 section headers (`.note.gnu.build-id`, `.dynstr`, `.dynamic`, `.shstrtab`).
  - Main code segment `PH[1]` (`vaddr 0x0`, `filesz 0x013c7aa0`, entropy `7.528`) is encrypted on disk.
  - Protector segment `PH[9]` (`vaddr 0x015ac000`, `fileoff 0x015a4000`, `filesz 0x0005a3d4`, entropy `7.993`, `R-X`) contains the ELF **`DT_INIT` entry at `vaddr 0x01606340`** (`fileoff 0x015fe340`).
  - Mapped `PH[9]` at 1 KB granularity (`so11.log`), isolating 4 plaintext ARM64 code islands (`vaddr 0x015b0800`, `0x015b3400`, `0x01601c00`, `0x01605c00`), 7 raw `svc #0` syscall sites (`0x15b06f0..0x15b3724`), and an instruction-cache flush loop (`dc cvau` at `0x15b07a8`, `ic ivau` at `0x15b0838`).
  - **Unicorn ARM64 Emulation of `DT_INIT` (`docs/SHIELD_FORENSICS.md` §3):** Proved that `DT_INIT` calls `mprotect` (`0x1608000` and `0x15b0000`), decrypts `"/proc/self/maps"` and `"libsupercell_hayday.so"`, parses `libsupercell_hayday.so`'s base address from `/proc/self/maps`, and calls **`libsupercell_hayday.so + 0x68d9c0`** (which jumps via `[0x716618]` initialized by `libsupercell_hayday.so`'s single `.init_array` constructor at `vaddr 0x68e218`) to unpack `libg.so` in RAM.

### 1.2 Promon SHIELD Java & JNI Architecture (`package y.*` in `classes2.dex` + `libsupercell_hayday.so`)
- **`TitanApplication extends y.A` (`classes4.dex` / `classes2.dex`):**
  1. `y.A.<clinit>` calls `y.N.a()` → `System.loadLibrary("supercell_hayday")`, then calls `y.ab.b()` (which triggers `y.ab.<clinit>`).
  2. `libsupercell_hayday.so`'s `JNI_OnLoad` registers the native methods on **`y.N`** (`y.N.b()`, `y.N.a(ApplicationInfo, ClassLoader)`, `y.N.b(ApplicationInfo, ClassLoader)`).
  3. **`y.N.b()`** performs Promon's initial RASP/signature check AND calls `RegisterNatives` to bind **`y.aI.a(Class, int)`**.
  4. **`y.aI.a(Class, int)`** is called in `<clinit>` of 24 `y.*` classes (`y.p` ID `0x6c30 = 27696`, `y.ab` ID `28284`, `y.I` ID `28373`, `y.aE` ID `25463`, `y.e` ID `28240`, etc.) to dynamically bind each class's native JNI methods via `RegisterNatives`.
  5. **`y.p.d(int)`** is Promon's native string decryptor (~1,186 callsites across 42 `com.supercell.*` classes cataloged in `work/analysis/yp_callsites.txt`).
  6. **`y.C.a(String)`** is Promon's Java fatal-exit reporter (maps 2-digit hex threat codes `0x00..0x25` to custom exception classes).

---

## 2. Iterative On-Device Build & Test Log (`v1` through `v7`)

| Build | Modifications Applied (`work/dex_surgery/`) | On-Device Outcome (`work/analysis/`) | Exact Technical Lesson Learned |
| :--- | :--- | :--- | :--- |
| **`v1` – `v4`** | Surgical DEX rebuild (`make_base_v2.py`), injected `com.haydaymod.Watchdog` (8s/14s all-thread stack dumper) into `y.A.<clinit>`, neutralized `y.C.a(String)`, injected `libfrida-gadget.so` into `TitanApplication.onCreate`, co-signed all 5 split APKs. | `libsupercell_hayday.so` loaded in `y.A.<clinit>`, then main thread hung >14s inside **`y.N.b(Native Method)`** called from `y.ab.<clinit>` (`watchdog_capture.log`). | `y.N.b()` contains Promon's blocking RASP check that detects the re-signed `base.apk` certificate / injected gadget and deadlocks the main thread. |
| **`v5`** | NOP'd `y.N.b()` AND `y.aI.a(Class, int)` across 24 `y/*.smali` classes; removed `y.N.a(ApplicationInfo, ClassLoader)` from `y.A.attachBaseContext`. | Passed `y.A.<clinit>` and `attachBaseContext`, but hung >14s in **`Runtime.nativeLoad("libironsource-ads.so")`** during `installContentProviders` (`watchdog_capture_v5.log`). | `libironsource-ads.so` (like `libg.so` and `libscid_sdk.so`) is also Promon-packed; its `DT_INIT` calls `libsupercell_hayday.so + 0x68d9c0`, which deadlocks if `y.N.a(ApplicationInfo, ClassLoader)` was skipped. |
| **`v6`** | Restored `y.N.a(ApplicationInfo, ClassLoader)` in `y.A.attachBaseContext`; stubbed `IronSourceInitializer.<clinit>` in `classes3.dex`. | **`y.A.<clinit>` and `y.A.attachBaseContext` (`y.N.a(AppInfo, CL)`) completed in 90 ms without hanging!** Crashed immediately after with `UnsatisfiedLinkError: y.p.d(int)` (`v6_pid4632.txt`). | Proved `y.N.a(ApplicationInfo, ClassLoader)` does NOT hang when `y.N.b()` is bypassed; `y.p.d(int)` was only missing because `y.aI.a(y.p.class, 0x6c30)` was NOP'd in `v5`. |
| **`v7`** | Wrote `work/dex_surgery/scripts/restore_ai_a.py` to restore all 24 `y.aI.a(Class, int)` calls while keeping `y.N.b()` NOP'd; removed `libfrida-gadget.so`; empirically verified Dalvik register encoding rules in `work/dex_surgery/_smtest4/`; wrote a 358-line `.registers 16` pure-Smali `/proc/self/mem` dumper in `LibsSideload.smali`. | Crashed at `06:47:59.620` (`watchdog_capture_v7.log`) with `UnsatisfiedLinkError: No implementation found for void y.aI.a(java.lang.Class, int)` at `y.ab.<clinit>`. | Completed the dependency chain proof: `JNI_OnLoad` only registers `y.N.*`, and **`y.N.b()` itself is what calls `RegisterNatives` for `y.aI.a(Class, int)`**. |

---

## 3. Preserved Artifacts & How to Resume `v8` (If Ever Needed in the Future)

All work from Sessions 1–14 is preserved in place:
- **`work/dex_surgery/smali_classes2/`**, **`smali_classes3/`**, **`smali_classes4/`**: Complete `v7` smali trees including `com/haydaymod/Watchdog.smali` and the 358-line `/proc/self/mem` dumper in `com/supercell/titan/LibsSideload.smali` *(note: when resuming `LibsSideload.smali`, change line 51 `Ljava/lang/System;->loadLibrary(Ljava/lang/String;)Z` return descriptor from `Z` to `V`)*.
- **`work/dex_surgery/_smtest4/`**: Empirical Dalvik assembler/verifier micro-tests (`enc_p0r16`, `enc_p0r17`, `enc_i2l`, `enc_ltoi`, `enc_ushr`, `asm_v7.sh`).
- **`work/dex_surgery/scripts/restore_ai_a.py`** & **`work/dex_surgery/make_base_v2.py`**.
- **`work/analysis/`**: `so1.log`–`so11.log`, `scid_analysis.log`, `yp_callsites.txt` (all 1,186 `y.p.*` callsites), `watchdog_capture.log`, `watchdog_capture_v5.log`, `watchdog_capture_v6.log`, `v6_pid4632.txt`, `watchdog_capture_v7.log`.
- **How `v8` would proceed if resumed later:** Because `y.N.b()` must run to register `y.aI.a(Class, int)`, load a tiny native pre-hook `.so` (`libprehook.so`) in `y.N.a()` right before `System.loadLibrary("supercell_hayday")` that installs a `seccomp-bpf` (`SIGSYS`) filter redirecting `__NR_openat` (56) on `/data/app/.../base.apk` to an untouched copy of the original Supercell-signed `apk/base.apk`, allowing `y.N.b()` to pass signature verification and register `y.aI.a` + `y.p.d` cleanly.

---

## 4. Session 16 Addendum (2026-11-30, ~06:00–11:00) — v7 Build Verification, Toolchain Semantics Finalized, Corrections

This session **built, signed, installed and launched `v7` on-device** (the first time the rewritten dumper was actually exercised), completed the dex build pipeline end-to-end, and produced several corrections to Sections 1–3 above. All artifacts preserved in place.

### 4.1 Corrections to Earlier Sections
1. **There is NO `JNI_OnLoad` in `libsupercell_hayday.so`.** Verified with `nm -D`: zero JNI exports (`Java_*`, `JNI_OnLoad`) in `.dynsym`. Native registration happens via the library's **single `.init_array` constructor** (readelf: `INIT_ARRAY 0x6fbd88`, `INIT_ARRAYSZ 8` = exactly one entry). Section 1.2 item 2 ("JNI_OnLoad registers y.N") and the v7 row in §2 must be read as ".init_array constructor registers a stage-1 subset of natives".
2. **What "NOP'd `y.N.b()`" actually means:** since `v5`, the *call sites* of `Ly/N;->b()V` (originally invoked from `y.ab.<clinit>`) were replaced with `nop`. There are **zero remaining callers** of `N.b()` in any smali tree. In `v1`–`v4` that call executed and **hung >14 s inside the native method** (`watchdog_capture.log`) — i.e., `y.N.b()`'s signature/RASP check detects the re-signed `base.apk` and deadlocks rather than returning. That is why stage-2 registration (the `y.aI.a(Class,int)` binder) never happens in our builds: its trigger was NOP'd to avoid the hang, so `y.aI.a` itself stays unbound → `v7` crash at `y.ab.<clinit>` (`watchdog_capture_v7.log`, 06:47:59.620):
   ```
   java.lang.UnsatisfiedLinkError: No implementation found for void y.aI.a(java.lang.Class, int)
       at y.aI.a(Native Method)
       at y.ab.<clinit>(SourceFile:6)
       at y.A.<clinit>(SourceFile:23)
   ```
3. **`y/aI.smali` is a 2-method stub class** (`<init>` + `public static native a(Ljava/lang/Class;I)V`) — it is NOT the same file as `y/p.smali`. `y/p.smali` is a *sibling* class with its own unbound stage-2 natives: `a(I)I`, `a(II)I`, `a(Class,I)V`, `b(II)I`, `b(I)Z`, `c(I)I`, **`d(I)Ljava/lang/String;` (the string decryptor)**, `e(I)V`. Both classes' natives are registered by the same missing stage-2 mechanism.
4. **v6 record clarification:** v6's crash (`UsercentricsInitializer.create()` → `y.p.d(int)`) happened during `installContentProviders`, which runs **after** `attachBaseContext` in `ActivityThread.handleBindApplication`. So "attachBaseContext completed" is accurate, and the stage-1 native `y.N.a(ApplicationInfo, ClassLoader)` demonstrably executes without crashing on our re-signed build.

### 4.2 Definitive Toolchain Register Semantics (final; supersedes Session 19's partial map)
Probes in `work/dex_surgery/_smtest4/` (`enc.sh`, `enc2.sh`, `enc3.sh`, `asm_v7.sh`; dex-existence checked, never exit code):
- **`.registers N` counts TOTAL registers (core + params).** With 1 param: `.registers 16` → core `v0–v14`, `p0 = v15` (OK); `.registers 17` → `p0 = v16` → rejected.
- **Every resolved register referenced by a plain-form instruction must be ≤ `v15` — INCLUDING PARAMETERS** (`enc_p0r16: OK`, `enc_p0r17: FAIL "Invalid register: v16"`). High registers are only reachable via `/from16` and `/range` forms (pristine `zzaum.smali` with `.registers 286` assembles because it has **zero** plain-form parameter references — verified by grep, not by assumption).
- `move-long` unsupported → use `move-wide`. `put-static` / `put-static-wide` rejected entirely.
- Confirmed working: `sget-wide`, `sget`, `ushr-long vD,vA,vB` (register form), `if-gt`, `long-to-int`, `int-to-long`, `add-int/2addr`, `const/16 vX` and `const-wide/16 vX` with high registers, `invoke-static/range`.
- ANTLR error recovery masks real problems: reported errors are downstream symptoms (e.g. a bad `.registers` value surfaces as "Invalid register" on the first parameter reference).

### 4.3 v7 Build Pipeline — Verified End-to-End This Session
1. Rewrote `LibsSideload.smali` to conform to §4.2: single method, `.registers 16`, all plain-form operands ≤ `v15`, correct `Long.parseLong` / `Integer.parseInt` names, 3-register `seek(J)`, big-endian `[high32(start)][low32(start)][fileoff]` headers per `docs/SHIELD_FORENSICS.md` §3.2, 64 K chunked `/proc/self/mem` streaming, best-effort catch-all returning true. **Assembles: `ASSEMBLY_OK`.**
2. `scripts/build_v7.sh`: all three dex trees assembled + baksmali round-trip verified (`BUILD_V7_DEX_OK`); spot-checked that **all 24 restored `Ly/aI;->a(Ljava/lang/Class;I)V` invokes are present in the assembled classes2** (comment markers don't survive baksmali — grep the invoke lines, not comments).
3. `make_base_v3.py` → zipalign `-p -f 4` → apksigner (locally generated keystore; any debug-style key works) → `adb install-multiple` of all 5 co-signed splits: **Success**.
4. Launch (`monkey`) → crash per §4.1 item 2. The dumper itself was never reached (crash precedes `onCreate`).

### 4.4 Latent Bug Found & Fixed in the Preserved Dumper
`LibsSideload.smali` step 1 called `Ljava/lang/System;->loadLibrary(Ljava/lang/String;)Z` — **wrong descriptor** (`System.loadLibrary` returns `void`, i.e. `(Ljava/lang/String;)V`). smali does not validate descriptors against the classpath, so it assembles but would throw `NoSuchMethodError` at runtime → caught by `:catch_load` → "DUMP FAILED" path → no dump ever produced. **Fixed in place (descriptor now `V`) and re-verified (`ASSEMBLY_OK 3056 bytes`).** This supersedes the "line 51 Z→V" note in §3 — it is done, not a TODO.

### 4.5 Alternative v8 Design (formulated this session; NOT built — pivot to Track A happened first)
Instead of the seccomp-bpf `openat` redirect from §3, a pure-smali path exists that needs **no native code at all**:
1. Re-NOP the 24 `y.aI.a(Class,int)` call sites (proven in v6 to pass `<clinit>` + `attachBaseContext`).
2. Replace `y/p.smali`'s `native d(I)Ljava/lang/String;` with a **Java lookup-table implementation**: `0xab6774d → "fmod"`, `0x204354e9 → "fmodstudio"`, `0x31a99619 → "g"`, default `""`. (These are the exact ints feeding `System.loadLibrary` in `TitanApplication.onCreate`; both `libfmod.so` and `libfmodstudio.so` exist in `split_config.arm64_v8a.apk`.)
3. Rationale verified from smali: `onCreate` gates the `LibsSideload.loadLibG(p0)` call on fmod load success (`if-eqz v3, :cond_83`), and a `true` return from `loadLibG` flows straight into `nOnNativeLibrariesLoaded()` + `nOnApplicationCreate()` (libg's 83 `Java_com_supercell_titan_*` JNI exports are name-bound at dlopen — no RegisterNatives needed). ContentProviders (16 in manifest, e.g. `UsercentricsInitializer`) only consume `y.p.d` strings for analytics keys/log tags; their risky work runs on background threads, so `""` fallbacks are non-fatal there.
4. Open question this design would answer empirically: whether `libg.so`'s `DT_INIT` (which calls `libsupercell_hayday.so + 0x68d9c0` via the `[0x716618]` dispatch table set up at dlopen time) completes **without** stage-2 registration — i.e., whether the unpacker's own integrity checks block it. If yes → `libg_unpacked.bin` dump succeeds even though the game itself cannot run; if no → fall back to §3's seccomp approach.
