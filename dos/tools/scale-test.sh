#!/bin/sh
# Checks the firmware's HDMI picture scaler on this machine: builds
# tiny386/esp/main/hdmi_scale.c with scale-host.c (what it checks is said
# there) and runs it, with the address sanitizer when the compiler has it.
# Needs cc.
#
#   dos/tools/scale-test.sh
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
	echo "scale-test: this cc has no address sanitizer: reads and writes outside the buffers are NOT checked"
	san=
fi
cc -Wall -Wextra -Werror -O2 -g $san -I"$src" -o "$tmp/scale" "$here/scale-host.c" "$src/hdmi_scale.c" -lm
"$tmp/scale"
