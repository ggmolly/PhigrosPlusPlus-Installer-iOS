#!/usr/bin/env bash
# usage: fetch.sh <folder>, writes the latest Phigros++ release's phigrospp.ios (see release.m) and phigrospp.version
# there, once the first is signed by the key of release.pub and both are of the same version
set -euo pipefail
HERE=$(dirname "$(dirname "$(realpath "$0")")")
OUT=${1:?usage: fetch.sh <folder>}
DOWNLOAD=https://github.com/ggmolly/PhigrosPlusPlus/releases/latest/download
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$OUT"
curl -fsSL --output-dir "$OUT" --remote-name-all "$DOWNLOAD/phigrospp.ios" "$DOWNLOAD/phigrospp.version"
# openssl takes the key as DER: what says it's an ed25519 one, then its bytes
printf '302a300506032b6570032100%s' "$(cat "$HERE/release.pub")" | tr a-f A-F | basenc --base16 -d > "$TMP/key"
head -c 64 "$OUT/phigrospp.ios" > "$TMP/signature"
tail -c +65 "$OUT/phigrospp.ios" > "$TMP/pack"
openssl pkeyutl -verify -pubin -keyform DER -inkey "$TMP/key" -rawin -in "$TMP/pack" -sigfile "$TMP/signature"
read -r _ _ version _ < "$OUT/phigrospp.version"
read -r pack < "$TMP/pack"
[ "$pack" = "phigros++ ios 2 $version" ] || { echo "phigrospp.version is $version, the pack: $pack" >&2; exit 1; }
