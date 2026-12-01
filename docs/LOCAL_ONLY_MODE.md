# Local-Only Mode — Hay Day server on the phone itself

Runs `hd-server` **on the phone**, next to the game. The patched APK already points at
`127.0.0.1`, so with a local server you need:

- ❌ no PC, ❌ no remote server, ❌ no SSH tunnel, ❌ no USB cable, ❌ no `adb reverse`
- ✅ just internet for game art assets (cached after first load)

Verified end-to-end during this project: full handshake, farm render, and sustained
gameplay turns with zero external infrastructure.

The X25519 key in `dumps/server-key.bin` must be the **same key baked into your installed
patched APK** — copy it from wherever the server ran before, and no re-patch/reinstall is
needed. (First-time setup: patch the APK against the key the local server generates.)

## Package layout

| Path | What it is |
| :--- | :--- |
| `hd-server` | Android arm64 `hd-server` binary (from the eliaswen releases; runs under Termux or plain `adb shell` — bionic-linked, no Termux required for basic operation) |
| `resources/` | The 14 runtime tables from `hd-dumper` |
| `data/` | Your account data (optional — copy from a previous server instance for farm continuity) |
| `dumps/server-key.bin` | The X25519 key matching your installed patched APK |
| `start.sh` / `stop.sh` | Start/stop with logging to `server.log` (in [`../local-server/`](../local-server/)) |

## One-time setup (Termux, ~30 s)

```sh
mkdir -p ~/hayday
cp -r /sdcard/hayday_local/* ~/hayday/    # if storage permission is not granted yet:
                                          # run termux-setup-storage first and tap Allow
cd ~/hayday && chmod +x hd-server start.sh stop.sh
./start.sh
```

(Transfer the package to `/sdcard/hayday_local/` however you like — `adb push`, a file
manager, etc. A `/data/local/tmp/` instance via `adb shell` works too.)

## Daily use (Termux)

```sh
cd ~/hayday
./start.sh           # before playing
./stop.sh            # when done (optional)
tail -f server.log   # watch connections / debug
```

After a phone reboot, just run `./start.sh` again. (Optional: the "Termux:Boot" app can
auto-start it on boot.)

## Two modes — don't mix them

| Mode | Server location | Needs | How to switch |
| :--- | :--- | :--- | :--- |
| **LOCAL** | this phone | nothing else | `./start.sh` in Termux |
| **REMOTE** | PC / WSL / VPS | that machine on + tunnel + `adb reverse tcp:8080/tcp:9339` | `./stop.sh`, then re-apply `adb reverse` from the PC (see [`PRIVATE_SERVER_GUIDE.md`](PRIVATE_SERVER_GUIDE.md)) |

The two modes fight over ports 8080/9339 — only one can own them at a time. If the local
server is running, `adb reverse` on a PC will fail to bind (expected). If reverse rules
are active, remove them (`adb reverse --remove-all`) before starting the local server.

## Launch gotcha

Start the game with the screen **awake and unlocked** — a launch while dozing/locked
stalls at the AUTH probe. `adb shell svc power stayon true` (while USB-charging) plus a
wake/unlock before relaunch avoids it; on foldables swipe in the active display's current
orientation.
