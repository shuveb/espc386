#!/bin/bash
# Benchmark loop for the board: flash the current firmware build together with
# a floppy that starts a program right after FreeDOS boots (by default
# Landmark System Speed Test 6.00), wait, then save the serial log and an HDMI
# frame of the result.
#
#   ./bench.sh <label> [serial-port]
#
# Output: out/bench/<label>.jpg and out/bench/<label>.log, and the score lines
# read from the picture by OCR (tools/ocr.swift, macOS only).  Check them against
# the picture and add them to ../PERFORMANCE.md.
#
# Needs storage_root/hd.img (./build-hd.sh): LM60.EXE is taken from it, so the
# benchmark floppy is never committed.  The board is left booting into
# the benchmark; ./build-image.sh && ./flash.sh puts the normal system back.
# Exit status: 1 crash or a failed step, 2 UNTIL never seen, 3 no score read.
# Environment: CAM (capture device name), WAIT (seconds from reset to capture),
# RUN (DOS commands appended to FDAUTO.BAT, one a line), SHOW (grep -E pattern
# for the OCR lines to print), UNTIL (Python regular expression searched in
# the whole serial log: capture 2 s after it matches instead of after WAIT
# seconds, which is then the limit; not seen by then is an error), ADD_C
# ("file:DOS path" entries separated by spaces, copied onto the benchmark copy
# of drive C:; each file's time is set to a fixed date).
set -e -o pipefail
cd "$(dirname "$0")"
LABEL=${1:?usage: bench.sh <label> [serial-port]}
PORT=${2:-/dev/cu.usbmodem11401}
CAM=${CAM:-UGREEN 25773}
WAIT=${WAIT:-80}
RUN=${RUN:-A:\\LM60.EXE /b}
SHOW=${SHOW:-MH|chr|with a|8028|B028}
. ~/esp/esp-idf-v6.0.3/export.sh >/dev/null
BUILD=../tiny386/esp/build
B=out/bench
mkdir -p "$B/root"
# never a picture or log of an earlier run under this label
rm -f "$B/$LABEL.jpg" "$B/$LABEL.log"

# Benchmark floppy: the normal one plus LM60.EXE, started from FDAUTO.BAT.
cp storage_root/tiny386.ini storage_root/hd.img storage_root/freedos.img storage_root/fat16bs.bin "$B/root/"
mcopy -n -o -i storage_root/hd.img@@32256 ::/DOSBENCH/MARKS/LM60/LM60.EXE "$B/LM60.EXE"
# One fixed time on every file put into the images (mcopy -m keeps it), or the
# images differ from run to run and the storage partition is flashed each time.
touch -t 202601010000 "$B/LM60.EXE"
mcopy -m -o -i "$B/root/freedos.img" "$B/LM60.EXE" ::LM60.EXE
{ cat floppy/FDAUTO.BAT; printf '%s\n' "$RUN" | sed $'s/$/\r/'; } > "$B/FDAUTO.BAT"
touch -t 202601010000 "$B/FDAUTO.BAT"
mcopy -m -o -i "$B/root/freedos.img" "$B/FDAUTO.BAT" ::FDAUTO.BAT
for f in $ADD_C; do     # "file:DOS path" entries, separated by spaces
    case $f in *:*) ;; *) echo "ADD_C entry '$f' is not file:DOS path" >&2; exit 1;; esac
    [ -f "${f%%:*}" ] || { echo "ADD_C: no file ${f%%:*}" >&2; exit 1; }
    touch -t 202601010000 "${f%%:*}"
    mcopy -m -o -i "$B/root/hd.img@@32256" "${f%%:*}" "::${f#*:}"
done

# The storage partition takes the longest to flash; skip it when unchanged.
STAMP=$(cat "$B"/root/* bios/bios.bin bios/vgabios.bin | shasum -a 256 | cut -d' ' -f1)
PARTS=(0x2000 "$BUILD/bootloader/bootloader.bin"
       0x8000 "$BUILD/partition_table/partition-table.bin"
       0x10000 "$BUILD/tiny386.bin")
if [ "$(cat "$B/flashed.stamp" 2>/dev/null)" != "$STAMP" ]; then
    python "$IDF_PATH/components/fatfs/wl_fatfsgen.py" --output_file "$B/storage.bin" \
        --partition_size 0xC00000 --sector_size 4096 "$B/root"
    PARTS+=(0x3d0000 bios/bios.bin 0x3f0000 bios/vgabios.bin 0x400000 "$B/storage.bin")
fi
rm -f "$B/flashed.stamp"
python -m esptool --chip esp32p4 -p "$PORT" -b 460800 \
    --before default-reset --after hard-reset \
    write-flash --flash-mode dio --flash-size 16MB --flash-freq 80m "${PARTS[@]}"
echo "$STAMP" > "$B/flashed.stamp"

# Log serial output while the board boots and the capture card locks on.
TIMEOUT=
python - "$PORT" "$WAIT" "$B/$LABEL.log" "$UNTIL" <<'EOF' || { [ $? = 2 ] || exit 1; TIMEOUT=1; }
import re, serial, sys, time
port, secs, out = sys.argv[1], float(sys.argv[2]), sys.argv[3]
until = re.compile(sys.argv[4].encode()) if sys.argv[4] else None
s = serial.Serial(port, 115200, timeout=0.2)
s.dtr = False; s.rts = True; time.sleep(0.2); s.rts = False
t = time.time(); buf = b''
matched = until is None
errors = 0      # read errors in a row: the port goes away briefly at reset
while time.time() - t < secs:
    if until and until.search(buf):
        until = None
        matched = True
        secs = time.time() - t + 2
    try:
        buf += s.read(4096)
        errors = 0
    except Exception as e:
        errors += 1
        if errors > 30:
            open(out, 'wb').write(buf)
            sys.exit('serial port %s keeps failing: %s' % (port, e))
        time.sleep(0.3)
        try:
            s.close(); s = serial.Serial(port, 115200, timeout=0.2)
        except Exception:
            pass
open(out, 'wb').write(buf)
if not buf:
    sys.exit('nothing read from %s' % port)
if not matched:
    print('TIMEOUT: %r not in the serial log after %s s' % (sys.argv[4], sys.argv[2]),
          file=sys.stderr)
    sys.exit(2)
print('captured %.0f s after reset' % (time.time() - t))
EOF
imagesnap -q -w 2 -d "$CAM" "$B/$LABEL.jpg" 2>"$B/imagesnap.err" ||
    { echo "capture from '$CAM' failed:" >&2; cat "$B/imagesnap.err" >&2; exit 1; }
[ -s "$B/$LABEL.jpg" ] || { echo "no frame written to $B/$LABEL.jpg" >&2; exit 1; }
if grep -a -q -E "abort\(\) was called|Guru Meditation|psram error" "$B/$LABEL.log"; then
    echo "CRASH in serial log: $B/$LABEL.log" >&2
    grep -a -m 5 -E "abort\(\) was called|Guru Meditation|psram error|Stack smashing" "$B/$LABEL.log" >&2
    exit 1
fi
grep -a "vga: no memory" "$B/$LABEL.log" >&2 || true   # line tracking off
echo "$B/$LABEL.jpg"
if [ -n "$TIMEOUT" ]; then
    echo "no result: the program did not finish (frame and log kept)" >&2
    exit 2
fi
# Read the scores off the frame (macOS Vision OCR; the picture is the record).
[ -x "$B/ocr" ] || swiftc -O tools/ocr.swift -o "$B/ocr"
TEXT=$("$B/ocr" "$B/$LABEL.jpg") || { echo "OCR failed on $B/$LABEL.jpg" >&2; exit 1; }
SCORES=$(printf '%s\n' "$TEXT" | { grep -i -E "$SHOW" || true; } | tr '\n' '|')
if [ -z "$SCORES" ]; then
    echo "no result: nothing like '$SHOW' on $B/$LABEL.jpg, which reads:" >&2
    printf '%s\n' "$TEXT" >&2
    exit 3
fi
echo "$SCORES"
