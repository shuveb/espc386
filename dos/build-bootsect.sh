#!/bin/bash
# Build storage_root/fat16bs.bin and fat32bs.bin: FreeDOS's FAT16 boot sector
# and its FAT32 one for LBA disks (the ones SYS writes), assembled from the
# FreeDOS kernel package's source.  The firmware puts them on new "bootable
# FreeDOS" hard disk images, around the image's own BPB
# (tiny386/esp/main/dmsys.c): FAT16 on images to 2 GB, FAT32 above.  The result is committed; rerun only to
# take a newer kernel package.  Needs curl, unzip and nasm (brew install nasm).
set -e
cd "$(dirname "$0")"
REPO=https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/repositories/1.4
ZIP=downloads/packages/kernel.zip
mkdir -p downloads/packages
[ -f $ZIP ] || curl -fL -o $ZIP "$REPO/base/kernel.zip"
echo "$(awk '$2=="kernel.zip"{print $1}' floppy/packages.sha256)  $ZIP" | shasum -a 256 -c - >/dev/null ||
    { echo "checksum mismatch: $ZIP" >&2; exit 1; }
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
unzip -q -j $ZIP SOURCE/KERNEL/SOURCES.ZIP -d "$TMP"
unzip -q -j "$TMP/SOURCES.ZIP" boot/boot.asm boot/boot32lb.asm -d "$TMP"
nasm -dISFAT16 "$TMP/boot.asm" -o "$TMP/fat16bs.bin"
nasm "$TMP/boot32lb.asm" -o "$TMP/fat32bs.bin"
for f in fat16bs.bin fat32bs.bin; do
    [ "$(wc -c < "$TMP/$f")" -eq 512 ] || { echo "$f is not 512 bytes" >&2; exit 1; }
    cp "$TMP/$f" storage_root/$f
done
shasum -a 256 storage_root/fat16bs.bin storage_root/fat32bs.bin
