#!/bin/sh
# Checks the firmware's drive panel (the strip beside the picture on HDMI)
# on this machine: builds tiny386/esp/main/drivepanel.c with panel-host.c
# (what it checks is said there) and runs it, with the address sanitizer
# when the compiler has it.  Needs cc.
#
#   dos/tools/panel-test.sh            the checks
#   dos/tools/panel-test.sh OUT.ppm    also a picture of the panel
set -eu
here=$(cd "$(dirname "$0")" && pwd)
src=$here/../../tiny386/esp/main
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

san="-fsanitize=address,undefined -fno-sanitize-recover=undefined"
if ! cc $san -o "$tmp/t" -x c - 2> /dev/null <<EOT
int main(void) { return 0; }
EOT
then
	echo "panel-test: this cc has no address sanitizer: writes outside the frame are NOT checked"
	san=
fi
cc -Wall -Wextra -Werror -O2 -g $san -I"$src" -o "$tmp/panel" "$here/panel-host.c" "$src/drivepanel.c" "$src/../../vgafont.c"
"$tmp/panel" "$@"
