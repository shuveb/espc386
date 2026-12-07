#!/bin/bash
# Exercises the disk manager's HTTP API on a running board (tiny386/esp/web/API.md).
#
#   dos/tools/webapi-test.sh [http://espc386.local]
#
# Without an SD card only the built-in images exist: the read-only half is
# tested and the rest is reported as skipped.  With a card it uploads a floppy
# image (whole and in parts), makes hard disk images (32 MB, and 4 GB when the
# card is exFAT and has the room), puts files into them and deletes everything
# it made (names start with ZZT).  The PC on the board is reset at the end.
# Drives A: and B: and the CD-ROM drive are used on the way (the built-in boot
# floppy goes into A:) and get back what they held; C: and D: are not changed.  The settings
# (picture size, volume ...) are changed too and get back what they were.
B=${1:-http://espc386.local}
cd "$(dirname "$0")/.." || exit 2
for tool in curl mcopy mtype cmp; do
	command -v $tool > /dev/null || { echo "$tool is needed (mtools: brew install mtools)"; exit 2; }
done
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0

# t <expected status> <method> <path> [curl args]: one request; body in $tmp/body
t() {
	local want=$1 method=$2 path=$3; shift 3
	local got
	got=$(curl -s -m 120 -o "$tmp/body" -w '%{http_code}' -X "$method" "$@" "$B$path")
	if [ "$got" = "$want" ]; then pass=$((pass + 1)); else
		fail=$((fail + 1)); echo "FAIL $method $path: $got, expected $want: $(head -c 200 "$tmp/body")"; fi
}
has() { grep -q "$1" "$tmp/body" || { fail=$((fail + 1)); echo "FAIL: no $1 in $(head -c 300 "$tmp/body")"; }; }
bad() { fail=$((fail + 1)); echo "FAIL: $*"; }
# free bytes on the card, from /api/state
sd_free() { curl -s -m 10 "$B/api/state" | grep -o '"sd":{[^}]*}' | sed -n 's/.*"free":\([0-9]*\).*/\1/p'; }
# fsck_part <image> <what>: the partition at sector 63 is a clean FAT volume
fsck_part() {
	if ! command -v fsck_msdos > /dev/null; then echo "no fsck_msdos here: $2 not checked"; return; fi
	dd if="$1" of="$tmp/part" bs=512 skip=63 2> /dev/null
	fsck_msdos -n "$tmp/part" > /dev/null 2>&1 || bad "fsck of $2"
}
# wait_job <name>: the job making that image has finished, with no error
# (the name: a create that was refused leaves the job before it on show)
wait_job() {
	local job=
	for _ in $(seq 600); do
		curl -s -m 10 "$B/api/state" > "$tmp/state"
		job=$(grep -o '"job":{[^}]*}' "$tmp/state")
		case $job in *"\"name\":\"$1\""*'"finished":true'*) break ;; esac
		sleep 1
	done
	case $job in *"\"name\":\"$1\""*) ;; *) return 1 ;; esac
	case $job in *'"error":null'*'"finished":true'*) return 0 ;; esac
	return 1
}
# everything this test makes, and an upload in parts left half-way
ZZT="floppy/ZZT.IMG floppy/ZZTCUT.IMG floppy/ZZTP.IMG hdd/ZZTE.IMG hdd/ZZTF.IMG hdd/ZZTG.IMG floppy/ZZTM.IMG cdrom/ZZT.ISO cdrom/ZZTR.ISO cdrom/ZZTB.BIN cdrom/ZZTN.BIN cdrom/ZZTB.ISO"
sweep() {
	curl -s -m 20 -o /dev/null -X DELETE "$B/api/upload"
	for id in $ZZT; do curl -s -m 20 -o /dev/null -X DELETE "$B/api/images/$id"; done
	# its folders, with the images in them
	for id in floppy/ZZTDIR floppy/ZZTDIR2 hdd/ZZTDIR hdd/ZZTDIR2 cdrom/ZZTDIR; do
		curl -s -m 20 -o /dev/null -X DELETE "$B/api/folders/$id?recursive=1"
	done
}
skipped=

curl -s -m 10 -o /dev/null "$B/api/state" || { echo "no answer from $B"; exit 2; }
# what is in A: and B: now, to put back at the end
drive_image() { curl -s -m 10 "$B/api/state" | grep -o "\"$1\":{\"image\":[^,]*" | sed 's/.*"image"://'; }
was_a=$(drive_image a); was_b=$(drive_image b); was_e=$(drive_image e)
# the settings as they are now, as a body for POST /api/settings
settings_now() { curl -s -m 10 "$B/api/settings" | tr '{' '\n' | sed -En 's/^"key":"([a-z_]*)".*"type":"[a-z]*","value":("[^"]*"|[0-9]*),.*/"\1":\2/p' | paste -sd, -; }
was_settings="{$(settings_now)}"
# (all four, or none: half of them put back would look like a restore)
case "$was_settings" in
*scale*filter*gfx_fps*volume*) ;;
*) echo "the board's settings could not be read ($was_settings): they will not be put back"; was_settings="{}" ;;
esac
restore() {
	# (also after Ctrl-C or a failure half-way; an image still being made
	# cannot be deleted and stays: the next run sweeps it)
	# (the drives first: an image of the test that is in one cannot be swept)
	[ -n "$was_b" ] && curl -s -m 20 -o /dev/null -X PUT -d "{\"image\":$was_b}" "$B/api/drive/b"
	[ -n "$was_e" ] && curl -s -m 20 -o /dev/null -X PUT -d "{\"image\":$was_e}" "$B/api/drive/e"
	[ -n "$was_a" ] && curl -s -m 20 -o /dev/null -X PUT -d "{\"image\":$was_a}" "$B/api/drive/a"
	if [ "$was_settings" != "{}" ]; then
		[ "$(curl -s -m 20 -o /dev/null -w '%{http_code}' -X POST -d "$was_settings" "$B/api/settings")" = 200 ] ||
			echo "THE SETTINGS WERE NOT PUT BACK: they were $was_settings"
	fi
	sweep
	rm -rf "$tmp"
}
trap restore EXIT
trap 'exit 130' INT TERM
sweep       # what an earlier run that was stopped left behind
t 200 PUT /api/drive/b -d '{"image":null}'
t 200 PUT /api/drive/a -d '{"image":"builtin/FREEDOS.IMG"}'
t 200 GET /api/state; has '"drives"'; has '"net"'
has '"a":{[^}]*"kind":"floppy"'; has '"c":{[^}]*"kind":"hd"'; has '"e":{[^}]*"kind":"cd"'
sd=0; grep -q '"present":true' "$tmp/body" && sd=1
cp "$tmp/body" "$tmp/state"
t 200 GET /; t 200 GET /app.js; t 200 GET /app.css
t 404 GET /nothing-here
# the clock: the time is taken unless the board has network time, the offset always
has '"clock":{"local":"[0-9T:-]*","source":"[a-z]*","utc_offset":-*[0-9]*}'
was_offset=$(grep -o '"utc_offset":-*[0-9]*' "$tmp/body" | cut -d: -f2)
t 200 POST /api/time -d '{"local":"'"$(date +%Y-%m-%dT%H:%M:%S)"'"}'
t 200 POST /api/time -d '{"utc_offset":345}'
t 200 GET /api/state; has '"utc_offset":345'; has '"source":"[bs][a-z]*"'
t 200 POST /api/time -d '{"local":"'"$(date +%Y-%m-%dT%H:%M:%S)"'","utc_offset":'"${was_offset:-0}"'}'
t 200 GET /api/state; has '"utc_offset":'"${was_offset:-0}"'[,}]'
t 400 POST /api/time -d '{}'
t 400 POST /api/time -d '{"local":"soon"}'
t 400 POST /api/time -d '{"local":"1999-01-01T00:00:00"}'
t 400 POST /api/time -d '{"utc_offset":900}'
t 400 POST /api/time -d '{"utc_offset":"60"}'

# settings: in force at once, stored, refused when the value is none of the
# setting's (the picture is never stretched: there is no such size)
t 200 GET /api/settings; has '"key":"scale"'; has '"key":"filter"'; has '"key":"gfx_fps"'; has '"key":"volume"'; has '"key":"panel"'; has '"picture":"'
t 200 POST /api/settings -d '{"scale":"4:3","filter":"sharp","gfx_fps":20,"volume":35}'
has '"value":"4:3"'; has '"value":"sharp"'; has '"value":20'; has '"value":35'
sleep 1     # (the display task takes the view up at its next refresh)
t 200 GET /api/settings; has 'shown 960x720'
t 200 POST /api/settings -d '{"scale":"square","panel":"off"}'; has '"value":"square"'; has '"value":35'; has '"value":"off"'
sleep 1
t 200 GET /api/settings
shown=$(sed -n 's/.*"picture":"\([0-9]*\)x\([0-9]*\) shown \([0-9]*\)x\([0-9]*\)".*/\1 \2 \3 \4/p' "$tmp/body")
# the same shape as the PC's picture (to the four pixels the width is rounded
# to), and all of the height or of the width
set -- $shown
if [ $# = 4 ]; then
	[ $(( $3 * $2 - $1 * $4 )) -ge $(( -4 * $2 )) ] && [ $(( $3 * $2 - $1 * $4 )) -le $(( $1 )) ] ||
		bad "square pixels: $1x$2 shown $3x$4 is another shape"
	[ "$4" = 720 ] || [ "$3" -ge 1276 ] || bad "square pixels: $3x$4 fills neither the height nor the width"
else
	bad "no picture size in $(head -c 300 "$tmp/body")"
fi
# the drive panel on: the picture leaves it 88 columns, so the width stops at 1192
t 200 POST /api/settings -d '{"panel":"on"}'; has '"key":"panel"[^}]*"value":"on"'
sleep 1
t 200 GET /api/settings
set -- $(sed -n 's/.*"picture":"\([0-9]*\)x\([0-9]*\) shown \([0-9]*\)x\([0-9]*\)".*/\1 \2 \3 \4/p' "$tmp/body")
if [ $# = 4 ]; then
	[ $(( $3 * $2 - $1 * $4 )) -ge $(( -4 * $2 )) ] && [ $(( $3 * $2 - $1 * $4 )) -le $(( $1 )) ] ||
		bad "square pixels beside the drive panel: $1x$2 shown $3x$4 is another shape"
	[ "$3" -le 1192 ] && { [ "$4" = 720 ] || [ "$3" -ge 1188 ]; } ||
		bad "square pixels beside the drive panel: $3x$4 is not as big as fits in 1192x720"
	# (in DOS's text mode the panel shows in the size: 1280x711 without it)
	[ "$1x$2" != 720x400 ] || [ "$3x$4" = 1192x662 ] || bad "720x400 text beside the drive panel is $3x$4, not 1192x662"
else
	bad "no picture size in $(head -c 300 "$tmp/body")"
fi
t 400 POST /api/settings -d '{"panel":"dim"}'
t 400 POST /api/settings -d '{"panel":1}'
t 400 POST /api/settings -d '{"scale":"stretch"}'
t 400 POST /api/settings -d '{"volume":101}'
t 400 POST /api/settings -d '{"volume":"80"}'
t 400 POST /api/settings -d '{"gfx_fps":0}'
t 400 POST /api/settings -d '{"nothing":1}'
t 400 POST /api/settings -d '{"volume":50.5}'            # whole numbers only
t 400 POST /api/settings -d '{"gfx_fps":1e1}'
t 400 POST /api/settings -d '{"volume":-1}'
t 400 POST /api/settings -d '{"gfx_fps":31}'
t 400 POST /api/settings -d '{"scale":1}'
t 400 POST /api/settings -d '{"scale":null}'
# one bad value, the last looked at: the good ones before it are not taken
t 400 POST /api/settings -d '{"scale":"4:3","volume":101}'; has 'Not a value for volume'
t 400 POST /api/settings -d '{"scale":"4:3","volume":true}'
t 200 GET /api/settings; has '"key":"scale"[^}]*"value":"square"'; has '"key":"volume"[^}]*"value":35,'
t 200 POST /api/settings/defaults; has '"value":"1x"'; has '"value":"smooth"'; has '"value":10'; has '"value":80'; has '"key":"panel"[^}]*"value":"on"'
sleep 1
t 200 GET /api/settings
case $(cat "$tmp/body") in *'"picture":"'"${1}x${2} shown ${1}x${2}"'"'*) pass=$((pass + 1)) ;; *) bad "actual size: not ${1}x${2} shown as it is" ;; esac
# back to what the user had
t 200 POST /api/settings -d "$was_settings"
[ "{$(settings_now)}" = "$was_settings" ] && pass=$((pass + 1)) || bad "the settings are not back as they were ($was_settings)"

# built-in images: read-only, and locked while in a drive
t 409 GET '/api/fs/builtin/FREEDOS.IMG?path=/'
t 409 GET /api/images/builtin/FREEDOS.IMG
t 200 PUT /api/drive/a -d '{"image":null}'
t 200 GET '/api/fs/builtin/FREEDOS.IMG?path=/'; has KERNEL.SYS; has '"readonly":true'
t 404 GET '/api/fs/builtin/FREEDOS.IMG?path=/NOPE'
t 200 GET '/api/file/builtin/FREEDOS.IMG?path=/KERNEL.SYS'
mcopy -n -i storage_root/freedos.img ::KERNEL.SYS "$tmp/k" || bad "mcopy could not read storage_root/freedos.img"
cmp -s "$tmp/k" "$tmp/body" || bad "KERNEL.SYS differs"
t 200 GET /api/images/builtin/FREEDOS.IMG
cmp -s storage_root/freedos.img "$tmp/body" || { fail=$((fail + 1)); echo "FAIL: freedos.img differs"; }
t 400 PUT '/api/file/builtin/FREEDOS.IMG?path=/X.TXT' -d x
t 400 DELETE '/api/file/builtin/FREEDOS.IMG?path=/FDAUTO.BAT'
t 400 DELETE /api/images/builtin/FREEDOS.IMG
t 400 PUT /api/drive/c -d '{"image":"builtin/FREEDOS.IMG"}'
t 400 PUT /api/drive/a -d '{"image":"builtin/HD.IMG"}'
t 404 PUT /api/drive/a -d '{"image":"floppy/NOSUCH.IMG"}'
t 404 GET /api/images/floppy/NOSUCH.IMG
# names and paths that must not get through
t 400 GET '/api/fs/builtin/FREEDOS.IMG?path=/..'
t 400 GET '/api/fs/builtin/FREEDOS.IMG?path=/0:/'
t 400 GET /api/images/builtin/TINY386.INI
t 400 GET /api/images/sdcard/X.IMG
t 400 GET '/api/images/floppy/..%2FHDD%2FX.IMG'
t 400 GET /api/images/floppy/UPLOAD.TMP
t 400 PUT /api/images/floppy/ZZTTOOLONG.IMG -d x
t 400 PUT /api/images/floppy/ZZT.IMGX -d x
t 400 POST /api/images -d '{"name":"ZZT.IMG","size_mb":32,"kind":"msdos"}'
t 400 POST /api/images -d '{"name":"ZZT.IMG","size_mb":"32","kind":"empty"}'
t 400 POST /api/images -d '{"name":"zzt.img","size_mb":32,"kind":"empty"}'
t 200 PUT /api/drive/a -d '{"image":"builtin/FREEDOS.IMG"}'
# one image, one drive
t 409 PUT /api/drive/b -d '{"image":"builtin/FREEDOS.IMG"}'

# Formatting the card: never asked for in earnest here.  A body without the
# word is refused whatever the card; the real request is sent only when there
# is no card at all.  (That a readable card answers 409 is not tested: the
# test would have to stake the card on the check it is testing.)
t 400 POST /api/sd/format -d '{"confirm":"yes"}'
t 400 POST /api/sd/format
# a file system that is not on offer is refused before anything else (sent
# only to a firmware that knows the field, and not with an unreadable card)
if grep -q '"max_image"' "$tmp/state" && ! grep -q '"state":"unreadable"' "$tmp/state"; then
	t 400 POST /api/sd/format -d '{"confirm":"erase","fs":"ntfs"}'
fi
if grep -q '"state":"none"' "$tmp/state"; then
	t 400 POST /api/sd/format -d '{"confirm":"erase"}'
elif grep -q '"state":"unreadable"' "$tmp/state"; then
	echo "the SD card is unreadable: format it from the page or the menu (not done by this test)"
fi

if [ $sd = 0 ]; then
	t 400 PUT /api/images/floppy/ZZT.IMG --data-binary @storage_root/freedos.img
	t 400 POST /api/images -d '{"name":"ZZT.IMG","size_mb":32,"kind":"empty"}'
	skipped="$skipped; upload, create and write (no SD card in the board)"
else
	# floppy: upload (timed), refuse a second one, attach, 409s, download, delete
	t 400 PUT /api/images/floppy/ZZTBAD.IMG -d 'not a floppy size'
	t 400 PUT /api/images/floppy/lower.img --data-binary @storage_root/freedos.img
	# only *.IMG is listed, so nothing else is taken
	t 400 PUT /api/images/floppy/ZZT.IMA --data-binary @storage_root/freedos.img
	t 400 POST /api/images -d '{"name":"ZZTNOEXT","size_mb":32,"kind":"empty"}'
	s=$(date +%s)
	t 200 PUT /api/images/floppy/ZZT.IMG --data-binary @storage_root/freedos.img
	echo "floppy upload: 1.44 MB in $(( $(date +%s) - s )) s"
	t 409 PUT /api/images/floppy/ZZT.IMG --data-binary @storage_root/freedos.img; has '"code":"exists"'
	t 200 PUT '/api/images/floppy/ZZT.IMG?overwrite=1' --data-binary @storage_root/freedos.img
	t 200 GET /api/images/floppy/ZZT.IMG
	cmp -s storage_root/freedos.img "$tmp/body" || { fail=$((fail + 1)); echo "FAIL: uploaded floppy differs"; }
	t 200 POST '/api/mkdir/floppy/ZZT.IMG?path=/NEWDIR'
	t 400 POST '/api/mkdir/floppy/ZZT.IMG?path=/lower'
	t 400 POST '/api/mkdir/floppy/ZZT.IMG?path=/A.B.C'
	t 200 PUT '/api/file/floppy/ZZT.IMG?path=/NEWDIR/HELLO.TXT' -d 'first version'
	t 200 PUT '/api/file/floppy/ZZT.IMG?path=/NEWDIR/HELLO.TXT' -d 'hello from webapi-test'
	t 200 GET '/api/file/floppy/ZZT.IMG?path=/NEWDIR/HELLO.TXT'; has 'hello from webapi-test'
	# a broken upload over a file leaves the file as it was, and no other file
	printf 'half' | curl -s -m 5 -o /dev/null -X PUT -H 'Content-Length: 5000' --data-binary @- \
		"$B/api/file/floppy/ZZT.IMG?path=/NEWDIR/HELLO.TXT"
	sleep 3
	t 200 GET '/api/file/floppy/ZZT.IMG?path=/NEWDIR/HELLO.TXT'; has 'hello from webapi-test'
	t 200 GET '/api/fs/floppy/ZZT.IMG?path=/NEWDIR'
	[ "$(grep -o '"name"' "$tmp/body" | wc -l | tr -d ' ')" = 1 ] || bad "the broken file upload left something: $(cat "$tmp/body")"
	t 409 DELETE '/api/file/floppy/ZZT.IMG?path=/NEWDIR'
	t 200 DELETE '/api/file/floppy/ZZT.IMG?path=/NEWDIR&recursive=1'
	t 200 PUT /api/drive/b -d '{"image":"floppy/ZZT.IMG"}'
	t 409 PUT /api/drive/a -d '{"image":"floppy/ZZT.IMG"}'
	t 409 DELETE /api/images/floppy/ZZT.IMG
	# (only "the name exists" carries the code a page offers to replace on)
	grep -q '"code"' "$tmp/body" && bad "a 409 for an image in a drive carries a code"
	t 409 GET '/api/fs/floppy/ZZT.IMG?path=/'
	t 409 PUT '/api/images/floppy/ZZT.IMG?overwrite=1' --data-binary @storage_root/freedos.img
	t 200 PUT /api/drive/b -d '{"image":null}'
	# a broken upload leaves nothing behind: no image, and the card's space is
	# back (the data goes to UPLOAD.TMP first); the next upload works
	free0=$(sd_free)
	head -c 700000 storage_root/freedos.img | curl -s -m 20 -o /dev/null -X PUT \
		-H 'Content-Length: 1474560' --data-binary @- "$B/api/images/floppy/ZZTCUT.IMG"
	sleep 12
	t 404 GET /api/images/floppy/ZZTCUT.IMG
	free1=$(sd_free)
	[ -n "$free0" ] && [ "$free0" = "$free1" ] || bad "broken upload: the card had $free0 bytes free, now $free1"
	t 200 PUT /api/images/floppy/ZZTCUT.IMG --data-binary @storage_root/freedos.img
	t 200 DELETE /api/images/floppy/ZZTCUT.IMG
	# a broken upload over an image leaves the image as it was
	head -c 700000 storage_root/freedos.img | curl -s -m 20 -o /dev/null -X PUT \
		-H 'Content-Length: 1474560' --data-binary @- "$B/api/images/floppy/ZZT.IMG?overwrite=1"
	sleep 12
	t 200 GET /api/images/floppy/ZZT.IMG
	[ "$(wc -c < "$tmp/body" | tr -d ' ')" = 1474560 ] || bad "the image a broken upload was to replace is damaged"
	t 200 DELETE /api/images/floppy/ZZT.IMG

	# an image in parts: three pieces of the boot floppy, one after the other
	head -c 500000 storage_root/freedos.img > "$tmp/p0"
	tail -c +500001 storage_root/freedos.img | head -c 500000 > "$tmp/p1"
	tail -c +1000001 storage_root/freedos.img > "$tmp/p2"
	free0=$(sd_free)
	t 200 PUT '/api/images/floppy/ZZTP.IMG?offset=0&total=1474560' --data-binary @"$tmp/p0"; has '"received":500000'
	t 404 GET /api/images/floppy/ZZTP.IMG
	# a part that does not continue it, and one for another size, are refused
	t 409 PUT '/api/images/floppy/ZZTP.IMG?offset=1000000&total=1474560' --data-binary @"$tmp/p2"
	t 409 PUT '/api/images/floppy/ZZTP.IMG?offset=500000&total=2949120' --data-binary @"$tmp/p1"
	t 400 PUT '/api/images/floppy/ZZTP.IMG?offset=1400000&total=1474560' --data-binary @"$tmp/p1"
	# offset and total go together (a part alone must not become an image)
	t 400 PUT '/api/images/floppy/ZZTP.IMG?offset=500000' --data-binary @"$tmp/p1"
	t 400 PUT '/api/images/floppy/ZZTP.IMG?total=1474560' --data-binary @"$tmp/p1"
	t 200 PUT '/api/images/floppy/ZZTP.IMG?offset=500000&total=1474560' --data-binary @"$tmp/p1"; has '"received":1000000'
	t 200 PUT '/api/images/floppy/ZZTP.IMG?offset=1000000&total=1474560' --data-binary @"$tmp/p2"
	t 200 GET /api/images/floppy/ZZTP.IMG
	cmp -s storage_root/freedos.img "$tmp/body" || bad "the floppy uploaded in parts differs"
	# over an image that is there: every part says overwrite
	t 409 PUT '/api/images/floppy/ZZTP.IMG?offset=0&total=1474560' --data-binary @"$tmp/p0"
	t 200 PUT '/api/images/floppy/ZZTP.IMG?offset=0&total=1474560&overwrite=1' --data-binary @"$tmp/p0"
	# given up: what arrived is deleted, and its next part has nothing to continue
	t 200 DELETE /api/upload
	t 409 PUT '/api/images/floppy/ZZTP.IMG?offset=500000&total=1474560&overwrite=1' --data-binary @"$tmp/p1"
	t 200 DELETE /api/upload
	t 200 GET /api/images/floppy/ZZTP.IMG
	cmp -s storage_root/freedos.img "$tmp/body" || bad "the image an upload in parts was to replace is damaged"
	t 200 DELETE /api/images/floppy/ZZTP.IMG
	# a part cut half-way ends the upload: its next part has nothing to
	# continue, and what arrived is gone (the space check below)
	t 200 PUT '/api/images/floppy/ZZTP.IMG?offset=0&total=1474560' --data-binary @"$tmp/p0"
	head -c 200000 "$tmp/p1" | curl -s -m 20 -o /dev/null -X PUT -H 'Content-Length: 500000' \
		--data-binary @- "$B/api/images/floppy/ZZTP.IMG?offset=500000&total=1474560"
	sleep 12
	t 409 PUT '/api/images/floppy/ZZTP.IMG?offset=500000&total=1474560' --data-binary @"$tmp/p1"
	t 404 GET /api/images/floppy/ZZTP.IMG
	free1=$(sd_free)
	[ -n "$free0" ] && [ "$free0" = "$free1" ] || bad "uploads in parts: the card had $free0 bytes free, now $free1"

	# folders of images: make, upload into, move, rename, the refusals, delete
	if grep -q '"folder_depth"' "$tmp/state"; then
		t 200 POST /api/folders -d '{"path":"floppy/ZZTDIR"}'
		t 409 POST /api/folders -d '{"path":"floppy/ZZTDIR"}'; has '"code":"exists"'
		t 400 POST /api/folders -d '{"path":"floppy/zztlower"}'
		t 400 POST /api/folders -d '{"path":"floppy/ZZT.DIR"}'
		t 400 POST /api/folders -d '{"path":"floppy/ZZTTOOLONG"}'
		t 400 POST /api/folders -d '{"path":"floppy/../ZZTDIR"}'
		t 400 POST /api/folders -d '{"path":"builtin/ZZTDIR"}'
		t 404 POST /api/folders -d '{"path":"floppy/ZZTNONE/A"}'
		t 200 POST /api/folders -d '{"path":"floppy/ZZTDIR/A"}'
		t 200 POST /api/folders -d '{"path":"floppy/ZZTDIR/A/B"}'
		t 200 POST /api/folders -d '{"path":"floppy/ZZTDIR/A/B/C"}'
		t 400 POST /api/folders -d '{"path":"floppy/ZZTDIR/A/B/C/D"}'
		t 200 GET /api/state; has '"floppy/ZZTDIR/A/B/C"'
		# an image into a folder, and one into a folder that is not there
		t 404 PUT /api/images/floppy/ZZTNONE/ZZT.IMG --data-binary @storage_root/freedos.img
		t 200 PUT /api/images/floppy/ZZTDIR/A/ZZT.IMG --data-binary @storage_root/freedos.img
		t 200 GET /api/state; has '"id":"floppy/ZZTDIR/A/ZZT.IMG","name":"ZZT.IMG","folder":"floppy/ZZTDIR/A"'
		t 200 GET /api/images/floppy/ZZTDIR/A/ZZT.IMG
		cmp -s storage_root/freedos.img "$tmp/body" || bad "the floppy uploaded into a folder differs"
		t 200 GET '/api/fs/floppy/ZZTDIR/A/ZZT.IMG?path=/'; has KERNEL.SYS
		# replaced where it is (the old one steps aside to the top folder meanwhile)
		t 409 PUT /api/images/floppy/ZZTDIR/A/ZZT.IMG --data-binary @storage_root/freedos.img; has '"code":"exists"'
		t 200 PUT '/api/images/floppy/ZZTDIR/A/ZZT.IMG?overwrite=1' --data-binary @storage_root/freedos.img
		t 200 GET /api/images/floppy/ZZTDIR/A/ZZT.IMG
		cmp -s storage_root/freedos.img "$tmp/body" || bad "the floppy replaced in a folder differs"
		t 400 DELETE /api/folders/builtin
		# files inside it: rename and move
		t 200 POST '/api/mkdir/floppy/ZZTDIR/A/ZZT.IMG?path=/NEWDIR'
		t 200 PUT '/api/file/floppy/ZZTDIR/A/ZZT.IMG?path=/HELLO.TXT' -d 'moved along'
		t 200 POST '/api/rename/floppy/ZZTDIR/A/ZZT.IMG?path=/HELLO.TXT&to=/NEWDIR/HI.TXT'
		t 200 GET '/api/file/floppy/ZZTDIR/A/ZZT.IMG?path=/NEWDIR/HI.TXT'; has 'moved along'
		t 404 GET '/api/file/floppy/ZZTDIR/A/ZZT.IMG?path=/HELLO.TXT'
		t 409 POST '/api/rename/floppy/ZZTDIR/A/ZZT.IMG?path=/NEWDIR/HI.TXT&to=/KERNEL.SYS'; has '"code":"exists"'
		t 400 POST '/api/rename/floppy/ZZTDIR/A/ZZT.IMG?path=/NEWDIR&to=/NEWDIR/SUB'
		t 400 POST '/api/rename/floppy/ZZTDIR/A/ZZT.IMG?path=/NEWDIR/HI.TXT&to=/NEWDIR/lower.txt'
		t 404 POST '/api/rename/floppy/ZZTDIR/A/ZZT.IMG?path=/NOPE.TXT&to=/X.TXT'
		t 404 POST '/api/rename/floppy/ZZTDIR/A/ZZT.IMG?path=/NEWDIR/HI.TXT&to=/NOPE/HI.TXT'
		t 200 POST '/api/rename/floppy/ZZTDIR/A/ZZT.IMG?path=/NEWDIR&to=/OLDDIR'
		t 200 GET '/api/file/floppy/ZZTDIR/A/ZZT.IMG?path=/OLDDIR/HI.TXT'; has 'moved along'
		# the image: renamed, moved, and the moves that are refused
		t 200 POST /api/move -d '{"from":"floppy/ZZTDIR/A/ZZT.IMG","to":"floppy/ZZTM.IMG"}'
		t 404 GET /api/images/floppy/ZZTDIR/A/ZZT.IMG
		t 200 POST /api/move -d '{"from":"floppy/ZZTM.IMG","to":"floppy/ZZTDIR/A/B/ZZT.IMG"}'
		t 200 GET '/api/file/floppy/ZZTDIR/A/B/ZZT.IMG?path=/OLDDIR/HI.TXT'; has 'moved along'
		t 404 POST /api/move -d '{"from":"floppy/ZZTM.IMG","to":"floppy/ZZTX.IMG"}'
		t 404 POST /api/move -d '{"from":"floppy/ZZTDIR/A/B/ZZT.IMG","to":"floppy/ZZTNONE/ZZT.IMG"}'
		t 400 POST /api/move -d '{"from":"floppy/ZZTDIR/A/B/ZZT.IMG","to":"hdd/ZZT.IMG"}'
		t 400 POST /api/move -d '{"from":"floppy/ZZTDIR/A/B/ZZT.IMG","to":"floppy/ZZT.TXT"}'
		t 400 POST /api/move -d '{"from":"builtin/FREEDOS.IMG","to":"floppy/ZZT.IMG"}'
		t 400 POST /api/move -d '{"from":"floppy/ZZTDIR","to":"floppy/ZZTDIR/A/ZZTDIR"}'
		t 400 POST /api/move -d '{"from":"floppy/ZZTDIR","to":"hdd/ZZTDIR"}'
		t 400 POST /api/move -d '{"from":"floppy","to":"floppy/ZZTDIR/F"}'
		# in a drive: the image and the folders above it stay where they are
		t 200 PUT /api/drive/b -d '{"image":"floppy/ZZTDIR/A/B/ZZT.IMG"}'
		t 200 GET /api/state; has '"b":{"image":"floppy/ZZTDIR/A/B/ZZT.IMG","path":"/sdcard/FLOPPY/ZZTDIR/A/B/ZZT.IMG"'
		t 409 POST /api/move -d '{"from":"floppy/ZZTDIR/A/B/ZZT.IMG","to":"floppy/ZZTM.IMG"}'
		t 409 POST /api/move -d '{"from":"floppy/ZZTDIR","to":"floppy/ZZTDIR2"}'
		t 409 DELETE '/api/folders/floppy/ZZTDIR?recursive=1'
		t 200 PUT /api/drive/b -d '{"image":null}'
		# a folder with all that is in it; four deep and no deeper
		t 200 POST /api/folders -d '{"path":"floppy/ZZTDIR2"}'
		t 200 POST /api/folders -d '{"path":"floppy/ZZTDIR2/X"}'
		t 400 POST /api/move -d '{"from":"floppy/ZZTDIR/A","to":"floppy/ZZTDIR2/X/A"}'
		t 404 POST /api/move -d '{"from":"floppy/ZZTDIR/A","to":"floppy/ZZTNONE/A"}'
		t 409 POST /api/move -d '{"from":"floppy/ZZTDIR/A","to":"floppy/ZZTDIR2"}'; has '"code":"exists"'
		t 400 POST /api/move -d '{"from":"floppy/ZZTDIR","to":"floppy/ZZTDIR2/ZZTDIR"}'
		t 200 POST /api/move -d '{"from":"floppy/ZZTDIR/A","to":"floppy/ZZTDIR2/A"}'
		t 200 GET /api/state; has '"id":"floppy/ZZTDIR2/A/B/ZZT.IMG"'; has '"floppy/ZZTDIR2/A/B/C"'
		t 200 GET /api/images/floppy/ZZTDIR2/A/B/ZZT.IMG
		[ "$(wc -c < "$tmp/body" | tr -d ' ')" = 1474560 ] || bad "the image in a moved folder is not whole"
		# delete: empty ones without more, the rest only with recursive
		t 200 DELETE /api/folders/floppy/ZZTDIR
		t 404 DELETE /api/folders/floppy/ZZTDIR
		t 400 DELETE /api/folders/floppy
		t 409 DELETE /api/folders/floppy/ZZTDIR2
		t 200 DELETE '/api/folders/floppy/ZZTDIR2?recursive=1'
		t 200 GET /api/state
		grep -q ZZTDIR "$tmp/body" && bad "folders or images of the test are still listed"
		# a hard disk image made in a folder
		t 200 POST /api/folders -d '{"path":"hdd/ZZTDIR"}'
		t 404 POST /api/images -d '{"name":"ZZTE.IMG","size_mb":32,"kind":"empty","folder":"hdd/ZZTNONE"}'
		t 400 POST /api/images -d '{"name":"ZZTE.IMG","size_mb":32,"kind":"empty","folder":"floppy"}'
		t 202 POST /api/images -d '{"name":"ZZTE.IMG","size_mb":32,"kind":"freedos","folder":"hdd/ZZTDIR"}'
		# (busy while it is made: so is its folder)
		t 409 POST /api/move -d '{"from":"hdd/ZZTDIR","to":"hdd/ZZTDIR2"}'; has busy
		wait_job ZZTE.IMG || bad "create in a folder: $(grep -o '"job":.*' "$tmp/state" | head -c 300)"
		t 200 GET '/api/fs/hdd/ZZTDIR/ZZTE.IMG?path=/'; has KERNEL.SYS
		t 200 DELETE '/api/folders/hdd/ZZTDIR?recursive=1'
		t 404 GET /api/images/hdd/ZZTDIR/ZZTE.IMG
	else
		skipped="$skipped; folders (this firmware has none)"
	fi

	# hard disk images: bootable and empty
	t 400 POST /api/images -d '{"name":"ZZT.IMG","size_mb":33,"kind":"empty"}'
	s=$(date +%s)
	t 202 POST /api/images -d '{"name":"ZZTF.IMG","size_mb":32,"kind":"freedos"}'
	# one job at a time, and while it is being made the image is nobody else's
	# (asked at once: the job takes a few seconds)
	t 409 POST /api/images -d '{"name":"ZZTE.IMG","size_mb":32,"kind":"empty"}'
	t 409 DELETE /api/images/hdd/ZZTF.IMG
	t 409 PUT /api/drive/d -d '{"image":"hdd/ZZTF.IMG"}'
	wait_job ZZTF.IMG || { fail=$((fail + 1)); echo "FAIL: create freedos: $(grep -o '"job":.*' "$tmp/state" | head -c 300)"; }
	echo "bootable 32 MB image: $(( $(date +%s) - s )) s"
	t 202 POST /api/images -d '{"name":"ZZTE.IMG","size_mb":32,"kind":"empty"}'
	sleep 1
	wait_job ZZTE.IMG || { fail=$((fail + 1)); echo "FAIL: create empty: $(grep -o '"job":.*' "$tmp/state" | head -c 300)"; }
	t 409 POST /api/images -d '{"name":"ZZTE.IMG","size_mb":32,"kind":"empty"}'; has '"code":"exists"'
	t 200 GET '/api/fs/hdd/ZZTE.IMG?path=/'; has '"entries":\[\]'
	t 200 PUT '/api/file/hdd/ZZTE.IMG?path=/A.TXT' -d abc
	t 200 GET '/api/fs/hdd/ZZTF.IMG?path=/'; has KERNEL.SYS; has FDAUTO.BAT
	t 200 GET /api/images/hdd/ZZTE.IMG
	fsck_part "$tmp/body" "the empty image made on the board"
	[ "$(mtype -i "$tmp/body@@32256" ::A.TXT 2> /dev/null)" = abc ] || bad "A.TXT written into the new image reads back differently"
	t 200 GET /api/images/hdd/ZZTF.IMG
	fsck_part "$tmp/body" "the bootable image made on the board"
	# its boot sector: FreeDOS's code around the image's own BPB
	dd if="$tmp/body" bs=1 skip=$((63 * 512 + 62)) count=450 2> /dev/null > "$tmp/bs.img"
	dd if=storage_root/fat16bs.bin bs=1 skip=62 count=450 2> /dev/null > "$tmp/bs.ref"
	cmp -s "$tmp/bs.img" "$tmp/bs.ref" || bad "the bootable image's boot sector is not FreeDOS's"
	[ "$(mtype -i "$tmp/body@@32256" ::FDAUTO.BAT 2> /dev/null | head -1 | tr -d '\r')" = "@echo off" ] || bad "FDAUTO.BAT on the bootable image"
	# the CD-ROM driver and its redirector came along
	mtype -i "$tmp/body@@32256" ::FDAUTO.BAT 2> /dev/null | grep -q 'SHSUCDX.COM /D:?ESPCD001' || bad "no SHSUCDX in FDAUTO.BAT on the bootable image"
	mtype -i "$tmp/body@@32256" ::FDCONFIG.SYS 2> /dev/null | grep -q 'UDVD2.SYS /D:ESPCD001' || bad "no UDVD2 in FDCONFIG.SYS on the bootable image"
	mdir -i "$tmp/body@@32256" ::FREEDOS/BIN/UDVD2.SYS ::FREEDOS/BIN/SHSUCDX.COM > /dev/null 2>&1 || bad "UDVD2.SYS or SHSUCDX.COM is not on the bootable image"
	t 200 DELETE /api/images/hdd/ZZTE.IMG
	t 200 DELETE /api/images/hdd/ZZTF.IMG

	# CD images: *.ISO under cdrom, whole 2048-byte sectors, in and out of the
	# CD-ROM drive while the PC runs, no looking inside
	t 200 PUT /api/drive/e -d '{"image":null}'
	dd if=/dev/urandom of="$tmp/cd.iso" bs=2048 count=40 2> /dev/null
	t 400 PUT /api/images/cdrom/ZZT.IMG --data-binary @"$tmp/cd.iso"
	t 400 PUT /api/images/hdd/ZZT.ISO --data-binary @"$tmp/cd.iso"
	t 400 PUT /api/images/cdrom/ZZT.ISO --data-binary @storage_root/fat16bs.bin; has 'CD image'
	t 400 PUT /api/images/cdrom/ZZT.ISO -H 'Content-Length: 83000' --data-binary @"$tmp/cd.iso"
	t 200 PUT /api/images/cdrom/ZZT.ISO --data-binary @"$tmp/cd.iso"
	t 409 PUT /api/images/cdrom/ZZT.ISO --data-binary @"$tmp/cd.iso"; has '"code":"exists"'
	t 200 GET /api/state; has '"id":"cdrom/ZZT.ISO","name":"ZZT.ISO","folder":"cdrom","dir":"cdrom","kind":"cd","size":81920'
	t 200 GET /api/images/cdrom/ZZT.ISO
	cmp -s "$tmp/body" "$tmp/cd.iso" || bad "the CD image downloaded differs from the one uploaded"
	t 400 GET '/api/fs/cdrom/ZZT.ISO?path=/'; has 'cannot be looked into'
	t 400 PUT '/api/file/cdrom/ZZT.ISO?path=/A.TXT' -d abc
	t 400 PUT /api/drive/b -d '{"image":"cdrom/ZZT.ISO"}'
	t 400 PUT /api/drive/d -d '{"image":"cdrom/ZZT.ISO"}'
	t 400 PUT /api/drive/e -d '{"image":"builtin/FREEDOS.IMG"}'
	t 404 PUT /api/drive/e -d '{"image":"cdrom/ZZTNONE.ISO"}'
	t 200 PUT /api/drive/e -d '{"image":"cdrom/ZZT.ISO"}'
	t 200 GET /api/state; has '"e":{"image":"cdrom/ZZT.ISO"'; has '"id":"cdrom/ZZT.ISO"[^}]*"in_use":"e"'
	t 409 DELETE /api/images/cdrom/ZZT.ISO
	t 409 GET /api/images/cdrom/ZZT.ISO
	t 409 POST /api/move -d '{"from":"cdrom/ZZT.ISO","to":"cdrom/ZZTR.ISO"}'
	t 400 GET '/api/fs/cdrom/ZZT.ISO?path=/'
	t 200 PUT /api/drive/e -d '{"image":null}'
	t 200 GET /api/state; has '"e":{"image":null'
	t 200 POST /api/folders -d '{"path":"cdrom/ZZTDIR"}'
	t 400 POST /api/move -d '{"from":"cdrom/ZZT.ISO","to":"hdd/ZZT.ISO"}'
	t 400 POST /api/move -d '{"from":"cdrom/ZZT.ISO","to":"cdrom/ZZT.IMG"}'
	t 400 POST /api/move -d '{"from":"cdrom/ZZTDIR","to":"hdd/ZZTDIR"}'
	t 200 POST /api/move -d '{"from":"cdrom/ZZT.ISO","to":"cdrom/ZZTDIR/ZZTR.ISO"}'
	t 200 PUT /api/drive/e -d '{"image":"cdrom/ZZTDIR/ZZTR.ISO"}'
	t 409 DELETE '/api/folders/cdrom/ZZTDIR?recursive=1'
	t 200 PUT /api/drive/e -d '{"image":null}'
	t 400 POST /api/images -d '{"name":"ZZTE.IMG","size_mb":32,"kind":"empty","folder":"cdrom/ZZTDIR"}'
	t 200 DELETE '/api/folders/cdrom/ZZTDIR?recursive=1'
	t 404 GET /api/images/cdrom/ZZTDIR/ZZTR.ISO
	# raw dumps (BIN/CUE without the cue): 2352-byte sectors that begin with
	# the sync bytes; the drive takes them as they are, under either ending
	{ for i in $(seq 20); do printf '\000\377\377\377\377\377\377\377\377\377\377\000\000\002\000\001'; head -c 2336 /dev/zero; done; } > "$tmp/raw.bin"
	head -c 47040 /dev/urandom > "$tmp/nosync.bin"
	t 400 PUT /api/images/hdd/ZZTB.BIN --data-binary @"$tmp/raw.bin"
	t 400 PUT /api/images/cdrom/ZZTB.BIN -H 'Content-Length: 47041' --data-binary @"$tmp/raw.bin"
	t 200 PUT /api/images/cdrom/ZZTB.BIN --data-binary @"$tmp/raw.bin"
	t 200 GET /api/state; has '"id":"cdrom/ZZTB.BIN","name":"ZZTB.BIN","folder":"cdrom","dir":"cdrom","kind":"cd","size":47040'
	t 200 GET /api/images/cdrom/ZZTB.BIN
	cmp -s "$tmp/body" "$tmp/raw.bin" || bad "the raw CD image downloaded differs from the one uploaded"
	t 400 GET '/api/fs/cdrom/ZZTB.BIN?path=/'
	t 200 PUT /api/drive/e -d '{"image":"cdrom/ZZTB.BIN"}'
	t 200 PUT /api/drive/e -d '{"image":null}'
	t 200 POST /api/move -d '{"from":"cdrom/ZZTB.BIN","to":"cdrom/ZZTB.ISO"}'
	t 200 PUT /api/drive/e -d '{"image":"cdrom/ZZTB.ISO"}'
	t 200 PUT /api/drive/e -d '{"image":null}'
	t 400 POST /api/move -d '{"from":"cdrom/ZZTB.ISO","to":"cdrom/ZZTB.IMG"}'
	t 200 DELETE /api/images/cdrom/ZZTB.ISO
	# the size of a raw dump without its sync bytes: uploaded, not a disc
	t 200 PUT /api/images/cdrom/ZZTN.BIN --data-binary @"$tmp/nosync.bin"
	t 400 PUT /api/drive/e -d '{"image":"cdrom/ZZTN.BIN"}'
	t 200 DELETE /api/images/cdrom/ZZTN.BIN

	# Images of 4 GB and more: FAT32 inside, and only on an exFAT card.
	t 200 GET /api/state; has '"hd_sizes_mb":\[32,'
	free=$(sd_free)
	[ -n "$free" ] || { bad "the card's free space is not in the state"; free=0; }
	# more than one request carries: the server's own answer
	t 413 PUT /api/images/hdd/ZZTG.IMG -H 'Content-Length: 5000000000' -d x
	# no room: an upload announced as big as the free space (there must be 1 MB more)
	# (a FAT card with 4 GB free refuses that size for itself first)
	want=507; grep -q '"fs":"exfat"' "$tmp/state" || [ "$free" -lt 4294967296 ] || want=413
	t $want PUT "/api/images/hdd/ZZTG.IMG?offset=0&total=$(( free / 512 * 512 ))" -d x
	if grep -q '"fs":"exfat"' "$tmp/state"; then
		grep -q '"max_image":137438952960' "$tmp/state" || bad "max_image on exFAT is not 128 GiB less a sector"
		# past the emulated drive's last sector
		t 413 PUT '/api/images/hdd/ZZTG.IMG?offset=0&total=137438953472' -d x; has 128
		if [ "$free" -gt 4400000000 ]; then
			s=$(date +%s)
			t 202 POST /api/images -d '{"name":"ZZTG.IMG","size_mb":4096,"kind":"freedos"}'
			wait_job ZZTG.IMG || { fail=$((fail + 1)); echo "FAIL: create 4 GB: $(grep -o '"job":.*' "$tmp/state" | head -c 300)"; }
			echo "bootable 4 GB image (FAT32): $(( $(date +%s) - s )) s"
			t 200 GET /api/state; has '"id":"hdd/ZZTG.IMG"[^}]*"size":4294950912'
			t 200 GET '/api/fs/hdd/ZZTG.IMG?path=/'; has KERNEL.SYS; has FDAUTO.BAT
			t 200 PUT '/api/file/hdd/ZZTG.IMG?path=/A.TXT' -d abc
			t 200 GET '/api/file/hdd/ZZTG.IMG?path=/A.TXT'; has abc
			# Its start, looked at from outside (the download is cut after
			# 64 KB): FreeDOS's FAT32 boot sector around the volume's own
			# BPB, the copy at sector 6, FSINFO at sector 1.
			curl -s -m 60 "$B/api/images/hdd/ZZTG.IMG" 2> /dev/null | head -c 65536 > "$tmp/g.img"
			at=$(( 63 * 512 ))
			dd if="$tmp/g.img" bs=1 skip=$(( at + 90 )) count=422 2> /dev/null > "$tmp/bs.img"
			dd if=storage_root/fat32bs.bin bs=1 skip=90 count=422 2> /dev/null > "$tmp/bs.ref"
			[ -s "$tmp/bs.img" ] && cmp -s "$tmp/bs.img" "$tmp/bs.ref" || bad "the 4 GB image's boot sector is not FreeDOS's FAT32 one"
			dd if="$tmp/g.img" bs=512 skip=63 count=1 2> /dev/null > "$tmp/s0"
			dd if="$tmp/g.img" bs=512 skip=69 count=1 2> /dev/null > "$tmp/s6"
			[ -s "$tmp/s0" ] && cmp -s "$tmp/s0" "$tmp/s6" || bad "the 4 GB image's boot sector copy differs"
			[ "$(dd if="$tmp/g.img" bs=1 skip=$(( at + 82 )) count=5 2> /dev/null)" = FAT32 ] &&
				[ "$(dd if="$tmp/g.img" bs=1 skip=$(( at + 512 )) count=4 2> /dev/null)" = RRaA ] ||
				bad "the 4 GB image is not marked FAT32 or has no FSINFO sector"
			t 200 DELETE /api/images/hdd/ZZTG.IMG
		else
			skipped="$skipped; the 4 GB image (under 4.4 GB free on the card)"
		fi
	else
		grep -q '"max_image":4294966784' "$tmp/state" || bad "max_image on FAT is not 4 GiB less a sector"
		# FAT32 or FAT16: a file stops at 4 GB, and the answer says so
		t 413 POST /api/images -d '{"name":"ZZTG.IMG","size_mb":4096,"kind":"empty"}'; has exFAT
		t 413 PUT '/api/images/hdd/ZZTG.IMG?offset=0&total=4294967296' -d x
	fi
fi
t 200 POST /api/reset
echo "$pass passed, $fail failed${skipped:+; NOT RUN: ${skipped#; }}"
[ $fail = 0 ]
