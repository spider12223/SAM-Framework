#!/usr/bin/env bash
# parts.sh <folder>: fetches and opens the encrypted parts of .github/workflows/linux-mac.yml. Needs PARTS and CI_KEY.
set -eu; [ -n "${CI_KEY:-}" ] || { echo "no CI_KEY: only S.A.M's own repository can build this way (see build.sh for DEPS)"; exit 1; }
mkdir -p "$1"; curl -fsSL --retry 3 -o "$1/parts.enc" "$PARTS"
openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass env:CI_KEY -in "$1/parts.enc" | tar -xz -C "$1"
rm "$1/parts.enc"; ls "$1"
