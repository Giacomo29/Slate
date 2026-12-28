#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
FQBN='esp32:esp32:esp32s3:CDCOnBoot=cdc,USBMode=hwcdc,FlashSize=16M,PSRAM=opi,UploadSpeed=115200,PartitionScheme=app3M_fat9M_16MB'
case "${1:-compile}" in
  compile) arduino-cli compile --fqbn "$FQBN" --output-dir build DeskPad ;;
  flash)
    port="${2:-}"
    if [[ -z "$port" ]]; then
      shopt -s nullglob; ports=(/dev/cu.usbmodem*)
      if [[ ${#ports[@]} -ne 1 ]]; then echo 'Specify the port: ./build.sh flash /dev/cu.usbmodemXXXX' >&2; arduino-cli board list; exit 1; fi
      port="${ports[0]}"
    fi
    arduino-cli compile --fqbn "$FQBN" --output-dir build DeskPad
    arduino-cli upload --fqbn "$FQBN" --port "$port" --input-dir build DeskPad ;;
  *) echo 'Usage: ./build.sh compile | flash [port]' >&2; exit 2;;
esac
