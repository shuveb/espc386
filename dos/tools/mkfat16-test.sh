#!/bin/sh
# Checks the firmware's hard disk image formatter on this machine: builds
# tiny386/esp/main/mkfat16.c, makes an image of every size the board offers
# and of some in between that "dm create" takes (2049 MB is the smallest
# FAT32 one; FAT16 to 2048 MB, FAT32 above; sparse files, so 32 GB is no
# trouble) and has mtools and fsck_msdos look at each; then the boot sector merge
# (mkfat16_bootsect, mkfat32_bootsect) on the smallest and the largest of
# each kind.  Needs cc, mtools;
# fsck_msdos is used when present (macOS), and its absence is said.
#
#   dos/tools/mkfat16-test.sh            all sizes
#   dos/tools/mkfat16-test.sh boot OUT   also: a bootable 9.8 MiB FreeDOS image
#                                        at OUT, made like the board's dmsys.c
#                                        (to flash as hd.img and boot from)
set -eu
mode=${1:-}
bootout=${2:-}
here=$(cd "$(dirname "$0")" && pwd)
dos=$here/..
src=$dos/../tiny386/esp/main
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cc -Wall -Werror -O1 -include unistd.h -I"$src" -o "$tmp/mkfat16" "$here/mkfat16-host.c" "$src/mkfat16.c"

fail=0
nofsck=
command -v fsck_msdos > /dev/null || nofsck=" (fsck_msdos is not here: not run)"
u32() { set -- $(od -A n -t u1 -j "$2" -N 4 "$1"); echo $(( $1 + $2 * 256 + $3 * 65536 + $4 * 16777216 )); }
for mb in 32 33 64 128 256 504 1024 2047 2048 2049 4096 8192 16384 32767 32768; do
	img=$tmp/t.img
	"$tmp/mkfat16" "$img" $mb
	sectors=$(( mb * 1024 * 1024 / 512 / 1008 * 1008 ))
	size=$(wc -c < "$img" | tr -d ' ')
	[ "$size" = $(( sectors * 512 )) ] || { echo "$mb MB: size $size"; fail=1; }
	# partition table: one active entry from sector 63 to the end of the disk
	set -- $(od -A n -t u1 -j 446 -N 16 "$img")
	start=$(( $9 + ${10} * 256 + ${11} * 65536 + ${12} * 16777216 ))
	len=$(( ${13} + ${14} * 256 + ${15} * 65536 + ${16} * 16777216 ))
	type=$5
	# (2048 MB is a little over what FAT16 holds: up to 64 clusters stay
	# unused there.  FAT32 fills the disk.)
	slack=0; [ $mb -gt 2048 ] || slack=$(( 64 * 65 ))
	[ "$1" = 128 ] && [ "$start" = 63 ] && [ $(( start + len )) -le "$sectors" ] &&
		[ $(( start + len )) -ge $(( sectors - slack )) ] ||
		{ echo "$mb MB: partition table: active $1 start $start len $len"; fail=1; }
	if [ $mb -gt 2048 ]; then want=12     # FAT32, LBA
	elif [ $mb -gt 504 ]; then want=14    # past cylinder 1024: LBA
	elif [ $mb -eq 32 ]; then want=4      # under 65536 sectors
	else want=6; fi
	[ "$type" = $want ] || { echo "$mb MB: partition type $type, expected $want"; fail=1; }
	info=$(minfo -i "$img@@32256" :: 2>&1) || { echo "$mb MB: minfo: $info"; fail=1; continue; }
	heads=$(echo "$info" | sed -n 's/^heads: //p' | tail -1)
	spt=$(echo "$info" | sed -n 's/^sectors per track: //p' | tail -1)
	hidden=$(echo "$info" | sed -n 's/^hidden sectors: //p')
	spc=$(echo "$info" | sed -n 's/^cluster size: \([0-9]*\) sectors/\1/p')
	[ "$heads" = 16 ] && [ "$spt" = 63 ] && [ "$hidden" = 63 ] ||
		{ echo "$mb MB: geometry $heads/$spt hidden $hidden"; fail=1; }
	if [ $mb -gt 2048 ]; then
		# FAT32: said so at 52h, FSINFO at sector 1, the boot sector's copy at 6
		at=$(( 63 * 512 ))
		[ "$(dd if="$img" bs=1 skip=$(( at + 82 )) count=5 2> /dev/null)" = FAT32 ] ||
			{ echo "$mb MB: not marked FAT32"; fail=1; }
		[ "$(dd if="$img" bs=1 skip=$(( at + 512 )) count=4 2> /dev/null)" = RRaA ] ||
			{ echo "$mb MB: no FSINFO sector"; fail=1; }
		[ "$(dd if="$img" bs=512 skip=63 count=1 2> /dev/null | od -A n -t x1)" = \
			  "$(dd if="$img" bs=512 skip=69 count=1 2> /dev/null | od -A n -t x1)" ] ||
			{ echo "$mb MB: the boot sector's copy differs"; fail=1; }
		[ $(( len / spc )) -le 1100000 ] || { echo "$mb MB: $(( len / spc )) clusters"; fail=1; }
		# the cluster sizes the hints promise: 4 KB at 4 GB to 32 KB at 32 GB
		case $mb in 4096) w=8 ;; 8192) w=16 ;; 16384) w=32 ;; 32768) w=64 ;; *) w=$spc ;; esac
		[ "$spc" = $w ] || { echo "$mb MB: $spc sectors a cluster, expected $w"; fail=1; }
		# FSINFO whole, before mtools writes to it: its three signatures, a
		# free count (checked against fsck's below), next free cluster 3,
		# and its copy at sector 7
		fi_at=$(( at + 512 ))
		fsfree=$(u32 "$img" $(( fi_at + 488 )))
		[ "$(dd if="$img" bs=1 skip=$(( fi_at + 484 )) count=4 2> /dev/null)" = rrAa ] &&
			[ "$(u32 "$img" $(( fi_at + 508 )))" = 2857697280 ] &&
			[ "$(u32 "$img" $(( fi_at + 492 )))" = 3 ] ||
			{ echo "$mb MB: FSINFO signatures or next free cluster"; fail=1; }
		[ "$(dd if="$img" bs=512 skip=64 count=1 2> /dev/null | od -A n -t x1)" = \
			  "$(dd if="$img" bs=512 skip=70 count=1 2> /dev/null | od -A n -t x1)" ] ||
			{ echo "$mb MB: FSINFO's copy differs"; fail=1; }
		if [ -z "$nofsck" ]; then
			# (fsck_msdos exits 0 with a wrong count and only says so)
			dd if="$img" of="$tmp/part.img" bs=512 skip=63 conv=sparse 2> /dev/null
			fsck_msdos -n "$tmp/part.img" > "$tmp/fsck0.out" 2>&1 || true
			rm -f "$tmp/part.img"
			clfree=$(sed -n 's/.*free (\([0-9]*\) clusters).*/\1/p' "$tmp/fsck0.out")
			if grep -q "not correct" "$tmp/fsck0.out" || [ "$clfree" != "$fsfree" ]; then
				echo "$mb MB: FSINFO says $fsfree clusters free, fsck ${clfree:-nothing}"
				cat "$tmp/fsck0.out"; fail=1
			fi
		fi
	fi
	# a file in, a file out
	echo "hello $mb" > "$tmp/h.txt"
	mmd -i "$img@@32256" ::DIR
	mcopy -i "$img@@32256" "$tmp/h.txt" ::DIR/HELLO.TXT
	[ "$(mtype -i "$img@@32256" ::DIR/HELLO.TXT)" = "hello $mb" ] || { echo "$mb MB: file content"; fail=1; }
	free=$(mdir -i "$img@@32256" :: | sed -n 's/ bytes free//p' | tr -d ' ')
	fsck="not run (no fsck_msdos)"
	if command -v fsck_msdos > /dev/null; then
		# (sparse: the images are nearly all zeros, also the big ones)
		dd if="$img" of="$tmp/part.img" bs=512 skip=63 conv=sparse 2> /dev/null
		if fsck_msdos -n "$tmp/part.img" > "$tmp/fsck.out" 2>&1 &&
		   ! grep -q "not correct" "$tmp/fsck.out"; then fsck=clean; else
			fsck=FAILED; fail=1; cat "$tmp/fsck.out"; fi
		rm -f "$tmp/part.img"
	fi
	echo "$mb MB: type $type, $spc sectors/cluster, $free bytes free, fsck $fsck"
	rm -f "$img"
done

# The boot sector merge: FreeDOS's code around the volume's own BPB
# (03h..3Dh on FAT16, 03h..59h on FAT32, which also has the copy at sector 6).
sect() { dd if="$1" bs=1 skip=$(( $2 + $3 )) count=$4 2> /dev/null | od -A n -t x1; }
for mb in 32 2048 4096 32768; do
	if [ $mb -gt 2048 ]; then bs=$dos/storage_root/fat32bs.bin; code=90; else
		bs=$dos/storage_root/fat16bs.bin; code=62; fi
	"$tmp/mkfat16" "$tmp/plain.img" $mb
	"$tmp/mkfat16" "$tmp/boot.img" $mb "$bs"
	at=$(( 63 * 512 ))
	[ "$(sect "$tmp/boot.img" $at 3 $(( code - 3 )))" = "$(sect "$tmp/plain.img" $at 3 $(( code - 3 )))" ] ||
		{ echo "$mb MB bootable: the BPB is not the volume's own"; fail=1; }
	[ "$(sect "$tmp/boot.img" $at 0 3)" = "$(sect "$bs" 0 0 3)" ] &&
		[ "$(sect "$tmp/boot.img" $at $code $(( 512 - code )))" = "$(sect "$bs" 0 $code $(( 512 - code )))" ] ||
		{ echo "$mb MB bootable: the code is not $(basename "$bs")'s"; fail=1; }
	[ $mb -le 2048 ] || [ "$(sect "$tmp/boot.img" $at 0 512)" = "$(sect "$tmp/boot.img" $(( at + 6 * 512 )) 0 512)" ] ||
		{ echo "$mb MB bootable: the boot sector's copy differs"; fail=1; }
	info=$(minfo -i "$tmp/boot.img@@32256" :: 2>&1) || { echo "$mb MB bootable: minfo: $info"; fail=1; }
	echo "hello" > "$tmp/h.txt"
	mcopy -i "$tmp/boot.img@@32256" "$tmp/h.txt" ::HELLO.TXT || { echo "$mb MB bootable: mcopy"; fail=1; }
	if command -v fsck_msdos > /dev/null; then
		dd if="$tmp/boot.img" of="$tmp/part.img" bs=512 skip=63 conv=sparse 2> /dev/null
		fsck_msdos -n "$tmp/part.img" > "$tmp/fsck.out" 2>&1 ||
			{ echo "$mb MB bootable: fsck"; cat "$tmp/fsck.out"; fail=1; }
		rm -f "$tmp/part.img"
	fi
	rm -f "$tmp/plain.img" "$tmp/boot.img"
done
bs=$dos/storage_root/fat16bs.bin
# a boot sector that is not one, and one for another FAT, are refused
cp "$bs" "$tmp/bad1.bin"; printf '\0' | dd of="$tmp/bad1.bin" bs=1 seek=511 conv=notrunc 2> /dev/null
cp "$bs" "$tmp/bad2.bin"; printf 'FAT12' | dd of="$tmp/bad2.bin" bs=1 seek=54 conv=notrunc 2> /dev/null
# (exit status 3 is "boot sector not accepted": any other failure is not
# what is being checked)
refused() { r=0; "$tmp/mkfat16" "$tmp/x.img" "$1" "$2" 2> /dev/null || r=$?; rm -f "$tmp/x.img"; [ $r = 3 ]; }
for b in bad1 bad2; do
	refused 32 "$tmp/$b.bin" || { echo "boot sector $b was not refused"; fail=1; }
done
# and each kind takes only its own
refused 4096 "$bs" || { echo "the FAT16 boot sector was not refused on FAT32"; fail=1; }
refused 32 "$dos/storage_root/fat32bs.bin" || { echo "the FAT32 boot sector was not refused on FAT16"; fail=1; }
echo "boot sector merge: checked for 32, 2048, 4096 and 32768 MB"

if [ "$mode" = boot ]; then
	out=$bootout
	# (no fallback: a failure here is a failure)
	"$tmp/mkfat16" "$out" 10 "$dos/storage_root/fat16bs.bin"
	mkdir "$tmp/fd"
	mcopy -s -n -i "$dos/storage_root/freedos.img" ::/ "$tmp/fd/"
	rm -f "$tmp/fd/FDAUTO.BAT" "$tmp/fd/fdauto.bat"
	# (the board copies in the floppy's directory order, this in the shell's:
	# the boot sector finds KERNEL.SYS by name, so the order does not matter)
	mcopy -s -i "$out@@32256" "$tmp"/fd/* ::/
	printf '@echo off\r\nSET DOSDRV=C:\r\nSET DOSDIR=C:\\FREEDOS\r\nSET PATH=%%dosdir%%\\BIN\r\necho.\r\necho FreeDOS booted from a hard disk image made by mkfat16.\r\necho.\r\n' > "$tmp/FDAUTO.BAT"
	mcopy -i "$out@@32256" "$tmp/FDAUTO.BAT" ::FDAUTO.BAT
	echo "bootable image: $out ($(wc -c < "$out" | tr -d ' ') bytes)"
	mdir -i "$out@@32256" :: | tail -8
fi
[ $fail = 0 ] && echo "all sizes pass$nofsck" || { echo "FAILED"; exit 1; }
