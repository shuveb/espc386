#!/bin/bash
# Build the flashable images for the Olimex ESP32-P4-PC into dos/out/:
#   storage.bin                      FAT image of storage_root/ (the `storage` partition)
#   tiny386-olimexp4pc-freedos.bin   everything merged into one 16 MB image
# Run after `idf.py -DBOARD=olimexp4pc build` in tiny386/esp, or after
# changing anything in storage_root/.
set -e
cd "$(dirname "$0")"
. ~/esp/esp-idf-v6.0.3/export.sh >/dev/null
BUILD=../tiny386/esp/build
mkdir -p out
python "$IDF_PATH/components/fatfs/wl_fatfsgen.py" --output_file out/storage.bin \
    --partition_size 0xC00000 --sector_size 4096 storage_root
python -m esptool --chip esp32p4 merge-bin -o out/tiny386-olimexp4pc-freedos.bin \
    --flash-mode dio --flash-size 16MB --flash-freq 80m --pad-to-size 16MB \
    0x2000   "$BUILD/bootloader/bootloader.bin" \
    0x8000   "$BUILD/partition_table/partition-table.bin" \
    0x10000  "$BUILD/tiny386.bin" \
    0x3d0000 bios/bios.bin \
    0x3f0000 bios/vgabios.bin \
    0x400000 out/storage.bin
