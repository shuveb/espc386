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
| 06 | 2026-12-02 | Fast path without pre-decoding (`USE_FAST=y`), `PC_STEP_COUNT` 2048 | 54.63 | 58.02 | same CPU as pre-decoding, FPU +10%, 3 MB less memory; not adopted yet (see open questions) |
| 02e | 2026-12-02 | Build 02 again after the experiments (this is what is flashed) | ~54 | ~52 | repeat |
| 07 | 2026-12-02 | 02 + FreeRTOS resource monitor (`sysmon.c`, run-time stats on, report every 10 s) | ~52 | ~52 | no measurable cost, kept |
| 08 | 2026-12-02 | Fast path without pre-decoding (`USE_FAST=y`), pool 24 → 20 MB | ~57 | 56.26 | kept: no CPU loss, 4 MB more free heap |
| 09 | 2026-12-02 | 08 + HDMI driver skips slices whose pixels hash the same as last time | 58.27, ~54, 59.17 | 56.3–56.7 | no effect on the score (three boots); kept, it saves the conversion |
| 10 | 2026-12-02 | 09 + `vga_task` priority 0 → 1, audio task → 2 | ~54 | ~54 | display 6 → 13.5 frames/s; kept |
| 11 | 2026-12-02 | 10 + `FULL_UPDATE` off (text cells redrawn only when they change) | 56.42 | 57.28 | display 15.8 frames/s; kept |
| 12 | 2026-12-02 | 11 + no 0.9 ms busy wait after each slice in `redraw()` | 54.19 | 55.11 | display 24.9 frames/s |
| 13 | 2026-12-02 | 12 + HDMI driver compiled `-O3` | 49.86 | 51.48 | display 32.5 frames/s, **CPU −10%**: see below |
| 13b | 2026-12-02 | Same build, second boot | 49.99 | 49.35 | repeat |
| 14 | 2026-12-02 | 13 + partial redraw: the text renderer reports the lines it drew on, `redraw()` pushes only those slices | 57.70 | 64.78 | kept: FPU +15%, video task 46% → 7% of core 0 |
| 14b | 2026-12-02 | Same build, second boot (this is what is flashed) | 58.81 | 64.94 | repeat |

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

Partial redraw only helps text modes. In graphics modes the renderer still draws and
`redraw()` still reads the whole picture every frame (only the conversion is skipped
for unchanged slices), now at up to about 30 frames/s, so a graphics program may run
its CPU slower than before these changes. Not measured yet.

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

## Open questions

- **The hand-started run of build 02 scored 66.4, the automatic runs 52–54.** Not
  reproduced: pressing F9 (retest) on the automatic run's screen changed nothing. Ruled
  out before: the drive Landmark starts from, the `/q` switch, the load address (one
  shift tried), time since boot.
- Why the FPU score drops with the fast path (74.6 with the plain interpreter, 56–65
  with it).
- The cost of video in graphics modes (see above), and whether a frame-rate cap is
  needed there.

## Ideas not tried yet

- Graphics modes: cap the frame rate, or track which lines of the picture changed.
- A smaller HDMI mode, to cut the DMA read-out of the frame buffer (166 MB/s); 30 Hz is
  ruled out because few monitors accept it.
- `FULL_UPDATE` off means a program that reloads the font while text is on screen keeps
  the old glyphs until those cells change; not seen yet, check if a program looks wrong.
