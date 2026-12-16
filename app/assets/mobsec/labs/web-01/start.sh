#!/bin/sh
# Starts this lab's services on 127.0.0.1. Run from /root/labs/web-01.
cd "$(dirname "$0")/files"
python3 -m http.server 8080 --bind 127.0.0.1 --directory site > ../server.log 2>&1 &
echo $! > ../server.pid
