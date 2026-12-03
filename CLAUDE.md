# espc — tiny386 on the Olimex ESP32-P4-PC

Goal: run the tiny386 x86 PC emulator on an Olimex ESP32-P4-PC (ESP32-P4 rev v1.3,
32 MB PSRAM, 16 MB flash, HDMI via LT8912B, no WiFi), booting DOS from on-board flash.

## Layout

- `tiny386/` — git submodule pointing at the fork `github.com/shuveb/tiny386`, branch
  `olimexp4pc`: upstream github.com/hchunhui/tiny386 plus the port (board target
  `olimexp4pc`). In this checkout the remotes are `origin` = upstream, `fork` = the fork;
  a fresh clone has only the fork as `origin`, so add upstream as a remote there. Clone
  this repo with `--recurse-submodules`.
- `dos/` — everything needed to flash a bootable system:
  - `bios/` — `bios.bin`, `vgabios.bin` from tiny386's release.
  - `storage_root/` — content of the `storage` FAT partition (ini + `freedos.img`).
  - `floppy/` — `FDCONFIG.SYS`/`FDAUTO.BAT` for the floppy and package checksums;
    `build-floppy.sh` builds `storage_root/freedos.img` from them.
  - `build-image.sh` → `out/` (generated, ignored); `flash.sh` flashes it.
  - `downloads/` (ignored) — original archives; URLs and checksums in `SOURCES.md`.
- `patches/esp-idf/` — changes applied to the IDF tree on top of tiny386's own IDF patch.
- `board_info/manual/ESP32-P4-PC-user-manual.md` — the Olimex manual converted to Markdown
  with pin tables transcribed from schematic images. Use this, not the PDF.

## Upstream version in use

tiny386 has no numbered releases, only a rolling `continuous` tag, so the commit is the
version:

| Item | Version |
|---|---|
| tiny386 source (`tiny386/`, branch `master`) | commit `d74b3a708d84f8598ad92615762168eeb56cd6cc`, 2026-11-25, "fix winNT/2000/XP booting" |
| BIOS files (`dos/bios/bios.bin`, `vgabios.bin`) | from the `continuous` release tarball published 2026-11-25 (`dos/downloads/tiny386/tiny386.tar.xz`, SHA-256 `7be29b46…57aa695`), built from the same commit; SeaBIOS `rel-1.17.0-24-g28aa4634` |
| ESP-IDF | v6.0.3 with `esp/esp-idf-6.0.patch` from that commit applied, plus `patches/esp-idf/esp_hal_usb-from-release-v6.0-c6c28ec4.patch` |
| FreeDOS | 1.4 Floppy Edition (`FD14-FloppyEdition.zip`, 2025-04-02) |

Update this table whenever any of these moves.

### Taking a newer tiny386

The port is a few commits on branch `olimexp4pc` on top of the commit above: fetch upstream,
rebase onto its `master`, force-push the branch to the fork, and commit the new submodule
pointer in this repo. See
what changed upstream with
`git log d74b3a7..origin/master` and `git diff d74b3a7..origin/master -- esp/ seabios/`.

Files the port adds (no upstream conflict expected): `esp/main/board_olimexp4pc.h`,
`esp/main/lcd_hdmi_lt8912b.c`, `esp/main/wifi_none.c`, `esp/main/sysmon.c`, `esp/main/jit_mem.c`, `sljit/` (vendored), `esp/sdkconfig.olimexp4pc`, `esp/partitions_olimexp4pc.csv`,
`esp/tiny386_olimexp4pc.ini`, `esp/components/esp_lcd_lt8912b/`.

Upstream files the port edits (re-check these after a pull):

- `esp/main/CMakeLists.txt` — extra source files, the `USE_FAST` option, `-O3` for the
  HDMI driver.
- `main.c`, `i386.c`, `Makefile`, `fast/` — the JIT: `USE_FAST=jit`,
  `TINY386_DUMP_SECS`, the `jv_nofuse` switch for `JIT_VERIFY`.
- `esp/main/storage.c` — `SD_SLOT` and `SD_PWR_GPIO` blocks.
- `esp/main/wifi.c` — wrapped in `#ifndef NO_WIFI`.
- `esp/main/usb_input.c` — `fsls_only` under `#ifdef USB_HOST_FSLS_ONLY`.
- `esp/main/esp_main.c` — `sysmon_start()` call; `REDRAW_NO_SLICE_DELAY`,
  `REDRAW_PARTIAL` and `REDRAW_DIRECT` blocks in `redraw()`.
- `vga.c` — in `vga_graphic_refresh()` the `VGA_GRAPHIC_FPS_CAP` block and the
  `VGA_LINES` blocks (changed-line drawing); `vga: mode` log line in `vga_refresh()`
  (`VGA_LOG_MODE`); the `VGA_RETRACE_HZ` block in the 3DAh read; font sum in `vga_text_refresh()` (redraw when the font changes);
  the cursor's cell is drawn only when the cursor changes;
  `vga_text_refresh()` passes the lines it drew on to the redraw callback
  (and does not call it when nothing changed) instead of always the whole screen.
- `esp/dependencies.lock` — rewritten by every build; not a real change, left uncommitted
  (the submodule is set to `ignore = dirty` for this reason).

Things to check when upstream moves:

- `esp/sdkconfig.olimexp4pc` started as a copy of `sdkconfig.jc4880p443` with ESP-Hosted
  disabled, USB hub support added and the partition table file changed. If upstream changes the jc4880p443 config, carry the
  relevant changes over.
- `redraw()` / `NN` in `esp/main/esp_main.c`: the HDMI driver depends on its slice scheme.
- `esp/esp-idf-6.0.patch`: if it changed, the IDF tree needs the new version. Revert the
  old one first (`git -C ~/esp/esp-idf-v6.0.3 checkout -- components`, and delete the
  stray `esp_psram.c.orig`), then `scripts/build.sh patch_idf_60`. If upstream moves to a
  newer IDF, install that version separately rather than upgrading this tree.
- `seabios/` or the BIOS interface (floppy boot goes through a tiny386-specific SeaBIOS
  patch): take `bios.bin`/`vgabios.bin` from the matching release and reflash them.
- Rebuild the reference target (`-B build_jc -DBOARD=jc4880p443`) to confirm the port's
  edits to shared files still compile for upstream's own P4 board.

## Toolchain

- **ESP-IDF v6.0.3 at `~/esp/esp-idf-v6.0.3`, and it is patched.** tiny386's
  `esp/esp-idf-6.0.patch` is applied to that tree (PSRAM, FAT/exFAT, netif). Don't use it
  for unrelated projects and don't re-apply the patch. tiny386's P4 support only exists for
  the 6.0 line; the patch does not apply cleanly to 6.1.
- **The IDF tree also carries Espressif's own `components/esp_hal_usb` changes from the
  unreleased `release/v6.0` branch** (commit `c6c28ec4`, 2026-11-16), saved as
  `patches/esp-idf/esp_hal_usb-from-release-v6.0-c6c28ec4.patch`. They add the HAL support
  behind `usb_host_config_t.fsls_only`, which USB input needs (see below). No release has
  it yet (not v6.0.3, v6.1 or v6.1.1). When v6.0.4 ships with it, move to that and drop
  the patch.
- `~/esp/esp-idf-v5.5.5` is a clean install kept only for building Olimex's own demo
  (their manifest requires `>=5.5.3,<5.6.0`).
- System `python3` is 3.9, which IDF rejects; `export.sh` picks up `python3.11` on its own.
  For ad-hoc scripts use `python3.11`.
- `ls` is aliased to a tool that breaks on some arguments in this shell; use `/bin/ls`.

## Build and flash

```sh
. ~/esp/esp-idf-v6.0.3/export.sh
cd tiny386/esp
idf.py -DBOARD=olimexp4pc build          # first time only: `make prepare` in tiny386/
```

- `-DBOARD=` is required on every invocation; the default is an ESP32-S3 board.
- The CPU core is chosen with `-DUSE_FAST=`: `y` = tiny386's fast path (`fast/fast.c`),
  `pd` = fast path with pre-decoding, `jit` = `pd` plus native code for hot blocks
  (SLJIT, `tiny386/sljit/`, `fast/fast_jit.h`; code lives in PSRAM, `esp/main/jit_mem.c`;
  Landmark +60%, Doom no gain: `PERFORMANCE.md`), `n` = plain interpreter (`i386.c`). The port added
  this option to `esp/main/CMakeLists.txt`; it defaults to `y` for `olimexp4pc` and `n`
  for other boards, and CMake caches it per build directory. Pre-decoding gave no gain
  in Landmark on this board but is 5% faster than `y` in Doom (13.17 against 12.48
  frames/s, one run, 2026-12-02); it takes about 3 MB of the emulator's PSRAM pool, so
  `PSRAM_ALLOC_LEN` is 24 MB with `pd` and 20 MB otherwise. Measurements are in `PERFORMANCE.md`.
- `esp/sdkconfig` is overwritten from `sdkconfig.<board>` on every configure. Change
  settings in `sdkconfig.olimexp4pc`, not in `sdkconfig` or via menuconfig alone.
- The build directory must stay inside `tiny386/esp/` (the CMake check for `fmopl.inc`
  uses a path relative to it).
- Serial port: `/dev/cu.usbmodem11401` (USB-C = power + USB-Serial/JTAG, auto-reset works).
- App only: `python -m esptool --chip esp32p4 -p <port> write-flash 0x10000 build/tiny386.bin`.
  After flashing any *other* project to the board, flash bootloader (0x2000) and partition
  table (0x8000) too, or the board boot-loops on a mismatched partition table.
- Full system (firmware + BIOS + DOS): `dos/build-image.sh` then `dos/flash.sh`. Rerun
  `build-image.sh` after every firmware rebuild or change to `dos/storage_root/`; it
  writes `dos/out/tiny386-olimexp4pc-freedos.bin` (offsets: 0x2000 bootloader, 0x8000
  partition table, 0x10000 app, 0x1d0000 `bios.bin`, 0x1f0000 `vgabios.bin`, 0x200000
  `storage.bin`).

## Flash boot

With no SD card the firmware mounts the 14 MB `storage` FAT partition at `/spiflash` and
reads `tiny386.ini` from it. In the ini, a path starting with `/` is a file; a bare name
(`bios.bin`) is read from the flash partition of that name.

- `dos/storage_root/` is the content of that partition (ini + `freedos.img`);
  `build-image.sh` packs it with `wl_fatfsgen.py`. Keep file names 8.3.
- `freedos.img` is built by `dos/build-floppy.sh` from the official FreeDOS 1.4 boot
  floppy: installer removed, `FDCONFIG.SYS`/`FDAUTO.BAT` from `dos/floppy/` (keep them
  CRLF), plus programs from the FreeDOS package repository (list in the script,
  checksums in `dos/floppy/packages.sha256`). It loads HIMEMX and CTMOUSE at boot; about
  350 KB is free. To change the floppy, edit the script or `dos/floppy/`, then run
  `build-floppy.sh`, `build-image.sh`, `flash.sh`. For one-off edits use mtools
  (`mcopy -i`).
- `hd.img` (drive C:, 11.8 MiB, FAT12, about 270 KB free) is built by `dos/build-hd.sh`
  and is **not committed**: it holds Phil's Computer Lab DOS Benchmark Pack 1.6 without
  Quake (19 MB, too big) in `C:\DOSBENCH`, TOPBENCH 0.40c in `C:\TOPBENCH`, and six
  small games in `C:\GAMES` (shareware episodes, demos and freeware; list and start
  commands in `C:\GAMES\README.TXT`, sources in `dos/SOURCES.md`; Dangerous Dave has been
  played on the board, the others not yet tried). The script needs `7zz` (`brew install sevenzip`). Run
  `build-hd.sh` once on a new checkout before `build-image.sh`, and again whenever
  `build-hd.sh` changes (a pull or merge does not rebuild the image: on 2026-12-03 the
  games were missing on the board for that reason). The geometry must stay
  16 heads / 63 sectors (what tiny386's IDE reports). Flash has under 1 MB left after it.
- The board uses its own partition table, `esp/partitions_olimexp4pc.csv`: upstream's
  4 MB `vmlinux.bin` partition is dropped and `storage` is 14 MB at 0x200000. Booting a
  Linux kernel from a flash partition is therefore not available on this board.
- BIOS files come from tiny386's GitHub release, not built locally.
- Use FreeDOS, not MS-DOS: MS-DOS has no legitimate free download.

## HDMI: constraints found on the hardware

All of these fail silently (no error, link comes up, no picture), so treat them as fixed:

- **LT8912B I2C at 100 kHz.** The bus is shared with the ES8311 codec and created in
  `esp/main/i2s.c` with a glitch filter; at 400 kHz on that bus the bridge's register
  writes are corrupted.
- **The DPI frame buffer must be RGB888.** RGB565-in/RGB888-out conversion in the DSI
  bridge gives a solid blue screen. The emulator renders RGB565 800x600 into its own
  buffer; `lcd_draw_lines()` (`lcd_draw()` on the old slice path) in
  `lcd_hdmi_lt8912b.c` converts and centres it in 1280x720.
- Link settings are Olimex's: 1280x720@60, 80 MHz pixel clock from `PLL_F160M`, 2 lanes at
  1500 Mbps, `disable_lp`. The IDF version (5.5.5 vs 6.0.3) makes no difference.
- With `REDRAW_DIRECT` (set in the board header) `redraw()` passes the changed lines to
  `lcd_draw_lines()`, which converts them straight from the emulator's picture; the
  graphics renderer calls `redraw()` once per run of changed lines, with the changed
  columns in 256-colour modes. Its cost is the
  writes to the PSRAM frame buffer, not the arithmetic or the cache flush
  (`PERFORMANCE.md`). Without it the old
  path is used: `lcd_draw()` once per slice with `y_start = LCD_WIDTH / NN * i`
  (`FB_SLICES` must equal `NN`, 32), skipping slices whose hash is unchanged.
- Video is tuned for the emulated CPU's speed, see "Video work and the emulated CPU" in
  `PERFORMANCE.md`: `FULL_UPDATE` is off, `redraw()` pushes only the lines the text
  renderer drew on (`REDRAW_DIRECT`; `REDRAW_PARTIAL` did the same by slices on the
  old path), and `vga_task` runs at priority 1 (at 0 it shares the core with the
  idle task tick for tick). Reading the whole picture from PSRAM every frame costs the
  emulator over 10%. Graphics modes are looked at at most `VGA_GRAPHIC_FPS_CAP` (10)
  times a second, and only lines whose video memory changed are drawn and pushed
  (`VGA_LINE_TRACK`; its buffers come from the PSRAM heap, `malloc()` here only has
  the internal heap; each line is drawn from the kept copy of its bytes). Without
  it Doom is 23% slower.
- **The vertical retrace at port 3DAh follows the clock** (`VGA_RETRACE_HZ` 70, board
  header). Upstream moves it on in `vga_step()`, which is called per slice drawn;
  with little drawn it came about 25 times a second and games that wait for it
  (Dangerous Dave) ran in slow motion. Doom's timedemo does not show this: check
  game pacing by hand after video changes.
- The LT8912B only gets a software reset, so its registers survive ESP resets; status
  readbacks can be stale from the previous firmware. Its register readback is unreliable
  in general.
- `esp/components/esp_lcd_lt8912b` is Olimex's modified copy of the Espressif driver, not
  the registry version.

When HDMI misbehaves, suspect I2C integrity and colour format before DSI timing. Olimex's
demo source (`OLIMEX/ESP32-P4-PC`, `SOFTWARE/ESP-IDF/p4_board_demo`, builds on 5.5.5) is the
known-good reference; its `bsp_display_new()` is the function to bisect against.

## Other board specifics

- No WiFi coprocessor: `NO_WIFI` compiles `wifi.c` out and `esp_hosted` is disabled in
  sdkconfig (it auto-initialises at boot otherwise). The guest has no network; bridging
  the emulated NE2000 to the on-board Ethernet is not done.
- All four USB-A ports are behind a high-speed hub (`CONFIG_USB_HOST_HUBS_SUPPORTED`).
  The IDF hub driver has no transaction translator support, so FS/LS devices (every
  keyboard and mouse) behind it are rejected with "Connected device is FS, transaction
  translator (TT) is not supported". `USB_HOST_FSLS_ONLY` in the board header makes
  `usb_input.c` install the host with `fsls_only`, so the hub itself runs at full speed.
  With that, a keyboard/mouse dongle enumerates (both HID interfaces connect).
- microSD is SDMMC slot 0 with card power on GPIO45 (low = on).
- The USB keyboard works in the guest. Not yet verified on hardware: mouse movement in
  programs, audio, SD card, writes to the flash floppy. CTMOUSE loads and
  finds the emulated PS/2 mouse.

## Testing on the board

- **Resource monitor:** `esp/main/sysmon.c` prints `sysmon:` lines on the serial console
  every `SYSMON_PERIOD_MS` (10 s, board header): CPU per task as a percent of one core,
  stack headroom, internal and PSRAM heap, a `video` line (calls into the HDMI
  driver, lines and pixels converted, time in the video step, in the driver and in
  its cache flush) and a `graphics` line (pictures looked at, drawn whole, lines
  drawn). It needs the FreeRTOS run-time stats options
  set in `sdkconfig.olimexp4pc`. FreeRTOS only updates a task's counter when the task is
  switched out, so the emulator task (which never yields) would read 0; `sysmon.c`
  credits each core's unaccounted time to the highest-priority runnable task pinned
  there. Interrupt time is charged to the interrupted task, and DMA work (HDMI read-out)
  does not appear.

- **Graphics speed: `dos/doombench.sh <label>`** runs a 420-tick Doom timedemo through
  `bench.sh` and prints the frames per second; under 1.5 minutes a run, repeats
  within 0.05 frames/s. It exits non-zero when the demo does not finish or no score
  can be read (`bench.sh`: 2 timeout, 3 no score). `FULL=1` plays the whole demo. `BIG=1` uses the full-size view at high detail
  (3.2 frames/s: the emulated CPU is the limit there, not video). `bench.sh` takes `RUN`, `SHOW`,
  `UNTIL` and `ADD_C` (one or more `file:DOS path`) for other programs. The `sysmon:   graphics` line gives looks
  and lines drawn. Results in `PERFORMANCE.md`, "Graphics modes".

- **Speed experiments: `dos/bench.sh <label>`** flashes the current build with a floppy
  that starts Landmark 6.00 from `FDAUTO.BAT`, then saves an HDMI frame and serial log
  to `dos/out/bench/` and prints the scores it reads by OCR (`dos/tools/ocr.swift`). It
  needs no keyboard input. Log every experiment in `PERFORMANCE.md`, including the ones
  that did nothing. The board is left booting into Landmark; `build-image.sh` +
  `flash.sh` restore the normal system. OCR sometimes misses a line or reads a stale
  bar, so check the frame when a number looks odd.

- HDMI goes into a UGREEN capture card on this Mac:
  `imagesnap -q -w 1 -d "UGREEN 25773" out.jpg`.
- **The card needs 30–45 s after HDMI starts before it shows the picture.** Its logo,
  "No Signal", "Video Format Not Supported" and plain blue/black screens are the card's
  own status screens, not board output. Snapshot late (about 55 s after reset) and check
  the image rather than trusting an early frame.
- Serial log: open the port at 115200 with pyserial from the IDF Python env and pulse RTS
  to reset.
- tiny386's release tarball contains a browser (wasm) build; serving it locally with a
  floppy image and the same BIOS is a quick way to check a disk image boots before
  flashing.
