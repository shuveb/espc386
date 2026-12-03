#!/usr/bin/env python3
"""Cut a short demo out of a Doom WAD, for a quick -timedemo run.

    cutdemo.py DOOM1.WAD DEMO3 420 SHORT.LMP

writes the first 420 game ticks of lump DEMO3 as a demo file.  Doom 1.9 demo:
13 bytes of header, 4 bytes a tick for each player in the game, then 0x80.
"""
import struct, sys

if len(sys.argv) != 5:
    sys.exit(__doc__)
wad, lump, ticks, out = sys.argv[1], sys.argv[2].upper(), int(sys.argv[3]), sys.argv[4]
if ticks <= 0:
    sys.exit(f'{ticks} ticks asked for')
d = open(wad, 'rb').read()
if len(d) < 12:
    sys.exit(f'{wad}: not a WAD')
magic, n, diro = struct.unpack('<4sII', d[:12])
if magic not in (b'IWAD', b'PWAD') or diro + 16 * n > len(d):
    sys.exit(f'{wad}: not a WAD, or cut short')
for i in range(n):
    pos, size, name = struct.unpack('<II8s', d[diro + 16 * i: diro + 16 * i + 16])
    if name.split(b'\0')[0] == lump.encode():
        break
else:
    sys.exit(f'{wad}: no lump {lump}')
if pos + size > len(d):
    sys.exit(f'{wad}: lump {lump} runs past the end of the file')
demo = d[pos:pos + size]
if len(demo) < 14 or demo[0] != 109:
    sys.exit(f'{lump}: not a Doom 1.9 demo')
players = sum(demo[9:13])
if players == 0 or demo[-1] != 0x80 or (len(demo) - 14) % (4 * players):
    sys.exit(f'{lump}: not a whole Doom 1.9 demo')
have = (len(demo) - 14) // (4 * players)
if ticks > have:
    sys.exit(f'{lump} has only {have} ticks, {ticks} asked for')
open(out, 'wb').write(demo[:13 + 4 * players * ticks] + b'\x80')
print(f'{lump}: {have} ticks, {players} player(s); wrote {ticks} to {out}')
