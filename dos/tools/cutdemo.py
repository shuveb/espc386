#!/usr/bin/env python3
"""Cut a short demo out of a Doom WAD, for a quick -timedemo run.

    cutdemo.py DOOM1.WAD DEMO3 420 SHORT.LMP

writes the first 420 game ticks of lump DEMO3 as a demo file.  Doom 1.9 demo:
13 bytes of header, 4 bytes a tick for each player in the game, then 0x80.
"""
import struct, sys

wad, lump, ticks, out = sys.argv[1], sys.argv[2].upper(), int(sys.argv[3]), sys.argv[4]
d = open(wad, 'rb').read()
magic, n, diro = struct.unpack('<4sII', d[:12])
assert magic in (b'IWAD', b'PWAD'), magic
for i in range(n):
    pos, size, name = struct.unpack('<II8s', d[diro + 16 * i: diro + 16 * i + 16])
    if name.rstrip(b'\0').decode() == lump:
        break
else:
    sys.exit(f'no lump {lump}')
demo = d[pos:pos + size]
assert demo[0] == 109, f'demo version {demo[0]}, not 1.9'
players = sum(demo[9:13])
have = (len(demo) - 13 - 1) // (4 * players)
ticks = min(ticks, have)
open(out, 'wb').write(demo[:13 + 4 * players * ticks] + b'\x80')
print(f'{lump}: {have} ticks, {players} player(s); wrote {ticks} to {out}')
