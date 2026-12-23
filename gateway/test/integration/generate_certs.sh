#!/usr/bin/env bash
set -euo pipefail
DIR="$1"
mkdir -p "$DIR"
openssl req -x509 -newkey rsa:2048 -nodes -days 2 \
  -keyout "$DIR/ca.key" -out "$DIR/ca.pem" \
  -subj "/CN=MOBSEC Local Integration CA" \
  -addext "basicConstraints=critical,CA:TRUE" \
  -addext "keyUsage=critical,keyCertSign,cRLSign" 2>/dev/null
openssl req -newkey rsa:2048 -nodes \
  -keyout "$DIR/server.key" -out "$DIR/server.csr" \
  -subj "/CN=localhost" 2>/dev/null
printf 'subjectAltName=IP:127.0.0.1,DNS:localhost\nbasicConstraints=CA:FALSE\nkeyUsage=digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\n' > "$DIR/server.ext"
openssl x509 -req -in "$DIR/server.csr" -CA "$DIR/ca.pem" -CAkey "$DIR/ca.key" \
  -CAcreateserial -out "$DIR/server.pem" -days 2 -extfile "$DIR/server.ext" 2>/dev/null
printf '%s\n' "$DIR/ca.pem"
