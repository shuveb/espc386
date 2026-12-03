#!/bin/bash
# Run a DOS program in tiny386 built for this machine with -DPD_STATS and collect
# the counters of the pre-decoded blocks (tiny386/fast/fast_pd_stats.h).  No board.
#
#   ./host-stats.sh <label>
#
# Environment: RUN (DOS commands appended to FDAUTO.BAT, one per line; default
# Landmark), STOP (million guest instructions to run, default 3000), EVERY
# (million instructions between records, default 250), SECS (wall-clock limit,
# default 600).
# Output: out/host/<label>.txt, summarised by tools/pd_stats.py.
#
# Needs storage_root/hd.img (./build-hd.sh) and mtools.  Builds
# ../tiny386/tiny386_headless on first use.
set -e
cd "$(dirname "$0")"
LABEL=${1:?usage: host-stats.sh <label>}
RUN=${RUN:-A:\\LM60.EXE /b}
STOP=${STOP:-3000}
EVERY=${EVERY:-250}
SECS=${SECS:-600}
T=../tiny386
H=out/host
mkdir -p "$H"
HD=${HD:-storage_root/hd.img}

if [ ! -x "$T/tiny386_headless" ]; then
    (cd "$T" && { [ -f fmopl.inc ] || make fmopl.inc CC=clang; } &&
        make tiny386_headless CC=clang USE_SLIRP=n USE_TUNTAP=n USE_FAST=pd \
            CFLAGS_="-I . -Wall -O2 -g -DPD_STATS -Wl,-dead_strip")
fi

# Floppy that starts the program from FDAUTO.BAT, as bench.sh does on the board.
cp storage_root/freedos.img "$H/$LABEL.img"
mcopy -n -o -i "$HD@@32256" ::/DOSBENCH/MARKS/LM60/LM60.EXE "$H/LM60.EXE"
mcopy -o -i "$H/$LABEL.img" "$H/LM60.EXE" ::LM60.EXE
{ cat floppy/FDAUTO.BAT; printf '%s\n' "$RUN" | sed 's/$/\r/'; } > "$H/FDAUTO.BAT"
mcopy -o -i "$H/$LABEL.img" "$H/FDAUTO.BAT" ::FDAUTO.BAT
# The guest writes to its disk: work on a copy.
cp "$HD" "$H/$LABEL-hd.img"

cat > "$H/$LABEL.ini" <<EOF
[pc]
bios = bios/bios.bin
vga_bios = bios/vgabios.bin
mem_size = 16M
vga_mem_size = 1M
fda = $H/$LABEL.img
hda = $H/$LABEL-hd.img
fill_cmos = 1

[display]
width = 800
height = 600

[cpu]
gen = 4
fpu = 1
EOF

PD_STATS_OUT="$H/$LABEL.txt" PD_STATS_EVERY=$EVERY PD_STATS_STOP=$STOP \
    perl -e 'alarm shift; exec @ARGV' "$SECS" "$T/tiny386_headless" "$H/$LABEL.ini" \
    > "$H/$LABEL.out" 2>&1 || true
rm -f "$H/$LABEL-hd.img"
echo "$H/$LABEL.txt: $(grep -c '^== record' "$H/$LABEL.txt") records"
