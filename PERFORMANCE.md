# Performance log

Record of every speed-related change tried on the Olimex ESP32-P4-PC and what Landmark
System Speed Test 6.00 reported. Add a row for every experiment, including the ones that
made no difference or made things worse.

## How the numbers are taken

`dos/bench.sh <label>` flashes the current firmware build with a floppy whose
`FDAUTO.BAT` ends in `A:\LM60.EXE /b`, waits 80 s after reset, and saves an HDMI frame
(`dos/out/bench/<label>.jpg`) and the serial log. Scores are read from the frame.

- CPU = "MHz AT" equivalent, FPU = "MHz 80287" equivalent. Higher is better.
- Run-to-run spread of the CPU score on an unchanged build is about ±1.5 (52.2–55.0 over
  seven boots of equivalent builds), so differences under about 3 are noise.
- The video score is not a useful measure here: it read 5800–6100 and 8800–8900 chr/ms on
  the same build.
- Setup for all rows: ESP32-P4 rev v1.3 at 360 MHz, PSRAM 200 MHz, HDMI 1280x720@60,
  16 MB guest RAM, `gen = 4`, `fpu = 1`, HIMEMX and CTMOUSE loaded, tiny386 `d74b3a7`
  plus the port.

## Results

| # | Date | Change | CPU | FPU | Verdict |
|---|---|---|---|---|---|
| 01 | 2026-12-02 | Plain interpreter (`USE_FAST=n`), the starting point | 28.04 | 74.59 | reference |
| 02 | 2026-12-02 | Fast path with pre-decoding (`USE_FAST=pd`), pool 20 → 24 MB | 52.70 | 55.15 | kept: CPU +88%, FPU −26% |
| 02b | 2026-12-02 | Same build, second boot | 53.88 | 55.20 | repeat |
| 02c | 2026-12-02 | Same build, Landmark started from `C:` instead of `A:` | 52.19 | 55.26 | no effect |
| 02d | 2026-12-02 | Same build, 44 bytes more environment (shifts the load address) | 53.16 | ~52 | no effect |
| 03 | 2026-12-02 | 02 + whole firmware at `-O2` (`COMPILER_OPTIMIZATION_PERF`) + code run from PSRAM (`SPIRAM_XIP_FROM_PSRAM`) | 52.79 | 55.80 | no effect, reverted |
| 04 | 2026-12-02 | 02 + `PC_STEP_COUNT` 512 → 2048 (guest instructions per device-update round) | 54.96 | ~52 | see 04b |
| 04b | 2026-12-02 | Same build as 04, second boot | 52.95 | ~54 | no effect (04 was noise), reverted |
| 05 | 2026-12-02 | 02 + `PC_STEP_COUNT` 8192 | 55.74 | ~52 | within noise, not kept |
| 06 | 2026-12-02 | Fast path without pre-decoding (`USE_FAST=y`), `PC_STEP_COUNT` 2048 | 54.63 | 58.02 | same CPU as pre-decoding, FPU +10%, 3 MB less memory; adopted in build 08 |
| 02e | 2026-12-02 | Build 02 again after the experiments | ~54 | ~52 | repeat |
| 07 | 2026-12-02 | 02 + FreeRTOS resource monitor (`sysmon.c`, run-time stats on, report every 10 s) | ~52 | ~52 | no measurable cost, kept |
| 08 | 2026-12-02 | Fast path without pre-decoding (`USE_FAST=y`), pool 24 → 20 MB | ~57 | 56.26 | kept: no CPU loss, 4 MB more free heap |
| 09 | 2026-12-02 | 08 + HDMI driver skips slices whose pixels hash the same as last time | 58.27, ~54, 59.17 | 56.3–56.7 | no effect on the score (three boots); kept, it saves the conversion |
| 10 | 2026-12-02 | 09 + `vga_task` priority 0 → 1, audio task → 2 | ~54 | ~54 | display 6 → 13.5 frames/s; kept |
| 11 | 2026-12-02 | 10 + `FULL_UPDATE` off (text cells redrawn only when they change) | 56.42 | 57.28 | display 15.8 frames/s; kept |
| 12 | 2026-12-02 | 11 + no 0.9 ms busy wait after each slice in `redraw()` | 54.19 | 55.11 | display 24.9 frames/s |
| 13 | 2026-12-02 | 12 + HDMI driver compiled `-O3` | 49.86 | 51.48 | display 32.5 frames/s, **CPU −10%**: see below |
| 13b | 2026-12-02 | Same build, second boot | 49.99 | 49.35 | repeat |
| 14 | 2026-12-02 | 13 + partial redraw: the text renderer reports the lines it drew on, `redraw()` pushes only those slices | 57.70 | 64.78 | kept: FPU +15%, video task 46% → 7% of core 0 |
| 14b | 2026-12-02 | Same build, second boot | 58.81 | 64.94 | repeat |
| 15 | 2026-12-02 | 14 + graphics cap 10, changed-line drawing, font check in text mode | ~59 | ~66 | no effect on Landmark; see "Graphics modes" |
| 16 | 2026-12-02 | 15 + `USE_FAST=jit`: native code for hot blocks (SLJIT), code in PSRAM (`JIT_HOT` 64; `jit-04`) | 94.36 | 102.97 | **+60% CPU, +56% FPU** over 15; one run |

Readings taken by hand (Landmark started from the keyboard through `DOSBENCH.BAT`):

| Build | CPU | FPU |
|---|---|---|
| 01 plain interpreter | 27.91 | 74.69 |
| 02 fast path with pre-decoding | 66.39 | 57.63 |

## Video work and the emulated CPU

The video task runs on the other core, yet what it does with memory shows up in the
emulated CPU's score. Counters in the HDMI driver (printed on the `sysmon:   video` line)
gave this for Landmark's text screen:

| Build | Display rate | Picture read from PSRAM | `vga_task` CPU | CPU score |
|---|---|---|---|---|
| 08 | 6 frames/s | whole, converted whole | 38% | ~57 |
| 09 | 6 | whole, 13% of slices converted | 37% | 54–59 |
| 10 | 13.5 | whole | 78% | ~54 |
| 11 | 15.8 | whole | 74% | 56 |
| 12 | 24.9 | whole | 46% | 54 |
| 13 | 32.5 | whole | 48% | 50 |
| 14 | every changed frame | changed lines only (about 75 slices/s instead of 1000) | 7% | 58–59 |

What was found on the way:

- **The display ran at 6 frames/s.** `vga_task` had priority 0, and IDF builds FreeRTOS
  with `configIDLE_SHOULD_YIELD` 0, so it took turns with the idle task, one 10 ms tick
  each: a refresh needing 60 ms of CPU took 120 ms. Priority 1 fixed that.
- **Half of the old 38% was waiting.** `redraw()` calls `usleep(900)` after each of the 32
  slices, and `usleep()` below one tick is a busy wait: 29 ms a frame. The HDMI frame
  buffer needs no pause, so the board header turns it off (`REDRAW_NO_SLICE_DELAY`).
- **Reading the whole 0.92 MB picture out of PSRAM every frame costs the emulator about
  10–15% at 30 frames/s** (13 against 14). Whether that is the PSRAM bus or the shared L2
  cache was not separated. Skipping the conversion alone (09) changed nothing; not
  reading the picture did.
- With partial redraw the FPU score rose from about 56 to 65 while the CPU score stayed
  where it was at 6 frames/s. Not explained.

Partial redraw only helps text modes. Up to build 14, in graphics modes the renderer
drew and `redraw()` read the whole picture every frame (only the conversion was
skipped for unchanged slices). Measured and changed in the next section.

## Graphics modes

Measured with Doom 1.9 shareware from the benchmark pack, which needs no key press and
prints its result in text mode:

```sh
RUN='C:
CD \DOSBENCH\MARKS\DOOMS
DOOM -config min.cfg -timedemo demo3
DOOMFPS1' SHOW='timed|FPS' WAIT=290 dos/bench.sh <label>
```

Doom frames/s = 35 x 2134 / realtics (`DOOMFPS1` prints it). The display rate is the
`sysmon:   video` line's slices pushed / 32 / 10 s while the demo runs (slice path
only; from `VGA_LINE_TRACK` on it is the `graphics` line's pictures looked at / 10 s). The cap is
`VGA_GRAPHIC_FPS_CAP` in `board_olimexp4pc.h`: `vga_graphic_refresh()` returns without
drawing when the last picture is younger than that. All rows 2026-12-02, build 14 plus
the cap.

| # | Graphics cap | Doom realtics | Doom frames/s | Display frames/s | `vga_task`, core 0 |
|---|---|---|---|---|---|
| g00 | none (build 14 as committed) | 6365 | 11.73 | 15.0 | 76% |
| g02 | none | 6388 | 11.69 | 14.9 | 76% |
| g06 | none | 6361 | 11.74 | 15.2 | 77% |
| g01 | 10 | 5758 | 12.97 | 9.1 | 49% |
| g05 | 10 | 5756 | 12.98 | 8.8 | 48% |
| g04 | 7 | 5437 | 13.74 | 6.5 | 36% |
| g03 | 5 | 5237 | 14.26 | 4.7 | 25% |

- Repeats agree within 0.05 frames/s, far tighter than Landmark.
- Without a cap the display reaches 15 frames/s in mode 13h, not 30: a graphics frame
  takes the video task about 51 ms, of which 12 ms is `lcd_draw()` and the other 39 ms
  is drawing the picture (the per-pixel loop in `vga_graphic_refresh()`, 640x400 pixels
  written to PSRAM) and `redraw()`'s copy of it.
- Every display frame a second costs Doom about 0.25 frames/s; the line extrapolates to
  about 15.5 with no display at all. So at 15 display frames/s video takes a quarter
  of the emulated CPU's speed, on the other core.
- The display runs a little under the cap because the video task wakes on 10 ms ticks.
- 3DBench 1.0 (`LOADFIX 3DBENCH` in `C:\DOSBENCH\MARKS\3DBENCH`; without `LOADFIX` it
  says "Packed file is corrupt"; the figure stays on screen, read after 150 s, OCR does
  not read it reliably): 9.8 without a cap (g08), 10.5 with cap 10 (g07). One run each.

### Drawing only the changed lines

`VGA_LINE_TRACK` (board header, code in `vga_graphic_refresh()`): the bytes of video
memory each line was drawn from are kept; a line whose bytes are the same is neither
drawn nor pushed, and `redraw()` got only the range from the first to the last line drawn (nothing for
an unchanged picture; later one call per run of lines, with columns: see below). 256-colour lines have their own loop without the per-pixel
`switch`, and the second copy of a doubled line is copied from the first. Same Doom
run (full `demo3`); "lines" is lines drawn per second out of 400 a picture.

| # | Change | Cap | Doom frames/s | Looks/s | Lines/s | `vga_task` |
|---|---|---|---|---|---|---|
| g10–g12 | tracking written, but `malloc()` failed (internal heap only), so it was off | none / 10 / 20 | 11.35 / 13.28 / 11.40 | – | – | 73 / 41 / 73% |
| g20 | memory from PSRAM (`heap_caps_malloc`); lines compared by address and bytes | none | 12.29 | 24.6 | 5000 | 39% |
| g21 | same | 10 | 13.38 | 9.1 | 3560 | 27% |
| g22 | same | 20 | 12.47 | 17.5 | 4900 | 37% |
| g30 | lines compared by bytes only | none | 13.78 | 32 | 1600 | 26% |
| g32 | same | 20 | 13.97 | 16.6 | 1520 | 23% |
| g31 | same | 10 | 14.59 | 8.6 | 980 | 15% |

- Doom shows one page of video memory while it draws the next (three pages in turn),
  so every line's address changes at each picture. Comparing addresses made every
  line "changed" (g20–g22); the bytes alone decide now.
- With `min.cfg` only the small view window changes, so this is close to the best
  case. A full-screen view changes most lines every frame and gains less.
- Result: 11.72 → 13.78 without a cap (+18%) and 12.98 → 14.59 with cap 10 (+12%).
  The cap is left at 10.
- Side effect found: after Doom the text screen showed wrong shapes for spaces. A mode
  set loads the font after the text is cleared, and with `FULL_UPDATE` off the cells
  already drawn kept the old shapes. `vga_text_refresh()` now sums the font every
  eighth picture and redraws everything when it changes. Landmark after all of this
  (row 15): CPU ~59, FPU ~66, `vga_task` 8%.

### Quick test

`dos/doombench.sh <label>` plays the first 420 ticks of `demo3` (cut by
`dos/tools/cutdemo.py`, about 35 s) and takes the picture as soon as the firmware
prints `vga: mode 1` (back in text mode, `VGA_LOG_MODE`). A run is 1 min 23 s when
only the firmware is flashed; the frame is taken about 65 s after reset. `FULL=1`
plays the whole demo. The short demo's figures are lower than the full demo's (its
scenes are heavier) and are not comparable with the tables above.

| # | Build | Cap | realtics | frames/s |
|---|---|---|---|---|
| q01–q03 | bytes-only line tracking | 10 | 1223, 1225, 1221 | 12.02, 12.00, 12.04 |
| q04–q06 | same | none | –, 1280, 1281 | –, 11.48, 11.48 |
| d01, d03 | + changed lines straight to the HDMI driver (`REDRAW_DIRECT`) | 10 | 1221, 1220 | 12.04, 12.05 |
| d02 | same | none | 1271 | 11.57 |
| f02 | + flush only the 800 pixels written, a call a line | 10 | 1221 | 12.04 |
| w01 | flush as before (whole rows, one call); byte loop, timers added | 10 | 1218 | 12.07 |
| w02 | + conversion four pixels a step, word writes (`HDMI_CONVERT_WORDS`) | 10 | 1213 | 12.12 |
| x01 | same + a timed extra pass reading the source (diagnostic) | 10 | 1213 | 12.12 |
| c01 | + changed columns of each line only | 10 | 1179 | 12.47 |
| base-d1, base-d2 | same, at tiny386 `3fde2b0` (`USE_FAST=y`) | 10 | 1178, 1177 | 12.48, 12.49 |
| jit-d1, jit-d2 | `USE_FAST=jit` (native code for hot blocks, `JIT_HOT` 64) | 10 | 1202, 1196 | 12.23, 12.29 |
| pd-d1 | `USE_FAST=pd` (pre-decoding alone) | 10 | 1116 | 13.17 |
| jit-d3, jit-d4 | `USE_FAST=jit` after the review fixes, with counters (`sysmon:   jit`) | 10 | 1204, 1193 | 12.21, 12.32 |
| jit-d5 | same, blocks compiled after 2000 runs instead of 64 (`JIT_HOT`) | 10 | 1114 | 13.20 |

Doom and the JIT (pd-d1 to jit-d5): pre-decoding alone is 5% faster than the normal build
here, and the JIT at `JIT_HOT` 64 is 7% slower than pre-decoding. Its counters: about
1,400 blocks alive take 2.9 MB of RISC-V code (2 KB a block) in PSRAM; 5,000 to 6,700
blocks compiled in a run and most of them dropped again (Doom patches its own code);
150 to 600 ms of every 10 s in the compiler. At `JIT_HOT` 2000 it compiles 930 blocks and
equals pre-decoding, no better: on the host 75% of Doom's instructions run as native code
(9.6 of 12.9 thousand million), so on the board Doom's time is not in instruction
dispatch. Landmark has not been run again at `JIT_HOT` 2000.

`REDRAW_DIRECT` (d01–d03): `vga_graphic_refresh()` calls the redraw callback once for
each run of changed lines instead of once for the range from the first to the last,
and `redraw()` gives those lines to `lcd_draw_lines()`, which converts them from the
picture where it is: no copy to the slice buffer, no hash. Per 10 s with no cap:

| | slices or calls | lines converted | video step | of it in the HDMI driver | `vga_task` |
|---|---|---|---|---|---|
| before (q05) | 1000 slices, 880 converted | about 16 500 | 2330–2400 ms | 1460–1500 ms | 22–23% |
| `REDRAW_DIRECT` (d02) | 950 calls | 15 500 | 1940–2010 ms | 1320–1370 ms | 19–20% |

A small gain: the video task does 17% less, Doom gains 0.8% with no cap and nothing
measurable at cap 10. Two things learned. The slices already matched the changed
lines closely in this demo (only 6% fewer lines converted), so exact lines save
little here; it should matter more for a program that changes lines far apart. And
dropping the copy and the hash took only about 10% off the driver's time: the
conversion and the cache flush themselves cost about 85 µs a line (106 ns a pixel),
so that is where the rest is.

Where the 85 µs a line goes (f02–x01, cap 10, time in `lcd_draw_lines()` divided by
lines converted):

| # | Change | µs a line | of it cache flush |
|---|---|---|---|
| d01 | `REDRAW_DIRECT` | 86 | – |
| f02 | flush only the written 800 of 1280 pixels, one call a line | 87 | – |
| w01 | flush whole rows again; timer around the flush | 87 | 9.7 |
| w02 | four pixels a step, three word writes | 83 | 9.8 |
| x01 | w02 with the source read once beforehand, timed | 87 | 9.7 (reading: 12) |

- **Flushing less did nothing** (f02, taken out again): the flush is 10 of the 87 µs.
- **The quicker loop saves 5%** (w02, kept): the arithmetic was never the cost.
- **About 50 of the 83 µs is writing the HDMI frame buffer.** Reading the 1600
  source bytes costs 12 µs a line, the flush 10, and the arithmetic about 10 at
  most (a guess: a few cycles a pixel). The rest is the 2400 bytes written to
  PSRAM through the cache, which the emulator on the other core and the DSI
  read-out (166 MB/s from the same PSRAM) compete for. Not measured apart: whether
  it is the fetch of each cache line before it is written or lines of the emulator
  being pushed out.

So fewer bytes written is what would help, not a faster loop. In the test demo the
view window is about 150 of the 800 pixels wide (`min.cfg`), yet every changed line
is converted over its whole width.

**Changed columns (c01–c03, kept).** In the 256-colour modes a byte of video memory
is a pixel, so `vga_graphic_refresh()` finds the first and last byte of a line that
differ, draws only those pixels into the picture and passes the columns on (the widest
of a run of lines); `lcd_draw_lines()` converts only those. `BIG=1` was added to
`doombench.sh` for this: the view at full size and high detail (`screenblocks 10`,
`detaillevel 0`) instead of `min.cfg`'s small view at low detail.

| # | View | Columns | realtics | frames/s | pixels converted per 10 s | driver per line | `vga_task` |
|---|---|---|---|---|---|---|---|
| w02 | small | whole line (800) | 1213 | 12.12 | about 9.5 million | 83 µs | 13% |
| c01 | small | changed only | 1179 | 12.47 | 2.6–5.0 million | 27–43 µs | 5–8% |
| c03 | full size | whole picture width (640) | 4581 | 3.21 | 6.3–7.4 million | 72–75 µs | 10–11% |
| c02 | full size | changed only | 4578 | 3.21 | 6.5–7.2 million | 71–76 µs | 10–11% |

- Small view: +3% in Doom and the video task's time about halved. The cache flush
  got cheaper too (10 → 4–6 µs a line) though it covers the same rows, so it costs by
  what was written, not by what it is asked to flush.
- Full-size view: no change, as expected (every column changes). More to the point,
  Doom makes only 3.2 pictures a second there and the video task takes 10% of its
  core: at full size the emulated CPU is the limit and video work is not.
- Mid-demo frames of both views looked at (v02, v03): picture correct.
- The small view is about 150 pixels wide but 220–420 are converted per line on
  average: a run of lines takes the widest span of its lines, and the status bar
  changes too.

**After review.** A review of the code above found two
faults in `vga_graphic_refresh()`, both fixed: the search for the first and last
changed byte had no bounds, and the emulated CPU writing video memory at the same
moment could send it past the line (memory overwritten); and when the pattern of
repeated rows changed, lines repeating a row could keep old pixels. A failed
allocation for line tracking and a failed cache flush are now logged. `bench.sh` exits
with an error when `UNTIL` is never seen (2), when no score can be read (3) or when
the capture fails, and removes an old frame of the same label first. The
`sysmon:   video` line now reads calls, lines, thousand pixels, time in the video
step, in the driver and in the flush (one line; the logs above have the old two).
The Landmark figures of row 15 are from before `REDRAW_DIRECT` and the later
changes; not re-run.

Run on the board on 2026-12-03, with the JIT work merged, built with `USE_FAST=y`:

| Run | Build | Realtics | Frames/s |
|---|---|---|---|
| r01 | review fixes, small view | 1175 | 12.51 |
| r02 | review fixes, full-size view (`BIG=1`) | 4542 | 3.24 |

Same speed as before the fixes (12.47 and 3.21; the other session's base runs gave
12.48). No `vga: no memory` or flush error in the logs; a mid-demo frame (r03) is
correct, and that run, made with an `UNTIL` that never matches, exited 2 as meant.

**Stale pixels: changed-line drawing switched off (2026-12-03).** In Dangerous Dave
small objects (bullets) left pixels behind and sprites sometimes looked wrong. A
likely cause, found by reading the code and not yet reproduced: a line's bytes are
copied for the comparison first and the line is then drawn from live video memory,
which the emulated CPU may have changed in between; if the game then restores the
old bytes before the next look, the line compares equal and the screen keeps what
was drawn. Drawing from the kept copy would close that. Until it is fixed and
checked, `VGA_LINE_TRACK` is commented out in the board header: every look (still at
most 10 a second) draws and converts the whole picture. (Back on later the same
day, see below; the cause turned out to be the retrace timing.)

Doom quick test on the whole-picture build (2026-12-03, `USE_FAST=y`, one run each):

| Run | Build | Realtics | Frames/s | `vga_task` | Looks/s reached |
|---|---|---|---|---|---|
| r01 | line tracking, cap 10 | 1175 | 12.51 | 5–10% | 9 |
| w10 | whole picture, cap 10 | 1520 | 9.67 | 58–73% | about 8 |
| w20 | whole picture, cap 20 | 1615 | 9.10 | 85% | about 10.5 |

Drawing the whole picture costs Doom 23% at cap 10, far more than the 4% expected
from the earlier "12.0 against 12.5": that 12.0 was on the old slice path, whose
hash skipped the conversion of unchanged slices, while `REDRAW_DIRECT` without line
tracking converts all 600 lines at every look (about 90 ms a look). At cap 20 the
video task is saturated and reaches only about 10.5 looks a second, so the cap
buys almost nothing and costs another 6%.

**Line tracking back on, lines drawn from the kept copy (2026-12-03).** Doom: 12.49
frames/s small view (x10), 3.23 full-size (x10big), as before. Played by hand,
Dangerous Dave was again in slow motion with odd sprites, as it was not with the
whole picture: so the copy race above was not the cause, or not all of it.

**Vertical retrace followed the drawing, not the clock.** The retrace bits a program
reads at port 3DAh were moved on only by `vga_step()`, which `redraw()` calls once
for every 18 lines converted and the display task otherwise once a turn (10 ms
sleep): three calls a retrace. Drawing the whole picture gave about 33 calls a
look, so retraces came often; with line tracking and little to draw they came
about 25 times a second, and a game that waits for the retrace (Dave) ran at a
fraction of its speed. Doom's timedemo does not wait for it, so the tests never
showed this. Now `VGA_RETRACE_HZ` (70, board header) makes the bits follow the clock
when the port is read. Built and flashed with line tracking and cap 10: Dave plays
well (judged by hand, speed and sprites). No automated test covers it, and Doom
was not run again on this build.

Found on the way:

- With `REDRAW_DIRECT` the text screen converted 16 lines 50 times a second at an idle
  prompt (`vga_task` 5.2%): `vga_text_refresh()` drew the cursor's cell on every
  refresh, which the slice hash used to hide. It now draws it only when the cursor
  goes on or off (or moves).
- `flash.sh` now deletes `out/bench/flashed.stamp`; run f01 was void because
  `bench.sh` thought its own storage image was still on the board after the normal
  system had been flashed.

## Disk manager, Ethernet and internal RAM

2026-12-03. The disk manager (overlay, web server on Ethernet, mDNS) must not slow the
emulator. Doom quick test (`doombench.sh`), `USE_FAST=y`:

| Label | Build | Frames/s | Internal heap free (lowest) |
|---|---|---|---|
| `dm00-layout` | firmware as before, new flash layout only | 12.56 | 47.8 KB (31.4 KB) |
| `dm01-l2-256k` | disk manager + Ethernet, L2 cache 512 → 256 KB | 11.74 | 257 KB (221 KB) |
| `dm02-l2-256k-noeth` | the same without Ethernet | 11.76 | |
| `dm03-512k-noeth` | L2 cache 512 KB, `SPIRAM_USE_MALLOC`, no Ethernet | 12.56 | 58.5 KB (48.5 KB) |
| `dm04-512k-eth` | the same with Ethernet compiled in, but the MAC did not start (no DMA memory) | 12.49 | 45.1 KB (24.1 KB) |
| `dm05-final-eth` | Ethernet up, web server and mDNS running, USB keyboard and mouse, 48 KB DMA reserve | 12.55 | 27.2 KB (18.3 KB) |
| `dm07-final` | final: DMA reserve 16 KB, Ethernet started after the BIOS load | 12.51 | 27.4 KB (23.5 KB) |

- **The disk manager costs nothing measurable** (12.51 and 12.55 against 12.56): its tasks sleep
  and the emulator's loop only tests one flag per round.
- **Halving the L2 cache costs 6.4%** (11.75 against 12.56) with or without Ethernet,
  so the 256 KB it would free are not worth it; the memory was found elsewhere (list
  in `CLAUDE.md`, "Internal RAM").
- The main internal heap (about 100 KB, the only one drivers get DMA memory from) was
  the limit, not RAM in total. USB and Ethernet took turns failing at start-up until
  USB's buffers went to PSRAM. After that Ethernet still failed on some boots with
  25 KB free: the emulator loading its BIOS from flash borrows about 16 KB of that heap
  at the same moment. Ethernet now starts after the BIOS load: 5 boots of 5, and later
  boots, came up. A larger `SPIRAM_MALLOC_RESERVE_INTERNAL` (48 KB) did not help, the
  MAC does not allocate from that pool. About 11 KB of the heap stay free.
- **A task stack in RTC RAM is slow:** the audio task used 27–33% of a core with its
  stack there against 1.1% in the TCM. The slow tasks (web server, console, sysmon)
  are left there; a 1.44 MB download still runs at 340 KB/s.
- Turning off the `*_IN_IRAM` options to shrink the 87 KB of code in RAM did nothing:
  this configuration forces them on.
- Landmark on the final build (`dm06-final-landmark`, one run): CPU 55.90, FPU 118.36.
  CPU is inside the 54–59 spread of rows 09–15. The FPU figure is far above row 15's
  ~66 and **not explained**: no Landmark run was taken on this day before the changes,
  so it cannot be put down to them; run it again before quoting it.
- Firmware size: 1.65 MB (app partition 3840 KB); the web page is 112 KB of it, gzipped.
- Web server under load (three 1.44 MB downloads at once plus 40 small requests):
  no failure, lowest internal heap 11 KB (final build).
- 2026-12-03, with a 16 GB SD card (FAT32), `webapi-test.sh`, 55 checks pass: a 1.44 MB floppy
  uploads in 4–5 s; a bootable 32 MB FreeDOS image (format plus every file but `FDAUTO.BAT` of the boot
  floppy copied in) is made in 12 s. The first try at the bootable image failed: a
  sector read into a buffer on a stack that was in RTC RAM (`CLAUDE.md`, "Internal
  RAM"); fixed in `dmsys.c`.
- 2026-12-04, after the review fixes (create on an RTC RAM stack, uploads through a
  temporary file and a rename): `webapi-test.sh` 81 of 81 with the same card; floppy
  upload 6 s, bootable 32 MB image 12 s, so no slower.
- 2026-12-04, image files through FatFs directly (`imgio.c`, 64-bit offsets, cluster
  map for seeks) instead of stdio, FAT32 images, exFAT card: Doom quick test 12.54
  frames/s (`bigdisk`, one run; 12.49 with line tracking back on, 2026-12-03, the last run before it), so the disk path costs nothing.
  `webapi-test.sh` 104 of 104 on a 16 GB exFAT card: floppy upload 4 s, bootable 32 MB
  image 12 s, bootable 4 GB FAT32 image 20 s; a bootable 8 GB one about 30 s. The
  image file gets its space in one piece (`f_expand()`), which is instant.

## Where the host CPU time goes

From the `sysmon:` lines in the serial log (build 14, Landmark running, percent of one
core):

| Task | Core | CPU |
|---|---|---|
| `i386_main` (emulator) | 1 | 100% |
| `vga_task` (render + RGB565→RGB888 conversion for HDMI) | 0 | 7–8% (38–39% up to build 09) |
| `i2s_task` (audio) | 0 | 1.6% |
| `sysmon` | 0 | 0.2–0.3% |
| idle | 0 | 91% |
| idle | 1 | 0% |

PSRAM heap: 9.8 MB free, largest block 9.7 MB. Internal RAM: 48 KB free, minimum
32 KB since boot. Smallest stack headroom: `ipc0`/`ipc1` about 700 bytes, idle tasks
about 1200, `i386_main` 1716.

The DSI controller's read-out of the HDMI frame buffer is DMA, so it uses no CPU time
and is invisible here.

## Where the emulator's time goes (profile)

2026-12-04, branch `emu-perf`. Until now only scores were measured; this looks inside
core 1. `esp/main/perfdbg.c` (`PERF_DEBUG` in the board header, off) does three things
while the PC is in its first graphics mode, which is `doombench.sh`'s timed part, and
prints them when it leaves it:

- a timer interrupt on core 1 notes where the emulator was, 2053 times a second;
- the core's cycle and instruction counters, and the emulator's count of guest
  instructions;
- the cache's own counters (L1 of each core, L2), added up twice a second.

```sh
# board header: #define PERF_DEBUG, build, then
UNTIL='vga: mode 2[\s\S]*perf: end' dos/doombench.sh <label>
dos/tools/perfreport.py dos/out/bench/<label>.log [<the ELF of that build>]
```

`dm perf cal` measures what memory costs, `dm perf hdmi off|on` stops and starts the
read-out of the HDMI frame buffer (colour bars meanwhile, the link stays up, the
picture comes back in place), `dm perf start|stop` sample at any time.

**What the cache counters count** (found with `dm perf cal`, whose accesses are known):
the "miss" counters of L1 count CPU cycles spent waiting for a miss, not misses (200,000
PSRAM reads of 855 ns: 56 million); those of L2 the same in units of about two cycles.
The "next level read" counters are the fills, the real number of misses. Core 1's L1
instruction hit counter stays at 0 without the JIT. The L1 waits include the L2 waits.

**What memory costs** (random words, core 0, ns each over the 31 to 34 ns of the loop):

| Where the word is | Read | Write |
|---|---|---|
| L1 data cache (16 KB buffer) | 0 | 0 |
| L2 cache only (256 KB buffer) | +21 | +3 |
| PSRAM (4 MB buffer) | 510 to 820 | 1300 to 1800 |

A write to a line that is not in the cache pays for the line pushed out as well. The
PSRAM figures moved that much between two runs, with the read-out on and off in no
clear order. A line from flash costs about 3.4 µs (from the counters in Doom).

**Doom quick test, one run each, profiler on** (it costs about 1.4%: 12.34 against
12.5 frames/s):

| | `y` | `pd` | `jit` (`JIT_HOT` 2000) | `y`, HDMI read-out stopped |
|---|---|---|---|---|
| Label | `perf-y-g` | `perf-pd-g` | `perf-jit-g` | `perf-y-hdmioff1` |
| Doom frames/s | 12.34 | 12.71 | 12.51 | 12.59 |
| Guest instructions a second | 4.1 million | 4.2 | 4.2 | – |
| CPU cycles a guest instruction | 88 | 85 | 85 | – |
| Host instructions a guest instruction | 61 | 54 | 45 | – |
| Host instructions a cycle | 0.69 | 0.63 | 0.53 | 0.70 |
| Waiting for instructions (L1) | 8.3% of cycles | 9.2% | 21.3% | – |
| Waiting for data (L1) | 2.2% | 9.7% | 11.1% | – |
| of it PSRAM (L2 data) | about 2% | about 8% | about 10% | – |
| of it flash or PSRAM code (L2 instr.) | about 1.8% | about 4% | about 11% | – |
| L1 instruction fills | 68 million | 51 | 100 | – |
| Samples in `fast_exec` | 86.7% | 80.6% | 39.8% | – |
| Samples in JIT code (PSRAM) | – | – | 27.5%, `jit_h_enter` 6.8% | – |
| Samples in `vga_mem_write` | 4.4% | 4.9% | 5.2% | – |

(`perf-y1` and `perf-jit1`, the same builds before the guest count was added, gave
12.33 and 12.66.)

What it says:

- **Doom is not held back by memory.** The guess was PSRAM behind a 512 KB cache.
  With `y` the emulator waits for caches 10.5% of its cycles, and PSRAM is about 2% of
  them. The rest is executing host instructions.
- **A guest instruction costs 88 cycles, 61 host instructions.** That is the number
  to bring down. 4.1 million guest instructions a second is a 386's speed, which is
  what Doom's 12 frames/s in the small view looks like. (`jit.md`'s host figure of
  12.9 thousand million instructions for Doom is 17 times the board's count a tick
  and is not the same measure: not looked into.)
- **No hot spot.** The samples lie flat over the handlers for `mov`, the arithmetic
  group, conditional jumps, `push`/`pop` and the address calculation
  (`fast_ops.h`, `fast.h`); the top source line has 3.4%.
- **`fast_exec` is 240 KB of code**, one function; the L1 instruction cache is far
  smaller (16 KB a core, from memory, not checked), so a handler is often fetched
  from L2: 68 million fills, about 15 cycles each, 8% of the time (19% at an idle
  DOS prompt, where less else happens).
- **The HDMI read-out costs Doom 2%** (12.59 against 12.34 with it stopped). A
  smaller HDMI mode could win back a part of that only: not worth it.
- **The JIT trades host instructions for cache waits.** It needs a quarter fewer host
  instructions than `y` (45 against 61) but waits a third of its cycles (21%
  instructions, 11% data): its code is in PSRAM, and a block with its tables is far
  from small. The JIT's own counter says about 90% of guest instructions run in
  compiled blocks (38 of 42 million in 10 s), yet 40% of the samples are still in
  `fast_exec` and 7% in `jit_h_enter`: the tenth outside costs as much as the nine
  tenths inside, or going in and out does. Not separated.
- `pd` saves host instructions as well (54) and pays for its tables in data waits
  (9.7% against 2.2%).

Not done: the same for Landmark (the real-mode loop the JIT is good at), a second run
of each, the full-size view. About 0.2% of the samples are lost on the serial line
(the report says so).

Seen on the way: internal heap 15 KB free and "internal for DMA" 3.9 KB free
(largest 3.7 KB) on the normal build with the profiler off, less than the 27 KB and
11 KB `CLAUDE.md` gives. Not caused by this change; not looked into.

### What came of it: longer rounds, and blocks compared less often (2026-12-04)

Doom quick test, one run each. First table with the profiler on (it costs about
1.4%), each row on top of the one above:

| Change | `y` | `pd` | `jit` |
|---|---|---|---|
| before | 12.34 | 12.71 | 12.51 |
| `PC_STEP_COUNT` 4096 (was 512): guest instructions between two rounds of the devices | 12.84 | 13.54 | 13.60 |
| an OUT to the VGA's ports (3B0-3DF) no longer has every block compared again | – | 14.13 | 14.31 |
| tiny386's stores say whether they reached code (`I386_STORED`) instead of every slow instruction and far transfer counting as one that did | – | 14.26 | 14.27 |
| `pd_get()` does not compare a block found unchanged since the epoch last moved; OUT to the timer and the interrupt controllers exempt | – | 14.38 | 14.34 |
| the epoch moves at `fast_exec`'s entry only when RAM was written from outside (`cpui386_ram_dirty`: DMA, BIOS reload, reset) | – | 14.80 | 15.08 |

Profiler off, the state that is in the tree:

| | `y` | `pd` | `jit` |
|---|---|---|---|
| Doom quick test, frames/s | 13.01 | 15.00 | 15.61 (15.71 second run) |
| against `y` at the start of the day (12.48) | +4% | +20% | +25% |
| Landmark CPU, `jit` | | | 104 MHz AT (104.30) |
| Doom full-size view, high detail (`BIG=1`), `jit` | | | 4.51 (was 3.2 with `y`) |

**The drive panel (2026-12-05)** costs Doom nothing that can be measured: `jit` with
the panel on (the default) 15.82 and 15.72 frames/s (`doombench.sh panel-on`,
`panel-on2`), against the 15.61 and 15.71 above from before it. It draws a few
hundred pixels when a light changes, on the display task's core. No late HDMI frame
in the second run after the two at start.

- The "epoch" (`pd_ep`) is how the pre-decoded blocks learn that code may have been
  written: when it moves, each block is compared with its code byte for byte the next
  time it runs, and the JIT's native blocks all go through `jit_h_enter`. It moved
  5,500 times a second in the demo and moves about 125 times now. The causes were
  counted first (`sysmon:   jit epoch moved: ...`, with `JIT_MON`): the timer interrupt
  (140 a second, each some 20 instructions by tiny386, 10 far transfers and 3 OUTs)
  and the entry to `fast_exec` after every round of the devices.
- Cutting the causes alone gave nothing (the fourth row): the compare was in
  `pd_get()`, on every lookup, and every RET looks up. Found in the profile, where
  `pd_same1` stayed at 6%.
- In the `jit` build now: 70.5 cycles and 36.8 host instructions a guest instruction
  (85 and 45 before), `jit_h_enter` 1.2% (6.8%), the compare 2.4%. `fast_exec` is
  still 43% and native code 33%, with 22% of all cycles waiting for instructions
  (the code is in PSRAM): the next places to look.
- Checked on the Mac after each step with the lockstep builds, Doom's short demo:
  `USE_FAST=pd -DFAST_VERIFY` 1.8 thousand million instructions, `USE_FAST=jit
  -DJIT_VERIFY` 225 million native runs, none differ.
- **Not checked:** game pacing and sound with rounds of 4096 (the devices are looked
  at about every millisecond; needs ears and a hand), Landmark and other programs
  with `pd`, anything that loads code by DMA other than through the BIOS (a floppy
  read in a program that then runs what it read: the flag is set in `i8257.c`, but
  the IDE and the floppy's PIO paths store through the CPU's own string
  instructions, which is covered), the reference board's build.
- The default core is `jit` since 2026-12-05 (`y` until then). `jit` is a quarter faster in Doom and 60% in
  Landmark.

**Late HDMI frames with the JIT, fixed on the way.** With `USE_FAST=jit` a frame came
late at every `sysmon` report once Doom ran (5 in a run, 14 in a longer one):
`heap_caps_get_largest_free_block(MALLOC_CAP_SPIRAM)` walks the PSRAM heap under its
lock, and the JIT's code is thousands of blocks there. JIT builds leave "largest"
out of the line; the next run had none after the two at start-up.

## Open questions

- **The hand-started run of build 02 scored 66.4, the automatic runs 52–54.** Not
  reproduced: pressing F9 (retest) on the automatic run's screen changed nothing. Ruled
  out before: the drive Landmark starts from, the `/q` switch, the load address (one
  shift tried), time since boot.
- Why the FPU score drops with the fast path (74.6 with the plain interpreter, 56–65
  with it).
- Never separated before both were removed: how the 39 ms of a graphics frame outside
  `lcd_draw()` split between drawing and the copy.

## Ideas not tried yet

- Doubled modes (320x200): copy the converted line above instead of converting the
  same pixels again. Saves at most the reading and arithmetic (about 20 of 83 µs a
  line), not the writes; and at full-size view video is 10% of one core while Doom is
  held back by the emulated CPU, so little to gain.
- The graphics cap is still 10 pictures a second; with the video task now at 5–11% in
  Doom a higher cap may cost little (cap 20 was 4% slower than cap 10 before these
  changes; not measured since).
- `VGA_STORE_CHANGED` / the 16-colour quick path in `vga.c` is not enabled on this
  board; not measured (Windows 3.x would be the test).
- A smaller HDMI mode, to cut the DMA read-out of the frame buffer (166 MB/s); 30 Hz is
  ruled out because few monitors accept it.
- Text mode: a reloaded font shows up to eight refreshes late (the font is summed
  every eighth refresh); shorten if a program looks wrong.

### Emulator speed: what is left (noted 2026-12-05, none tried)

From the `jit` build's Doom profile of 2026-12-04 ("What came of it" above). The
gains are estimates, not measurements; together perhaps 20 to 35% in Doom.

1. **The interpreter loop is still 43% of the time** although native code runs most
   of the instructions. A block's native part ends at the first instruction the JIT
   cannot compile, and going from one native block to the next passes through the
   dispatcher. Count which instruction kinds end blocks most often and compile
   those; link native blocks to each other directly. Estimate 10 to 20%. Start here.
2. **Native code waits for instruction fetch: 22% of all cycles.** It is in PSRAM and
   bulky (1.5 MB for 900 blocks). Make it denser: rare paths (TLB miss, the check
   for stores to code) out of line in shared stubs, flags computed only when read.
   Estimate 5 to 10%. Internal RAM has no room for it.
3. **VGA memory writes, 7 to 8%.** Doom draws through the planar path a byte at a
   time by a general function; a short path for write mode 0 without masks or logic
   operations. Estimate 3 to 4%.
4. **Small ones, 1 to 3% each:** the compares that remain (2.4%), TLB misses (1.9%),
   compiling on core 0 instead of stopping the emulator (compiling is about 2%),
   compiler options for `fast.c`.
5. **What is seen:** `gfx_fps` is 10 and Doom now makes 15 frames a second; at 15
   the frames already paid for are shown. Its cost to the emulator is not measured.
6. **Past that, a redesign:** traces across blocks, guest registers kept in host
   registers between them. Weeks, and the lockstep verifier has to follow.

Not worth the time: the HDMI read-out (2% in all), SIMD and the PPA (scaled views
only, a few percent), a smaller L2 cache (6% slower), the plain `y` core (near what
an interpreter does on this chip).

Open before any of it: game pacing and sound with `PC_STEP_COUNT` 4096 checked by
hand (done by the user 2026-12-05 on the `y` build: games and Windows; `jit` is the
default from then on).
