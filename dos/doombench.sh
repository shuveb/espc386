#!/bin/bash
# Graphics speed test: Doom 1.9 shareware plays the first 420 ticks of its
# DEMO3 as fast as it can (about 30 s) and prints the frames per second.
#
#   ./doombench.sh <label> [serial-port]
#
# Uses bench.sh; the picture is taken as soon as Doom is back in text mode
# (the firmware's "vga: mode" lines).  FULL=1 plays all 2134 ticks instead;
# BIG=1 uses the full-size view at high detail (min.cfg: a small view, low
# detail).
set -e
cd "$(dirname "$0")"
B=out/bench
mkdir -p "$B"
DEMO=demo3
if [ -z "$FULL" ]; then
    # made once: a new file time would change the disk image, and bench.sh
    # flashes the disk again whenever it changes
    if [ ! -f "$B/SHORT.LMP" ]; then
        mcopy -n -o -i storage_root/hd.img@@32256 ::/DOSBENCH/MARKS/DOOMS/DOOM1.WAD "$B/DOOM1.WAD"
        python3.11 tools/cutdemo.py "$B/DOOM1.WAD" DEMO3 420 "$B/SHORT.LMP" >/dev/null
    fi
    export ADD_C="$B/SHORT.LMP:/DOSBENCH/MARKS/DOOMS/SHORT.LMP"
    DEMO=short
fi
CFG=min.cfg
if [ -n "$BIG" ]; then
    # the view at full size and high detail instead of the pack's small one
    mcopy -n -o -i storage_root/hd.img@@32256 ::/DOSBENCH/MARKS/DOOMS/MIN.CFG "$B/MIN.CFG"
    sed -E $'s/^(screenblocks[ \t]+).*/\\110\r/; s/^(detaillevel[ \t]+).*/\\10\r/' "$B/MIN.CFG" > "$B/BIG.CFG"
    ADD_C="$ADD_C $B/BIG.CFG:/DOSBENCH/MARKS/DOOMS/BIG.CFG"
    CFG=big.cfg
fi
export ADD_C
RUN="C:
CD \\DOSBENCH\\MARKS\\DOOMS
DOOM -config $CFG -timedemo $DEMO
DOOMFPS1" SHOW='timed|FPS' WAIT=${WAIT:-330} \
UNTIL=${UNTIL:-'vga: mode 2[\s\S]*vga: mode 1'} ./bench.sh "$@"
