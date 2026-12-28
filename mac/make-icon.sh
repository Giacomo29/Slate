#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
input="${1:-AppIcon.png}"
[[ -f "$input" ]] || { echo 'Copia prima il PNG quadrato nella cartella mac.' >&2; exit 1; }
iconset="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$iconset"
trap 'rm -rf "$(dirname "$iconset")"' EXIT
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" "$input" --out "$iconset/icon_${size}x${size}.png" >/dev/null
  sips -z "$((size*2))" "$((size*2))" "$input" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o AppIcon.icns
