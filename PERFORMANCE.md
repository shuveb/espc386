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

Readings taken by hand (Landmark started from the keyboard through `DOSBENCH.BAT`):

| Build | CPU | FPU |
|---|---|---|
| 01 plain interpreter | 27.91 | 74.69 |
| 02 fast path with pre-decoding | 66.39 | 57.63 |

## Where the host CPU time goes

From the `sysmon:` lines in the serial log (build 07, Landmark running, percent of one
core, steady over many 10 s periods):

| Task | Core | CPU |
|---|---|---|
| `i386_main` (emulator) | 1 | 100% |
| `vga_task` (render + RGB565→RGB888 conversion for HDMI) | 0 | 38–39% |
| `i2s_task` (audio) | 0 | 1.2% |
| `sysmon` | 0 | 0.2–0.3% |
| idle | 0 | 60% |
| idle | 1 | 0% |

PSRAM heap: 5.6 MB free, largest block 5.5 MB. Internal RAM: 46 KB free, minimum
30 KB since boot. Smallest stack headroom: `ipc0`/`ipc1` about 700 bytes, idle tasks
about 1200, `i386_main` 1716.

What this does and does not show: the emulator is never descheduled and core 0 has
60% to spare, so the emulated CPU is not short of host CPU time. The numbers do not
show memory-bus or cache contention between the cores, and the DSI controller's
read-out of the HDMI frame buffer is DMA, so it uses no CPU time and is invisible here.

## Open questions

- **The hand-started run of build 02 scored 66.4, the automatic runs 52–54.** The plain
  interpreter gives the same score either way, so it is specific to the pre-decoding
  path. Ruled out: the drive Landmark starts from, the `/q` switch, the load address
  (one shift tried), time since boot (same after several minutes). Not yet tested:
  whether a key press or mouse event before the run changes it (the automatic loop
  cannot press keys), and Landmark's intro screen (skipped with `/b`).
- Why the FPU score drops with the fast path (74.6 → 55).
- **Pre-decoding shows no gain over the plain fast path in the automatic runs** (06 vs
  02), yet the hand-started run of the pre-decoding build was 25% faster. Until the
  hand-started case is understood, the default stays `pd`. If it turns out not to be
  reproducible, `USE_FAST=y` is the better default.

## Ideas not tried yet

- Lower the HDMI load on the PSRAM bus (30 Hz, or a lower resolution); needs a way to
  measure the ceiling first, e.g. a benchmark that reports over serial with video off.
- Larger `FAST_PD_SIZE` (pre-decoded block arena, 2 MB now).
- Skip redrawing screen areas that did not change.
