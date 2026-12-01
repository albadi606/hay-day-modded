# Private Server Deployment Guide — Hay Day v1.43.150 (build 1598)

A generic, infrastructure-agnostic walkthrough of the Track A pipeline, verified
end-to-end during this project. It uses the open-source
[`eliaswen`](https://github.com/eliaswen) toolchain (v0.2.0 releases used here).

**Two hosting modes** (mutually exclusive — they fight over ports 8080/9339):

| Mode | Server runs on | Needs |
| :--- | :--- | :--- |
| **Remote** | your PC / WSL / a VPS | SSH tunnel (if remote) + `adb reverse` |
| **Local-only** | the phone itself | nothing but the phone — see [`LOCAL_ONLY_MODE.md`](LOCAL_ONLY_MODE.md) |

> You must obtain the original APK yourself; it is not redistributed here.
> The private-server toolchain is third-party software — check its license and your
> local laws before use.

## Prerequisites

- Original **Hay Day v1.43.150, versionCode 1598** monolithic APK (arm64-v8a).
  Verify `lib/arm64-v8a/libg.so` inside it:
  SHA-256 `cf8d193c080fc21bb1dbfc97d7bbef8f161a1ce6608c06e4ef616d4e00c6175b`.
- `eliaswen` v0.2.0 prebuilts: `hd-dumper`, `hd-server`, `hd-patcher`
  (Windows `.exe`, Linux `.tar.gz`/`.deb`, Android `arm64` — from the repos' releases).
- `adb` (Android platform-tools), a USB-connected phone with USB debugging enabled.
- A signing keystore (any locally generated debug-style key works).

## Step 1 — verify the APK

```sh
unzip -p hayday_1.43.150_1598.apk lib/arm64-v8a/libg.so | sha256sum
# expect cf8d193c080fc21bb1dbfc97d7bbef8f161a1ce6608c06e4ef616d4e00c6175b
```

## Step 2 — dump the runtime resource tables (`hd-dumper`)

```sh
hd-dumper --apk hayday_1.43.150_1598.apk --out resources/
```

Produces the 14 runtime tables (`exp-levels.csv`, `command-schema.json`,
`command-evidence.json`, `home-greg.json`, `money-ids.json`, `order-resources.json`,
`replay-config.json`, `replay-tables.json`, `replay-type-tables.json`, `sources.json`,
`starter/*`, …). The server needs these at startup.

## Step 3 — run `hd-server`

```sh
mkdir -p ~/hayday && cd ~/hayday
# place hd-server + resources/ here, then:
./hd-server \
  --resources-dir ./resources \
  --http-listen 0.0.0.0:8080 \
  --game-listen 0.0.0.0:9339 \
  --game-host 127.0.0.1 \
  --asset-url "http://game-assets.haydaygame.com/" \
  --cash 9999999 --diamonds 9999999 \
  --dev-friends --replay-commands --admin
```

- On first start the server generates its **X25519 key pair**; the public key is printed
  in the startup log and the private key is stored at `dumps/server-key.bin`.
  **Keep this file** — the patched APK is bound to that public key. Reusing the key file
  when moving the server (PC → VPS → phone) means **no re-patch/reinstall** is needed.
- `--game-host` is the host the client is told to connect to; with `adb reverse` or a
  local server, `127.0.0.1` is correct.
- Art assets still come from Supercell's CDN (cached after first load).

## Step 4 — patch, sign, install (`hd-patcher`)

```sh
hd-patcher \
  --apk hayday_1.43.150_1598.apk \
  --server-public-key <SERVER_PUBLIC_KEY_FROM_STEP_3> \
  --allow-local-ranges \
  --host 127.0.0.1 --port 9339 \
  --bootstrap-url http://127.0.0.1:8080 \
  --out hayday_patched.apk
# then sign with your keystore (apksigner), and:
adb install --bypass-low-target-sdk-block hayday_patched.apk
adb reverse tcp:8080 tcp:8080
adb reverse tcp:9339 tcp:9339
```

`--bypass-low-target-sdk-block` is required on Android 14+ because the old client
targets a low SDK level.

### Remote-host mode (server on a VPS or another machine)

Forward the server's ports to your local machine, then `adb reverse` as above:

```sh
ssh -N -o ServerAliveInterval=30 -o ExitOnForwardFailure=yes \
  -L 127.0.0.1:8080:127.0.0.1:8080 \
  -L 127.0.0.1:9339:127.0.0.1:9339 \
  user@your-server
```

Wrap it in an auto-reconnect loop if the link is flaky. **WSL2 note:** with mirrored
networking mode, `adb reverse tcp:8080 tcp:8080` reaches a server running in WSL
directly — no extra proxy processes needed (and none to die silently).

## Verification (what a healthy session looks like)

Server log, in order:

1. `GET /env_settings?version=1.43.150&platform=android&store=2` (bootstrap)
2. game connection accepted on 9339
3. `ClientHello(10100)` accepted (fingerprint OK) → `ServerHello(20100)`
4. encrypted `Login(10101)` → `LoginOk(29501)` → `PostLoginReady(10366)`
5. **~7 s later:** `OwnHomeDataMessage(26017)` sent (deferred by design)
6. client gameplay turns: `EndClientTurn(11292)` with commands

On-screen: the farm renders; with the flags above, coins/diamonds show the starter base
plus the override, and the four dev-cheat friends appear (skip timers / skip tutorial /
add gold+diamonds / reset account).

## Gotchas (all hit and resolved during this project)

1. **The 7-second deferred `OwnHomeData`.** The server waits 7000 ms after
   `PostLoginReady` before sending the home data. Any TCP proxy in the chain with a
   shorter recv timeout (e.g. a default 5 s) kills the session right at the loading
   screen (`unsent_deferred: 1`). Prefer direct `adb reverse` over proxy chains; if you
   must proxy, clear socket timeouts after connecting.
2. **Launch with the screen awake and unlocked.** A launch while the device is dozing
   or locked stalls at the AUTH probe (bootstrap never completes). Wake + unlock first;
   `adb shell svc power stayon true` helps while USB-charging. On foldables, swipe in
   the *current* orientation of the active display — a portrait swipe on a landscape
   display silently does nothing.
3. **One mode owns the ports.** Local server and `adb reverse` rules cannot both own
   8080/9339. Remove all reverse rules (`adb reverse --remove-all`) before starting the
   local server; stop the local server before re-applying them.
4. **Key continuity.** Moving the server? Copy `dumps/server-key.bin` (and `data/` for
   account continuity) — the installed APK stays valid.
5. **Stale forwarders.** If the game says "unable to establish connection", check that
   whatever owns the forwarded ports is actually alive before blaming the client.
