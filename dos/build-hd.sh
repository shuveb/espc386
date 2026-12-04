#!/bin/bash
# Build storage_root/hd.img: a small FAT hard disk (drive C:) holding
#   C:\DOSBENCH  Phil's Computer Lab DOS Benchmark Pack 1.6, without Quake
#                (19 MB, does not fit in flash)
#   C:\TOPBENCH  TOPBENCH 0.40c
#   C:\GAMES     small games that may be passed on freely: shareware episodes,
#                demos and freeware (list below and in C:\GAMES\README.TXT)
# The image is not committed; the archives are downloaded into downloads/ and
# checked against the SHA-256 values below.  Needs mtools, curl and unzip.
# The image is 9.8 MiB: the storage partition is 12 MB and also holds the
# boot floppy.  Wolfenstein 3D and Supaplex were on it when it was 11.8 MiB;
# they can go on an SD card image.
set -e
cd "$(dirname "$0")"
PACK_URL=https://www.philscomputerlab.com/uploads/3/7/2/3/37231621/dosbench_v1.6.zip
PACK_SHA=4d99356011d420c9f37f3f2f727e2c820fa3aa3878b86fdcc65db09699f547a6
TOPB_URL=https://github.com/MobyGamer/TOPBENCH/releases/download/0.40c/TOPBV40C.ZIP
TOPB_SHA=de3ebae63f0e7bff5b5b8cb513e96ff90480c1235f188e666a00f69894ad81e6
# Games, from the DOS Games Archive (https://www.dosgamesarchive.com/download/<game>):
# "file.php id  sha256  zip"
GAMES="386 5521f62645ccd6184804c24bc2f1e7ef605eb563ebf776f7f4373346865338c6 gameedge
242 2691c56bc853e01eb6de4cc765675d62b86490c5f603c78d3dbe0d3532813a41 lemming
110 1fa30e6bf1f00834cf61a9a807c8f93b7699317931dcd11a172c148e5efa6ac3 keen-box
768 0d6ae855da186a60ce4d03e6192f578bb99249d49deca1d2e4cc0a04611c1e68 pop1demo"
IMG=storage_root/hd.img
# tiny386 reports 16 heads, 63 sectors/track; 20 cylinders = 9.8 MiB.
CYLS=20 HEADS=16 SECTS=63

check() { echo "$2  $1" | shasum -a 256 -c - >/dev/null || { echo "checksum mismatch: $1" >&2; exit 1; }; }
D=downloads/benchmarks; mkdir -p $D
[ -f $D/dosbench_v1.6.zip ] || curl -fL -A "Mozilla/5.0" -o $D/dosbench_v1.6.zip "$PACK_URL"
[ -f $D/TOPBV40C.ZIP ] || curl -fL -o $D/TOPBV40C.ZIP "$TOPB_URL"
check $D/dosbench_v1.6.zip "$PACK_SHA"
check $D/TOPBV40C.ZIP "$TOPB_SHA"
G=downloads/games; mkdir -p $G
echo "$GAMES" | while read -r id sha name; do
    [ -f $G/$name.zip ] || curl -fL -A "Mozilla/5.0" -o $G/$name.zip "https://www.dosgamesarchive.com/file.php?id=$id"
    check $G/$name.zip "$sha"
done

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/DOSBENCH" "$TMP/TOPBENCH"
unzip -q $D/dosbench_v1.6.zip -x 'MARKS/QUAKES/*' -d "$TMP/DOSBENCH"
unzip -q $D/TOPBV40C.ZIP -d "$TMP/TOPBENCH"

# Games: the files as their own archives have them, without the DOS Games
# Archive's DOSBox start scripts; the Gamer's Edge disk (Dangerous Dave,
# Catacomb) whole, as its terms ask.
W="$TMP/GAMES"; mkdir -p "$W/PRINCE" "$W/KEEN" "$W/LEMMINGS" "$W/GAMEEDGE" "$TMP/x"
unzip -q $G/pop1demo.zip pop1.zip -d "$TMP/x"
unzip -q "$TMP/x/pop1.zip" pop1demo.exe -d "$TMP/x"
unzip -q "$TMP/x/pop1demo.exe" -d "$W/PRINCE" 2>/dev/null || [ -f "$W/PRINCE/PRINCE.EXE" ]   # (a self-extracting zip)
unzip -q -j $G/keen-box.zip 'KEEN/*' -x '*.txt' '*.ico' -d "$W/KEEN"
unzip -q $G/lemming.zip -d "$W/LEMMINGS"
unzip -q $G/gameedge.zip -d "$W/GAMEEDGE"
rm -rf "$TMP/x"
printf '%s\r\n' \
    'Games on this disk: shareware episodes, demos and freeware,' \
    'from the DOS Games Archive (www.dosgamesarchive.com).' \
    '' \
    'GAMEEDGE  Gamer'"'"'s Edge Sampler Disk (Softdisk):       GO.BAT, or' \
    '          Dangerous Dave                           DDAVE\DAVE.EXE' \
    '          Catacomb                                 CATACOMB\CATACOMB.EXE' \
    'LEMMINGS  Lemmings demo, four levels               VGALEMMI.BAT' \
    'KEEN      Commander Keen 1: Marooned on Mars,' \
    '          shareware episode                        KEEN1.EXE' \
    'PRINCE    Prince of Persia demo (Ctrl+Q quits)     PRINCE.EXE' > "$W/README.TXT"

dd if=/dev/zero of="$TMP/hd.img" bs=512 count=$((CYLS * HEADS * SECTS)) 2>/dev/null
export MTOOLSRC="$TMP/mtoolsrc"
echo "drive c: file=\"$TMP/hd.img\" partition=1" > "$MTOOLSRC"
mpartition -I -t $CYLS -h $HEADS -s $SECTS c:
mpartition -c -a -T 0x01 -t $CYLS -h $HEADS -s $SECTS c:
mformat -v BENCH c:
mcopy -s -Q "$TMP/DOSBENCH" "$TMP/TOPBENCH" "$TMP/GAMES" c:
cp "$TMP/hd.img" "$IMG"
mdir c: ; minfo c: | grep -i -E "cluster size|sectors per|fat bits|disk type" || true
