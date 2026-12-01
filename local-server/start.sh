#!/bin/sh
# Start the LOCAL Hay Day private server on this phone (no PC, no remote server).
cd "$(dirname "$0")" || exit 1

rm -f data/.hd-server.lock
[ -x ./hd-server ] || chmod +x hd-server 2>/dev/null

if [ -f server.pid ] && kill -0 "$(cat server.pid)" 2>/dev/null; then
    echo "Already running (PID $(cat server.pid)). Run stop.sh first."
    exit 1
fi

nohup ./hd-server \
  --resources-dir ./resources \
  --http-listen 127.0.0.1:8080 \
  --game-listen 127.0.0.1:9339 \
  --game-host 127.0.0.1 \
  --asset-url "http://game-assets.haydaygame.com/" \
  --cash 9999999 --diamonds 9999999 \
  --dev-friends --replay-commands --admin \
  >> server.log 2>&1 &

echo $! > server.pid
sleep 2

if kill -0 "$(cat server.pid)" 2>/dev/null; then
    echo "OK: local hd-server running (PID $(cat server.pid)). Open Hay Day."
    echo "Note: while this runs, 'adb reverse' on a PC cannot bind these ports — that is expected."
else
    echo "FAILED to start. Last lines of server.log:"
    tail -n 5 server.log
fi
