#!/bin/sh
# Starts this lab's services on 127.0.0.1. Run from /root/labs/net-01.
cd "$(dirname "$0")/files"
python3 service.py > ../server.log 2>&1 &
echo $! > ../server.pid
