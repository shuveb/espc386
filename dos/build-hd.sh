#!/bin/bash
# Build storage_root/hd.img: a small FAT hard disk (drive C:) holding
#   C:\DOSBENCH  Phil's Computer Lab DOS Benchmark Pack 1.6, without Quake
#                (19 MB, does not fit in flash)
#   C:\TOPBENCH  TOPBENCH 0.40c
# The image is not committed; the archives are downloaded into downloads/ and
# checked against the SHA-256 values below.  Needs mtools, curl and unzip.
set -e
cd "$(dirname "$0")"
PACK_URL=https://www.philscomputerlab.com/uploads/3/7/2/3/37231621/dosbench_v1.6.zip
PACK_SHA=4d99356011d420c9f37f3f2f727e2c820fa3aa3878b86fdcc65db09699f547a6
TOPB_URL=https://github.com/MobyGamer/TOPBENCH/releases/download/0.40c/TOPBV40C.ZIP
TOPB_SHA=de3ebae63f0e7bff5b5b8cb513e96ff90480c1235f188e666a00f69894ad81e6
IMG=storage_root/hd.img
# tiny386 reports 16 heads, 63 sectors/track; 24 cylinders = 11.8 MiB.
CYLS=24 HEADS=16 SECTS=63

check() { echo "$2  $1" | shasum -a 256 -c - >/dev/null || { echo "checksum mismatch: $1" >&2; exit 1; }; }
D=downloads/benchmarks; mkdir -p $D
[ -f $D/dosbench_v1.6.zip ] || curl -fL -A "Mozilla/5.0" -o $D/dosbench_v1.6.zip "$PACK_URL"
[ -f $D/TOPBV40C.ZIP ] || curl -fL -o $D/TOPBV40C.ZIP "$TOPB_URL"
check $D/dosbench_v1.6.zip "$PACK_SHA"
check $D/TOPBV40C.ZIP "$TOPB_SHA"

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/DOSBENCH" "$TMP/TOPBENCH"
unzip -q $D/dosbench_v1.6.zip -x 'MARKS/QUAKES/*' -d "$TMP/DOSBENCH"
unzip -q $D/TOPBV40C.ZIP -d "$TMP/TOPBENCH"

dd if=/dev/zero of="$TMP/hd.img" bs=512 count=$((CYLS * HEADS * SECTS)) 2>/dev/null
export MTOOLSRC="$TMP/mtoolsrc"
echo "drive c: file=\"$TMP/hd.img\" partition=1" > "$MTOOLSRC"
mpartition -I -t $CYLS -h $HEADS -s $SECTS c:
mpartition -c -a -T 0x01 -t $CYLS -h $HEADS -s $SECTS c:
mformat -v BENCH c:
mcopy -s -Q "$TMP/DOSBENCH" "$TMP/TOPBENCH" c:
cp "$TMP/hd.img" "$IMG"
mdir c: ; minfo c: | grep -i -E "cluster size|sectors per|fat bits|disk type" || true
