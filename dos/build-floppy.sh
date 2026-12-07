#!/bin/bash
# Build storage_root/freedos.img: the FreeDOS 1.4 boot floppy, minus the
# installer, plus our FDCONFIG.SYS/FDAUTO.BAT and a few extra programs from the
# FreeDOS 1.4 package repository (the CD-ROM driver UDVD2 and SHSUCDX among them), and
# ESPC.COM (floppy/espc.asm: the start screen).  Needs mtools, curl, unzip and nasm.
# The archives are kept in downloads/ and checked against floppy/packages.sha256.
set -e
cd "$(dirname "$0")"
FD_ZIP_URL=https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/distributions/1.4/FD14-FloppyEdition.zip
FD_ZIP_SHA=45b1fa7c52dd996c3bfa5e352ffcd410781b952a6ad629f15a4c9ec4bbaefc5a
REPO=https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/repositories/1.4
IMG=storage_root/freedos.img

# package: files to copy into \FREEDOS\BIN (paths inside the package zip)
PACKAGES="
base/ctmouse:BIN/CTMOUSE.EXE,BIN/CTMOUSE/MOUSETST.COM
base/himemx:BIN/HimemX.exe
base/edit:BIN/EDIT.EXE,BIN/EDIT.HLP
base/debug:BIN/DEBUG.COM
base/choice:BIN/CHOICE.EXE
base/find:BIN/FIND.COM
base/sort:BIN/SORT.EXE
base/tree:BIN/TREE.COM
base/move:BIN/MOVE.EXE
base/mode:BIN/MODE.COM
base/label:BIN/LABEL.EXE
base/chkdsk:BIN/CHKDSK.EXE
util/pg:BIN/PG.EXE
archiver/unzip:BIN/UNZIP.EXE
drivers/udvd2:BIN/UDVD2.SYS
base/shsucdx:BIN/shsucdx.com
apps/doszip:BIN/DZ.EXE,BIN/dz.dos
games/flpybird:GAMES/FLPYBIRD/FLPYBIRD.COM
"

check() { echo "$2  $1" | shasum -a 256 -c - >/dev/null || { echo "checksum mismatch: $1" >&2; exit 1; }; }

mkdir -p downloads/freedos downloads/packages
[ -f downloads/freedos/FD14-FloppyEdition.zip ] || curl -fL -o downloads/freedos/FD14-FloppyEdition.zip "$FD_ZIP_URL"
check downloads/freedos/FD14-FloppyEdition.zip "$FD_ZIP_SHA"

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
unzip -q -o downloads/freedos/FD14-FloppyEdition.zip 144m/x86BOOT.img -d "$TMP"
cp "$TMP/144m/x86BOOT.img" "$TMP/floppy.img"
F="$TMP/floppy.img"

# Drop the installer to make room.
mdel -i "$F" ::setup.bat ::fdauto.bat ::fdconfig.sys \
    '::freedos/nls/setup.*' '::freedos/nls/slicer.*' \
    ::freedos/bin/slicerex.exe ::freedos/bin/fdwrapup.bat
mdeltree -i "$F" ::freedos/configs

mcopy -i "$F" floppy/FDCONFIG.SYS floppy/FDAUTO.BAT ::
# the start screen's banner and colours (floppy/espc.asm)
nasm -f bin -o "$TMP/ESPC.COM" floppy/espc.asm
mcopy -i "$F" "$TMP/ESPC.COM" ::freedos/bin/ESPC.COM

for entry in $PACKAGES; do
    pkg=${entry%%:*}; files=${entry#*:}; name=$(basename "$pkg")
    zip=downloads/packages/$name.zip
    [ -f "$zip" ] || curl -fL -o "$zip" "$REPO/$pkg.zip"
    check "$zip" "$(awk -v f="$name.zip" '$2==f{print $1}' floppy/packages.sha256)"
    for f in ${files//,/ }; do
        unzip -q -o -j "$zip" "$f" -d "$TMP/pkg"
        b=$(basename "$f")
        mcopy -i "$F" "$TMP/pkg/$b" "::freedos/bin/$(echo "$b" | tr a-z A-Z)"
    done
done

cp "$F" "$IMG"
mdir -i "$IMG" :: | tail -1
