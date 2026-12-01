#!/usr/bin/env python3
"""dump_libg.py — host-side Frida driver.
Connects to the Hay Day process via Frida Gadget (adb forward tcp:27042),
loads dump_libg.js, and writes each dumped libg.so memory region to disk
plus a manifest.json for the splicer."""
import json, os, pathlib, sys, time

import frida

HOST = "127.0.0.1:27042"
ROOT = pathlib.Path(__file__).resolve().parents[2]
JS_PATH = ROOT / "work" / "frida" / "dump_libg.js"
OUT_DIR = ROOT / "work" / "so_extracted" / "dump"

os.makedirs(OUT_DIR, exist_ok=True)
manifest = {"regions": [], "loadbase": None}


def on_message(message, data):
    if message["type"] == "send":
        payload = message.get("payload") or {}
        kind = payload.get("kind")
        if kind == "info":
            print("[*]", payload.get("msg"), flush=True)
        elif kind == "region":
            path = os.path.join(OUT_DIR, f"r{payload['idx']:02d}_{payload['vstart']}_{payload['perms']}.bin")
            with open(path, "wb") as f:
                f.write(data)
            manifest["regions"].append({
                "idx": payload["idx"],
                "vstart": int(payload["vstart"], 16),
                "fileoff": int(payload["fileoff"], 16),
                "perms": payload["perms"],
                "size": payload["size"],
                "file": os.path.basename(path),
            })
            print(f"[+] region {payload['idx']}: vstart=0x{payload['vstart']} size={payload['size']} -> {os.path.basename(path)}", flush=True)
        elif kind == "region-error":
            print("[!] region error:", payload, flush=True)
        elif kind == "done":
            manifest["loadbase"] = int(payload["loadbase"], 16)
            with open(os.path.join(OUT_DIR, "manifest.json"), "w") as f:
                json.dump(manifest, f, indent=2)
            print("[*] DONE — manifest written:", os.path.join(OUT_DIR, "manifest.json"), flush=True)
        elif kind == "error":
            print("[!] SCRIPT ERROR:", payload.get("msg"), flush=True)
        elif kind == "maps-debug":
            with open(os.path.join(OUT_DIR, "maps_debug.txt"), "w") as f:
                f.write(payload.get("data", ""))
            print("[*] maps debug saved", flush=True)
    else:
        print("[?] message:", json.dumps(message)[:500], flush=True)


def main():
    with open(JS_PATH, encoding="utf-8") as f:
        js = f.read()

    print(f"[*] connecting to {HOST} ...", flush=True)
    try:
        device = frida.get_device_manager().add_remote_device(HOST)
    except Exception as e:
        print("[-] cannot reach gadget at", HOST, ":", e, flush=True)
        sys.exit(2)

    session = None
    for attempt in range(45):  # wait up to ~90s: process fork + gadget listener startup
        try:
            session = device.attach("com.supercell.hayday")
            break
        except Exception as e:
            # frida 17: ProcessNotFoundError (process not there yet), TransportError /
            # ServerNotRunningError (gadget listener not up yet — loadLibrary(
            # 'frida-gadget') runs at top of onCreate, a few seconds after fork;
            # adb forward closes the proxy until then). Retry everything for 90s.
            if attempt % 5 == 0:
                print(f"[*] waiting for attach ({type(e).__name__})...", flush=True)
            time.sleep(2)
    if session is None:
        print("[-] com.supercell.hayday never appeared", flush=True)
        sys.exit(3)

    script = session.create_script(js)
    script.on("message", on_message)
    script.load()
    print("[*] script loaded; waiting for libg.so dump ...", flush=True)

    # keep alive until 'done' or 5 min
    t0 = time.time()
    while "loadbase" not in manifest and time.time() - t0 < 300:
        time.sleep(1)
    print("[*] exiting driver", flush=True)


if __name__ == "__main__":
    main()
