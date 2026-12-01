#!/bin/sh
# Stop the LOCAL Hay Day private server on this phone.
cd "$(dirname "$0")" || exit 1

if [ -f server.pid ] && kill -0 "$(cat server.pid)" 2>/dev/null; then
    kill "$(cat server.pid)" && echo "Stopped local hd-server (PID $(cat server.pid))."
else
    echo "Not running."
fi
rm -f server.pid data/.hd-server.lock
