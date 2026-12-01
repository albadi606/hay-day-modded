# SHIELD Forensics — Hay Day v1.73.91 (Promon SHIELD)

Static and emulation forensics of the protected client, distilled from the research
sessions. Companion document to [`../PROMON_SHIELD_RESEARCH.md`](../PROMON_SHIELD_RESEARCH.md);
all offsets below are for the v1.73.91 arm64-v8a libraries.

## 1. Architectural startup sequence

The application class is `com.supercell.titan.TitanApplication`, which **extends `y.A`**
(the SHIELD application base). The boot chain:

1. `y.A.<clinit>` runs first:
   - `y.N.a()` → `System.loadLibrary("supercell_hayday")` — loads the SHIELD runtime.
   - `y.ab.b()` — triggers the obfuscated worker bootstrap.
2. `y.A.attachBaseContext(Context)`:
   - `y.N.a(ApplicationInfo, ClassLoader)` — **full SHIELD worker initialization**
     (required later by every packed library's unpacker, including the ad SDK).
3. `TitanApplication.onCreate()` continues with the normal game init
   (Usercentrics CMP, IronSource ads, `LibsSideload.loadLibG(context)` →
   `System.loadLibrary("g")`, then the native callbacks
   `nOnNativeLibrariesLoaded()` / `nOnApplicationCreate()`).

**Native unpacking flow (the key insight):** `libg.so`'s `DT_INIT` does not unpack itself
directly. It delegates to the SHIELD runtime:

```
libg.so DT_INIT (vaddr 0x01606340)
  → mprotect(0x1608000), mprotect(0x15b0000)
  → decrypt strings "/proc/self/maps", "libsupercell_hayday.so"
  → parse libsupercell_hayday.so load base from /proc/self/maps
  → call libsupercell_hayday.so + 0x68d9c0
        (target pointer at [0x716618], written by the runtime's single
         .init_array constructor at vaddr 0x68e218)
  → SHIELD unpacker decrypts libg.so PH[1]/PH[2]/PH[3] in RAM
```

Consequence: **the on-disk `libg.so` is never a clean ELF.** Any static analysis must
either emulate this chain or dump the library from a live process after `DT_INIT` ran.

## 2. The obfuscated `y.*` class map

~104 classes in package `y.*` form the SHIELD Java layer. Every `y.*` class calls
`y.aI.a(Class, <id>)` in its `<clinit>`; that call triggers `RegisterNatives` inside
`libsupercell_hayday.so` for the class's native methods.

| Class | Role |
| :--- | :--- |
| `y.A` | Application base (SHIELD init in `<clinit>` + `attachBaseContext`) |
| `y.N` | Native bridge: `a()` loads the runtime; `a(ApplicationInfo, ClassLoader)` worker init; **`b()` = signature-checking RASP barrier that registers `y.aI.a`** |
| `y.ab` | Worker bootstrap (`b()` called from `y.A.<clinit>`; calls `y.N.b()`) |
| `y.aI` | `a(Class, int)` — per-class `RegisterNatives` trigger |
| `y.p` | Native string decryptor `d(int)`; binder ID `0x6c30 = 27696` |

**Census:** 1,186 `y.aI.a(Class, int)` call sites across 423 smali files.
*Census correction:* an earlier count of "24 call sites" was wrong — 24 was the number of
`y/*.smali` files containing the specific NOP marker used in v5; the full census is 1,186.

**Registration chain (proven by v7):**

```
JNI_OnLoad (libsupercell_hayday.so)  → registers only y.N.*
y.N.b()                              → registers y.aI.a(Class, int)   [signature-gated]
y.aI.a(Class, id)                    → registers that class's natives (e.g. y.p.d(int))
```

`y.N.b()` performs its APK-signature verification with **raw `svc #0` syscalls**, so
libc-level hooking does not see it, and on a re-signed APK it blocks (>14 s → ANR).

## 3. `DT_INIT` emulation & unpacked dump format

### 3.1 Emulation findings (Unicorn ARM64)

Emulating `libg.so`'s `DT_INIT` stub (fileoff `0x15fe340`, vaddr `0x1606340`) with a
minimal Android-like environment (hooked `mprotect`, a synthetic `/proc/self/maps`,
and the SHIELD runtime mapped at a chosen base) proved the chain in §1: the stub
decrypts its target strings, locates `libsupercell_hayday.so` via the maps file, and
calls `+0x68d9c0` through the pointer at `[0x716618]`. The unpacker code itself lives
in the SHIELD runtime — `libg.so`'s protector segment `PH[9]` (R-X, entropy 7.993)
contains the stub and thunks, not the full decryptor.

Packing layout of `libg.so` (v1.73.91):

- 5 section headers only (stripped).
- `PH[1]` main code: ~22.8 MB, encrypted (per-4 KB entropy 7.53–7.99).
- `PH[9]` protector segment: R-X, entropy 7.993, holds `DT_INIT` + thunks.
- `PH[10]` data: plaintext strings/symtab remnants (`.dynstr` at fileoff `0x1600218`,
  size 18511; `.dynsym` at fileoff `0x2f8`).
- `DT_INIT` = vaddr `0x1606340`; vaddr→fileoff delta for `PH[9]` is `0x8000`.

### 3.2 Unpacked dump format

The runtime dumpers (Frida gadget script and the pure-Java smali dumper) emit a simple
stream of regions, each:

```
[high32(start) : 4 bytes big-endian]
[low32(start)  : 4 bytes big-endian]
[maps file-offset : 4 bytes big-endian]
[range bytes …]
```

`start` is the VMA start from `/proc/self/maps`; the file-offset is the maps offset
field. Regions are streamed in ≤64 KB chunks via `/proc/self/mem`. A splicer can
rebuild a clean ELF by placing each range at its virtual address (load base = the
region whose maps file-offset is 0). The Java dumper matches VMAs whose path contains
`libg.so` **or** `arm64_v8a.apk` (with `extractNativeLibs=false` the VMAs may show the
APK path).

## 4. On-device post-mortem (v1–v7)

### 4.1 Build outcomes

| Build | Change | Outcome |
| :--- | :--- | :--- |
| v1–v4 | Re-signed splits + gadget + watchdog | Main thread hung >14 s in `y.N.b()` (from `y.ab.<clinit>`) — signature check |
| v5 | NOP'd `y.N.b()` + `y.aI.a` sites; skipped `y.N.a(AppInfo, CL)` | Hung in `System.loadLibrary("ironsource-ads")` — packed ad lib needs SHIELD worker init |
| v6 | Restored `y.N.a(AppInfo, CL)`; NOP'd IronSource `<clinit>` + `create()` | SHIELD init clean in 90 ms; then `UnsatisfiedLinkError: y.p.d(int)` (binder still NOP'd) |
| v7 | Restored 24 `y.aI.a` invokes; kept `y.N.b()` NOP'd; Java dumper in `LibsSideload` | `UnsatisfiedLinkError: y.aI.a(Class, int)` — `y.N.b()` is its registrar |

The v7 crash is the definitive proof that **smali-only edits cannot bypass the barrier**:
restoring the binder calls requires the signature-gated `y.N.b()`, and calling
`y.N.b()` on a re-signed APK hangs.

### 4.2 Smali toolchain semantics (empirically proven)

Micro-tests in `work/dex_surgery/_smtest1..4/` (sources + assembler output included):

- `.registers N` = **total** register count including parameters/`this`.
- Every resolved register in a **plain-form** instruction must be ≤ `v15` —
  **including parameters** (`enc_p0r16` OK / `enc_p0r17` FAIL). With 1 parameter,
  `.registers` must be ≤ 16 (core `v0`–`v14`, `p0 = v15`).
- High registers only via `/from16` or `/range` forms.
- `move-long` is not accepted by this smali build (use `move-wide`);
  `put-static*` forms rejected; `ushr-long`, `if-gt`, `long-to-int`, `int-to-long`,
  `add-int/2addr` all fine.
- Some malformed instructions are **silently skipped** (assembly "succeeds" with a
  truncated method) — always verify with a baksmali round-trip, not just exit codes.
- `System.loadLibrary` descriptor is `(Ljava/lang/String;)V`, **not** `...Z` — a wrong
  descriptor throws `NoSuchMethodError` at runtime (caught → silent no-dump).

### 4.3 Packaging bugs found

- The Frida gadget `.so` must be added **`ZIP_STORED`**, not `ZIP_DEFLATED`
  (deflated gadget → `dlopen` failure on the extracted file). Fixed in `make_base_v3.py`.
- All splits must be co-signed with the same key; install with
  `adb install-multiple --bypass-low-target-sdk-block` on Android 14+.

### 4.4 Unbuilt v8 designs (documented, never implemented)

1. **Pure-smali lookup table:** replace `y.p.d(int)` with a Java lookup table built from
   runtime string dumps, re-NOP `y.aI.a`, and stub the remaining native consumers.
   Requires enumerating every string ID actually used at boot.
2. **Native-patch route:** patch `libsupercell_hayday.so` itself (signature-check branch
   or the `y.N.b()` gate) instead of the Java layer — needs a runtime dump of the SHIELD
   library and careful re-packing; never attempted.

## 5. `eliaswen` toolchain mechanics (v1.43.150, unprotected)

Documented from source reading of the open-source toolchain used by Track A:

- **`hd-patcher` (pure Rust):**
  - Patches the server's **X25519 public key** into `libg.so` as **16 `MOVZ` limbs**
    (the key is assembled instruction-by-instruction in the client's crypto init).
  - Rewrites the **`/env_settings` bootstrap URL** with a **128-byte XOR** encoding.
  - Bypasses the client's **private-IPv4 connect filter** so `127.0.0.1` /
    `--allow-local-ranges` targets are accepted.
  - Rebuilds a **73,829-record delta-encoded integrity VM** so the patched client
    passes its own integrity checks.
- **`hd-dumper`:** extracts the 14 runtime resource tables (CSV/JSON) and uses a
  **build-independent ARM64 data-type registry scanner** (`src/native/aarch64.rs`)
  rather than hardcoded offsets.
- **`hd-server` (Rust):** implements the wire protocol (real message IDs, e.g.
  `OwnHomeData = 26017`, `EndClientTurn = 11292`), admin/dev-cheat flags, and officially
  supports Android (Termux / `adb shell`) builds — the basis of the local-only mode.
  Note: it sends `OwnHomeDataMessage` **7 seconds** after `PostLoginReady`
  (`after_ready_delay_ms`); any intermediate proxy must not impose shorter timeouts.
