#!/bin/bash
# Flash tiny386 + BIOS + FreeDOS boot floppy to the Olimex ESP32-P4-PC.
# Build the image first with ./build-image.sh.
# Usage: ./flash.sh [serial-port]     (port is auto-detected if omitted)
set -e
cd "$(dirname "$0")/out"
# bench.sh skips the storage partition when this says its own is on the board
rm -f bench/flashed.stamp
. ~/esp/esp-idf-v6.0.3/export.sh >/dev/null
PORT_ARGS=()
[ -n "$1" ] && PORT_ARGS=(-p "$1")
python -m esptool --chip esp32p4 "${PORT_ARGS[@]}" -b 460800 \
    --before default-reset --after hard-reset \
    write-flash --flash-mode dio --flash-size 16MB --flash-freq 80m \
    0x0 tiny386-olimexp4pc-freedos.bin
