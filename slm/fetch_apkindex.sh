#!/usr/bin/env bash
# Downloads Alpine 3.24 aarch64 package indexes (main, community) used by build_kb.py.
set -euo pipefail
cd "$(dirname "$0")/kb" && mkdir -p raw && cd raw
for r in main community; do
  curl -sfL -o "APKINDEX-$r.tar.gz" "https://dl-cdn.alpinelinux.org/alpine/v3.24/$r/aarch64/APKINDEX.tar.gz"
  tar xzf "APKINDEX-$r.tar.gz" APKINDEX && mv APKINDEX "APKINDEX-$r.txt"
done
ls -l
