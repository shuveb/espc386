#!/bin/bash
# Benchmark loop for the board: flash the current firmware build together with
# a floppy that starts Landmark System Speed Test 6.00 right after FreeDOS
# boots, wait, then save the serial log and an HDMI frame of the result.
#
#   ./bench.sh <label> [serial-port]
#
# Output: out/bench/<label>.jpg and out/bench/<label>.log, and the score lines
# read from the picture by OCR (tools/ocr.swift, macOS only).  Check them against
# the picture and add them to ../PERFORMANCE.md.
#
# Needs storage_root/hd.img (./build-hd.sh): LM60.EXE is taken from it, so the
# benchmark floppy is never committed.  The board is left booting into
# Landmark; ./build-image.sh && ./flash.sh puts the normal system back.
# Environment: CAM (capture device name), WAIT (seconds from reset to capture),
# RUN (DOS command appended to FDAUTO.BAT).
set -e
cd "$(dirname "$0")"
LABEL=${1:?usage: bench.sh <label> [serial-port]}
PORT=${2:-/dev/cu.usbmodem11401}
CAM=${CAM:-UGREEN 25773}
WAIT=${WAIT:-80}
RUN=${RUN:-A:\\LM60.EXE /b}
. ~/esp/esp-idf-v6.0.3/export.sh >/dev/null
BUILD=../tiny386/esp/build
B=out/bench
mkdir -p "$B/root"

# Benchmark floppy: the normal one plus LM60.EXE, started from FDAUTO.BAT.
cp storage_root/tiny386.ini storage_root/hd.img storage_root/freedos.img "$B/root/"
mcopy -n -o -i storage_root/hd.img@@32256 ::/DOSBENCH/MARKS/LM60/LM60.EXE "$B/LM60.EXE"
mcopy -o -i "$B/root/freedos.img" "$B/LM60.EXE" ::LM60.EXE
{ cat floppy/FDAUTO.BAT; printf '%s\r\n' "$RUN"; } > "$B/FDAUTO.BAT"
mcopy -o -i "$B/root/freedos.img" "$B/FDAUTO.BAT" ::FDAUTO.BAT

# The storage partition takes the longest to flash; skip it when unchanged.
STAMP=$(cat "$B"/root/* bios/bios.bin bios/vgabios.bin | shasum -a 256 | cut -d' ' -f1)
PARTS=(0x2000 "$BUILD/bootloader/bootloader.bin"
       0x8000 "$BUILD/partition_table/partition-table.bin"
       0x10000 "$BUILD/tiny386.bin")
if [ "$(cat "$B/flashed.stamp" 2>/dev/null)" != "$STAMP" ]; then
    python "$IDF_PATH/components/fatfs/wl_fatfsgen.py" --output_file "$B/storage.bin" \
        --partition_size 0xE00000 --sector_size 4096 "$B/root"
    PARTS+=(0x1d0000 bios/bios.bin 0x1f0000 bios/vgabios.bin 0x200000 "$B/storage.bin")
fi
rm -f "$B/flashed.stamp"
python -m esptool --chip esp32p4 -p "$PORT" -b 460800 \
    --before default-reset --after hard-reset \
    write-flash --flash-mode dio --flash-size 16MB --flash-freq 80m "${PARTS[@]}"
echo "$STAMP" > "$B/flashed.stamp"

# Log serial output while the board boots and the capture card locks on.
python - "$PORT" "$WAIT" "$B/$LABEL.log" <<'EOF'
import serial, sys, time
port, secs, out = sys.argv[1], float(sys.argv[2]), sys.argv[3]
s = serial.Serial(port, 115200, timeout=0.2)
s.dtr = False; s.rts = True; time.sleep(0.2); s.rts = False
t = time.time(); buf = b''
while time.time() - t < secs:
    try:
        buf += s.read(4096)
    except Exception:
        time.sleep(0.3)
        try:
            s.close(); s = serial.Serial(port, 115200, timeout=0.2)
        except Exception:
            pass
open(out, 'wb').write(buf)
EOF
imagesnap -q -w 2 -d "$CAM" "$B/$LABEL.jpg" 2>/dev/null
if grep -a -q -E "abort\(\) was called|Guru Meditation|psram error" "$B/$LABEL.log"; then
    echo "CRASH in serial log: $B/$LABEL.log" >&2
    grep -a -m 5 -E "abort\(\) was called|Guru Meditation|psram error|Stack smashing" "$B/$LABEL.log" >&2
    exit 1
fi
echo "$B/$LABEL.jpg"
# Read the scores off the frame (macOS Vision OCR; the picture is the record).
[ -x "$B/ocr" ] || swiftc -O tools/ocr.swift -o "$B/ocr"
"$B/ocr" "$B/$LABEL.jpg" | grep -E "MH|chr|with a|8028|B028" | tr '\n' '|'; echo
