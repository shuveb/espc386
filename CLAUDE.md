# espc — tiny386 on the Olimex ESP32-P4-PC

Goal: run the tiny386 x86 PC emulator on an Olimex ESP32-P4-PC (ESP32-P4 rev v1.3,
32 MB PSRAM, 16 MB flash, HDMI via LT8912B, no WiFi), booting DOS from on-board flash,
with a disk manager (on-screen menu and web page) for floppy, hard disk and CD-ROM images, and
settings (picture size on HDMI, volume) changed from the same two places.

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
  - `build-bootsect.sh` → `storage_root/fat16bs.bin` and `fat32bs.bin` (FreeDOS's FAT16
    and FAT32 boot sectors, for the board's bootable hard disk images; committed, needs
    `nasm` to rebuild).
  - `tools/` — `mkfat16-test.sh` (host test of the image formatter), `scale-test.sh`
    (host test of the HDMI picture scaler), `panel-test.sh` (host test of the drive
    panel beside the picture; with a file name it also writes a picture of it), `settings-test.sh` (host test of the
    settings store, with a stand-in for NVS), `webapi-test.sh`
    (the HTTP API against a running board), `lbatest/` (a DOS program that checks
    sectors past 4 GB of a disk), `perfreport.py` (names for a profile taken with
    `PERF_DEBUG`), benchmark helpers.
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
`esp/main/lcd_hdmi_lt8912b.c`, `esp/main/hdmi_scale.c`/`.h`, `esp/main/drivepanel.c`/`.h`, `esp/main/settings.c`/`.h`, `esp/main/hostclock.c`/`.h`, `esp/main/wifi_none.c`, `esp/main/sysmon.c`, `esp/main/audiodbg.c`/`.h`, `esp/main/perfdbg.c`/`.h`, `esp/main/jit_mem.c`, `sljit/` (vendored), `esp/sdkconfig.olimexp4pc`, `esp/partitions_olimexp4pc.csv`,
`esp/tiny386_olimexp4pc.ini`, `esp/components/esp_lcd_lt8912b/`; the disk manager:
`esp/main/diskmgr.c`/`.h`, `overlay.c`, `imgfs.c`, `imgio.c`/`.h`, `mkfat16.c`, `dmsys.c`, `eth.c`, `web.c`,
`dmconsole.c`, `esp/main/www/` (the built web page, embedded in the firmware) and
`esp/web/` (its source).

Upstream files the port edits (re-check these after a pull):

- `esp/main/CMakeLists.txt` — extra source files, the `USE_FAST` option, `-O3` for the
  HDMI driver, `www/*.gz` embedded.
- `esp/main/idf_component.yml` — `espressif/mdns`.
- `ide.c`, `ide.h` — the CD-ROM drive (see "CD-ROM"): `ide_attach_cd()` without a
  file makes an empty drive, `ide_change_cd()` returns a result and takes NULL
  (eject), TEST UNIT READY and the READs answer "no medium" for an empty drive,
  `ua_reported` (a unit attention fails one command, not all until REQUEST SENSE),
  `nb_sectors` set for a CD. `ide_activity()` before each read and write of an image
  (`DISK_ACTIVITY_HOOK`: the drive panel's lights). `ide_change_hd()` and `spare[]`: attach, swap or detach a hard
  disk image while running; the block of `#define`s after the includes that sends its
  `fopen`/`fseeko`/`fread`/... to `esp/main/imgio.c` (image files past 2 GB).
- `pc.c`, `pc.h` — `pc_change_hd()`, `pc_change_cd()`, a CD drive with no file is
  attached empty (`cdc =`), `pc->fill_cmos`; `PC_STEP_COUNT` can come from the
  board header (4096 here); `cpui386_ram_dirty` set in `load_bios_and_reset()`.
- `i386.c` — `I386_STORED()`/`I386_STORED_ANY()` after its stores and OUTs (nothing
  unless `fast/fast.c` defines them). `i8257.c` — `cpui386_ram_dirty` set when DMA
  writes RAM (`FAST_PD`).
- `misc.c`, `misc.h` — `emulink_floppy_drives()` (`fd_always`: the BIOS is told both
  floppy drives exist even when empty, it only asks at boot), `emulink_floppy_is_size()`,
  attach closes the file on a bad size and aborts a transfer in progress;
  `DISK_ACTIVITY_HOOK` at the floppy read and write. `cmos_init()` also fills the
  CMOS bytes 15h/16h (base memory, 640 KB) and 17h/18h (extended memory in KB):
  upstream fills only 30h/31h, which SeaBIOS reads, and Windows 95 Setup stopped in
  "Analyzing Your Computer" with "Your computer has 0 bytes of memory" (SU0152;
  found 2026-12-07, Setup gets past that step on the board with the fix).
- `esp/main/i2s.c` — the audio task's stack from `AUDIO_TASK_STACK_CAPS`;
  `i2s_set_volume()` (the codec handle is a file-level variable for it); the
  `AUDIO_DEBUG` blocks.
- `adlib.c` — `audiodbg_opl()` in `adlib_write()` under `AUDIO_DEBUG`.
- `esp/main/dmconsole.c`, `esp_main.c` — `dm perf ...` and `perfdbg_init()` under `PERF_DEBUG`.
- `main.c`, `i386.c`, `Makefile`, `fast/` — the JIT: `USE_FAST=jit`,
  `TINY386_DUMP_SECS`, the `jv_nofuse` switch for `JIT_VERIFY`; when blocks are
  compared with their code again (see "Build and flash").
- `esp/main/storage.c` — `SD_SLOT` and `SD_PWR_GPIO` blocks; under `USE_DISKMGR` flash
  storage is always mounted (also with a card), 10 open VFS files (images do not count: `imgio.c`), `card = NULL` when the
  mount fails; `storage_sd_unreadable` and `storage_sd_format()` (a card with no
  file system, and formatting it as exFAT or FAT32); `storage_ff_path()`.
- `esp/main/wifi.c` — wrapped in `#ifndef NO_WIFI`.
- `esp/main/usb_input.c` — `fsls_only` under `#ifdef USB_HOST_FSLS_ONLY`; keys go
  through `KBD_EVENT` (to the overlay when it is open); `usb_task` stack from
  `SLOW_TASK_STACK_CAPS`.
- `esp/main/esp_main.c` — `sysmon_start()` and `settings_init()` calls; `REDRAW_NO_SLICE_DELAY`,
  `REDRAW_PARTIAL` and `REDRAW_DIRECT` blocks in `redraw()`; the `USE_DISKMGR` and
  `USE_ETH` blocks (`diskmgr_*` calls, `diskmgr_poll()` in the loop, `[esp]` network keys,
  `eth_start()`), `emu_clock_skip()` in `get_uticks()`, the `EXTMEM_FROM` blocks
  (see "Internal RAM").
- `vga.c` — in `vga_graphic_refresh()` the `VGA_GRAPHIC_FPS_CAP` block and the
  `VGA_LINES` blocks (changed-line drawing); `vga: mode` log line in `vga_refresh()`
  (`VGA_LOG_MODE`); the `VGA_RETRACE_HZ` block in the 3DAh read; font sum in `vga_text_refresh()` (redraw when the font changes);
  the cursor's cell is drawn only when the cursor changes;
  `vga_text_refresh()` passes the lines it drew on to the redraw callback
  (and does not call it when nothing changed) instead of always the whole screen;
  `VGA_PICTURE_HOOK` (both refresh functions tell the display driver which part of the
  buffer the video mode fills) and `VGA_GRAPHIC_FPS_VAR` (the cap read from a
  variable): see "Settings"; `perfdbg_mode()` beside the mode log line (`PERF_DEBUG`).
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
  this option to `esp/main/CMakeLists.txt`; it defaults to `jit` for `olimexp4pc` (since 2026-12-05; `y` before) and `n`
  for other boards, and CMake caches it per build directory. Pre-decoding gave no gain
  in Landmark on this board but is 5% faster than `y` in Doom (13.17 against 12.48
  frames/s, one run, 2026-12-02); it takes about 3 MB of the emulator's PSRAM pool, so
  `PSRAM_ALLOC_LEN` is 24 MB with `pd` and 20 MB otherwise. Measurements are in `PERFORMANCE.md`.
  **Since 2026-12-04 `pd` and `jit` are well ahead in Doom** (15.00 and 15.61 against
  13.01 for `y`), and `jit` is the default.
- **`pd`/`jit` keep decoded copies of code and must hear of every store to RAM.** The
  fast path's own stores check a map of code lines; tiny386's (`i386.c`) report
  through `I386_STORED`; anything else that writes the PC's RAM (a device doing DMA,
  a loader) must set `cpui386_ram_dirty`, and an OUT moves the epoch unless its port
  is on the list in `FAST_WROTE_OUT` (VGA, timer, interrupt controllers: devices
  that never write RAM). A new device that writes RAM without either runs stale
  code. After a change there, run the lockstep builds on the Mac (`make
  tiny386_headless USE_FAST=pd CFLAGS_="... -DFAST_VERIFY"`, `USE_FAST=jit` with
  `-DJIT_VERIFY`; delete `*.o` and `fast/fast.o` between variants).
- **No interrupt between `MOV SS`/`POP SS` and the next instruction** (`fast/fast_ops.h`):
  in a pre-decoded block `steps` is checked only at the block's end and may be below 0 at an
  instruction, so "run one more" must set `steps` to 1, not add 1. With `steps++` an interrupt
  got in after SMARTDRV's `pop ss` and its frame went into SMARTDRV's code: Windows 95 Setup
  hung or ran wild about every second run on `jit` (found 2026-12-06; 8 of 8 runs to "Setup
  Options" pass with the fix). Anything else that must not be followed by an interrupt needs
  the same care.
- Test options for the CPU cores, all off (`esp/main/CMakeLists.txt`): `-DJIT_VERIFY=1` and
  `-DFAST_VERIFY=1` (the lockstep checks, on the board: 7 and far more times slower),
  `-DPD_CHECK_STALE=1` (a block trusted as unchanged is compared with its code),
  `-DPD_TRACE=1` (a ring of the last 8192 blocks, interpreter instructions, interrupts and
  exceptions; printed by `dm trace`, on a 16-bit OUT to port 0, and in short on an invalid
  opcode or BOUND at a new place: read what ran before the first `X` line). The lockstep
  checks cannot see a wrongly timed interrupt; the trace found the one above.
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
  partition table, 0x10000 app, 0x3d0000 `bios.bin`, 0x3f0000 `vgabios.bin`, 0x400000
  `storage.bin`). `flash.sh` writes all 16 MB, which also clears the stored drive
  choices (NVS).
- After changing `sdkconfig.olimexp4pc`, or after building another board, run
  `idf.py -DBOARD=olimexp4pc reconfigure` first: a plain `build` does not copy it.
- The web page: `cd tiny386/esp/web && npm install && npm run build` writes
  `esp/main/www/*.gz` (committed, so the firmware builds without Node); then rebuild
  the firmware. `npm run preview` serves it against a mock of the board.

## Flash boot

The firmware mounts the 12 MB `storage` FAT partition at `/spiflash`; with no SD card it
reads `tiny386.ini` from there (with a card, from the card if it has one, else from flash). In the ini, a path starting with `/` is a file; a bare name
(`bios.bin`) is read from the flash partition of that name.

- `dos/storage_root/` is the content of that partition (ini + `freedos.img`);
  `build-image.sh` packs it with `wl_fatfsgen.py`. Keep file names 8.3.
- `freedos.img` is built by `dos/build-floppy.sh` from the official FreeDOS 1.4 boot
  floppy: installer removed, `FDCONFIG.SYS`/`FDAUTO.BAT` from `dos/floppy/` (keep them
  CRLF), plus programs from the FreeDOS package repository (list in the script,
  checksums in `dos/floppy/packages.sha256`). It loads HIMEMX and CTMOUSE at boot; about
  340 KB is free. It also loads the CD-ROM driver (UDVD2) and SHSUCDX: "CD-ROM".
  **The start screen** is `FDAUTO.BAT`'s: the drivers' lines are cleared, then an
  ESPC386 banner and what a user needs (the menu key, the web page, what is on A:, the
  benchmarks and games when C: has them, the CD drive's letter): 16 lines, so nothing
  scrolls off; keep it that way. `ESPC.COM` (`dos/floppy/espc.asm`, built with nasm by
  `build-floppy.sh`, in `\FREEDOS\BIN`) draws the banner (no arguments) and prints a
  line of text with colours (`{0E}`: a text attribute in hex) and the CD drive's letter
  (`{cd}`, asked of the CD-ROM driver). A bootable hard disk made on the board has the
  same screen from `dmsys.c`'s `FDAUTO.BAT` (plain text when the floppy it was made from
  has no `ESPC.COM`). The user's name for all of it is ESPC386, not tiny386. The Mac
  build of the emulator shows the screen as text: `TINY386_DUMP_SECS=25
  ./tiny386_headless <ini>` (colours not; checked 2026-12-07 with C: and a CD drive, and
  with neither; seen on the board the same day, colours too). To change the floppy, edit the script or `dos/floppy/`, then run
  `build-floppy.sh`, `build-image.sh`, `flash.sh`. For one-off edits use mtools
  (`mcopy -i`).
- `hd.img` (drive C:, 9.8 MiB, FAT12, about 258 KB free) is built by `dos/build-hd.sh`
  and is **not committed**: it holds Phil's Computer Lab DOS Benchmark Pack 1.6 without
  Quake (19 MB, too big) in `C:\DOSBENCH`, TOPBENCH 0.40c in `C:\TOPBENCH`, and four
  small games (Wolfenstein 3D and Supaplex went when the image shrank for the bigger
  firmware; they can be put on an SD card image) in `C:\GAMES` (shareware episodes, demos and freeware; list and start
  commands in `C:\GAMES\README.TXT`, sources in `dos/SOURCES.md`; Dangerous Dave has been
  played on the board, the others not yet tried). Run
  `build-hd.sh` once on a new checkout before `build-image.sh`, and again whenever
  `build-hd.sh` changes (a pull or merge does not rebuild the image: on 2026-12-03 the
  games were missing on the board for that reason). The geometry must stay
  16 heads / 63 sectors (what tiny386's IDE reports). The storage partition has about
  0.6 MB left after it.
- The board uses its own partition table, `esp/partitions_olimexp4pc.csv`: the app
  partition is 3840 KB (the firmware is 1.65 MB), upstream's 4 MB `vmlinux.bin`
  partition is dropped and `storage` is 12 MB at 0x400000. Booting a
  Linux kernel from a flash partition is therefore not available on this board.
- BIOS files come from tiny386's GitHub release, not built locally.
- Use FreeDOS, not MS-DOS: MS-DOS has no legitimate free download.

## Disk manager

`USE_DISKMGR` in the board header. `esp/main/diskmgr.c` holds which image is in A: B: C:
D: and the CD-ROM drive, the list of images and folders and the rules; three front ends go through it.
What the user sees is called **ESPC386** (page title, overlay title); the firmware,
and `tiny386.ini` keep upstream's name; the default host name is `espc386`
(`http://espc386.local`; mDNS names ignore case, so `ESPC386.local` is the same).

- **Overlay** (`overlay.c`): Ctrl+Alt+F12 on the USB keyboard pauses the PC and opens a
  text menu on HDMI (drives A: to D: and the CD-ROM drive, image picker, create hard disk image, settings, reset, back to the
  ini's drives, the web address). Keyboard only. The picker walks the card's folders
  (Enter or Right on a `<DIR>` line, Backspace, Left or `..` to go up); it only
  chooses: folders are made, moved and deleted from the web page or the console. The PC's clock does not count the
  pause (`emu_clock_skip()`).
- **Web page** (`web.c`, `eth.c`): `http://espc386.local` or the address the overlay
  shows, over the on-board Ethernet (DHCP, link-local after 15 s without a server, or
  `ip`/`netmask`/`gateway` in `[esp]` of the ini; `hostname`, `web = 0` there too).
  No login: anyone on the LAN can change disks. Besides what the overlay does it
  uploads (several files at once), downloads, renames, moves and deletes images, keeps
  them in folders (new, rename, move, delete with what is in it; several things
  selected at once), and reads, writes, renames and moves files inside images.
  The API is in `tiny386/esp/web/API.md`; keep it in step with `web.c` and the page.
- **Serial console** (`dmconsole.c`, `DISKMGR_CONSOLE`), for tests without a keyboard:
  `dm state`, `dm fd a|b <path>|-`, `dm hd c|d <path>|-`, `dm cd <path>|-`, `dm reset`, `dm defaults`,
  `dm create [FOLDER/]NAME.IMG <MB> empty|freedos` (the folder below `hdd`: `DOS/NEW.IMG`) (any size from 32 to 32768, not only the
  ones the menus offer), `dm mkdir <folder id>`, `dm rmdir <folder id>` (full ids: `hdd/DOS`; empty only),
  `dm move <from id> <to id>`, `dm format erase [exfat|fat32]` (an unreadable card
  only), `dm key ctrl+alt+f12 up down enter esc ...`
  (keys as from the USB keyboard), `dm type <text>\r`, `dm heap`, `dm set`,
  `dm set <key> <value>`, `dm set defaults` (the settings), `dm time ...` (see "Clock").

How it works, and what to keep in mind when changing it:

- Images are `*.img` in `/sdcard/FLOPPY` and `/sdcard/HDD`, and `*.iso` in
  `/sdcard/CDROM` (see "CD-ROM"; what is said below of `FLOPPY` and `HDD` holds for
  it too) (upper-case 8.3 names) plus
  the ones in flash (`/spiflash`, shown as built-in, read-only from the manager; the
  guest can still write to them).
- **Folders** under `FLOPPY` and `HDD`, up to 4 deep (`DM_MAX_DEPTH`), names 1 to 8
  upper-case characters without a dot (`diskmgr_folder_name_ok()`; a folder on the
  card in lower case is shown in upper case, one with a long name or a dot is not
  listed). `diskmgr_mkdir()` refuses the 65th; a list that is not everything on the
  card says so (`cut`, `truncated` in the API, a line on the page and in the picker). An image's id is `<top>/<folders>/<NAME>.IMG`, a folder's id the
  same without a name (`hdd/DOS`); the top folder decides floppy or hard disk, and
  nothing moves between the two. `diskmgr_list()` gives both lists (at most 160 images,
  64 folders; the folder list is the scan's queue). A claim on a folder covers all
  under it (`claimed_locked()`, `tree_in_use_locked()`), which is how a folder with an
  image in a drive, or one being made, is kept from moving or going. Deleting with
  what is in it (`remove_tree()`) removes every `*.IMG` and every folder the manager
  would show: a file that is no image stays, the folders it is in with it, the rest
  still goes, and the answer says so (`DM_ERR_FOREIGN`). The page asks for that only
  when it showed something in the folder, so a folder it took for empty is refused
  (409) rather than emptied.
  A drive's stored choice is a path: it does not follow a move, so an image in a drive
  cannot be moved (detach first).
- A floppy or CD change is live (DOS sees it on the next access). A hard disk change resets
  the PC: the BIOS reads disk geometry only at boot. The emulator task never yields,
  so other tasks hand it a request and it runs it between instructions
  (`diskmgr_pending`, `diskmgr_poll()`).
- Choices are stored in NVS (namespace `diskmgr`) and override the ini's
  `fda`/`fdb`/`hda`/`hdb`; "Back to the drives in tiny386.ini" clears them. A stored
  image that has gone missing falls back to the ini's image for that drive (empty only
  if that is missing too). A choice NVS did not take is reported (`DM_ERR_NOTSAVED`):
  the drive has changed, but not for the next start.
- An image in a drive cannot be deleted, overwritten, downloaded or browsed (409); an
  image being read or written from the web cannot be put in a drive. Browsing mounts
  the image with FatFs (`imgfs.c`, two slots) and lets go 5 s after the last use.
  An image being created keeps its claim until the last file is in (`IMGFS_OWNED`).
- Only `*.IMG` names are images (`*.ISO` under `cdrom`): listed, uploaded, created, or named in a request.
- **The time a drive's image takes is not on the PC's clock** (`imgio_fread()`/
  `imgio_fwrite()` in `imgio.c`, the calls `ide.c` makes, with `emu_clock_skip()`): the
  emulator stands still while the card reads or writes. With that time counted, a
  write longer than a timer tick (55 ms) left the next tick waiting when the guest's
  timer handler returned; SMARTDRV writes from that handler, so ticks nested until the
  DOS extender of Windows 95 Setup had no interrupt stack left ("Standard Mode: Stack
  Overflow" at the end of copying files, with stray 16-bit I/O on ports 0 and 1 in the
  log; a known weakness of DOSX in emulators). Found 2026-12-07: one Setup run with
  the fix copied all files and started Windows 95 from the disk. The PC's clock falls
  behind by the disk time until the next boot. The floppy (`misc.c`, stdio) is not
  covered.
- **`off_t` is 32 bits** (a `long` in this toolchain), so stdio and the POSIX calls
  stop at 2 GB in a file and `stat()` gives a wrapped size. **Image files therefore
  go through FatFs directly** (`imgio.c`: 64-bit offsets, FatFs's `FSIZE_t` with exFAT
  on): the emulator's disks (`ide.c`, by renaming its stdio calls), the image browser
  (`imgfs.c`), uploads, downloads and file sizes (`imgio_stat()`). Do not use
  `stat`/`open`/`lseek`/`fseek` on an image; `unlink` and `rename` are fine. (A
  floppy in a drive is still upstream's stdio in `misc.c`: it is under 4 MB.) A
  file open `IMGIO_RW` cannot grow, and nothing is read past its end: FatFs's own
  seek would lengthen it. A read or write of a drive's image that fails is an IDE
  error to the guest (`IDE_CHECK_IO` in `ide.c`; upstream carries on) and is logged.
- **Sizes.** The emulated drive has 28-bit sector numbers (no 48-bit LBA in `ide.c`):
  an image can be 128 GB less one sector (`DM_IMAGE_MAX`, 2^28 - 1 sectors). On an exFAT card that is the limit; on
  FAT32 a file stops at 4 GB less one byte, so images there are under 4 GB
  (`diskmgr_max_image()`, `sd.max_image`), and asking for more answers
  `DM_ERR_FAT32CARD` (413) with a text that says to format the card exFAT
  (`diskmgr_size_err()`; a card whose type could not be read answers `DM_ERR_IO`,
  not that). **exFAT is
  what the manager prefers**: the default when formatting, and the hints in the
  overlay and on the page say what each choice allows.
- With `IMGIO_SEEKS` (the emulator, the browser) `imgio.c` builds FatFs's cluster map
  of the file at open (`CONFIG_FATFS_USE_FASTSEEK`): without it a seek backwards
  walks the card's FAT from the file's start, about 1 MB of FAT in a 4 GB file on
  FAT32 with 16 KB clusters. A file in one piece (what create makes when the card has the gap, with
  `f_expand()`) needs a table of four words.
- One HTTP request carries under 4 GB (the server's content length is 32 bits), so
  bigger images are uploaded in parts (`?offset=&total=`, `web.c`; the page does it
  for anything over 64 MB, 32 MB a part). Between parts nothing is held: the bytes
  are in `UPLOAD.TMP`, the state in `parts` (lost at a restart: start again; dropped
  after 15 minutes without a part, by a timer that hands the work to the server's
  task). `offset` and `total` go together. "The name exists" answers 409 with
  `"code": "exists"`: the page offers to replace only on that, not on the other 409s.
- Replacing is done beside the old thing, then swapped: an image upload goes to
  `UPLOAD.TMP` and the old image steps aside as `UPLOAD.BAK` until the new one has its
  name; a file put into an image arrives as `~UPLOAD~.TMP` in the same folder (in
  place only when the image has no room for both). A broken upload leaves the old one.
  An `UPLOAD.BAK` found at start, or before the next swap, is an image that never got
  its name back: it is renamed `RESCUE0.IMG` (to 9) and `sd.error` says so
  (`diskmgr_rescue_bak()`), never deleted.
- **FatFs objects must be zeroed** (`FIL`, `FATFS`): with `FATFS_USE_DYN_BUFFERS`
  FatFs allocates the sector buffer only when the pointer in the object is NULL, and
  writes through a garbage pointer otherwise.
- New hard disk images are made by `mkfat16.c`, not `f_mkfs()`: 16 heads / 63 sectors
  in the partition table and BPB whatever the size (what this SeaBIOS passes on), LBA
  partition type past 504 MB, its own MBR code. Sizes 32 MB to 32 GB
  (`diskmgr_hd_sizes_mb`): **FAT16 to 2 GB** (`mkfat16()`; every DOS reads it up to
  504 MB, past that the partition is an LBA one and needs FreeDOS or MS-DOS 7),
  **FAT32 above** (4 GB and up in the menus; `mkfat32()`; FreeDOS, MS-DOS 7.1, Windows 95 OSR2 and later),
  with clusters big enough to keep each FAT at about 4 MB (4 KB at 4 GB to 32 KB at
  32 GB) and a valid FSINFO sector, so that DOS does not read the whole FAT to count
  free space. "Bootable FreeDOS" (`dmsys.c`) adds FreeDOS's boot sector from
  `/spiflash/fat16bs.bin` or `fat32bs.bin` (FAT32: also the copy at sector 6) and
  copies every file of `/spiflash/freedos.img` but `FDAUTO.BAT`, which it writes itself
  (the floppy's says A: everywhere). The floppy's `KERNEL.SYS` is the package's
  `KERNL86.SYS`, which has FAT32 support. `dos/tools/mkfat16-test.sh` builds the
  formatter on the Mac and checks every size with mtools and `fsck_msdos`, and the
  boot sector merge on the smallest and largest of each kind;
  `mkfat16-test.sh boot OUT` makes a bootable 9.8 MiB image the same way (boots on the
  board as `hd.img`, checked 2026-12-03).
- **The SD card** is FAT32 or exFAT, looked for once, when the board starts. Four
  states (`diskmgr_sd_state()`, `sd.state` in the API): none, ok, unreadable (the
  card answered but FatFs found no file system: `storage.c` tells the two failures
  apart by the mount's error, `ESP_FAIL`) and formatting. A card that mounts but cannot
  take the `FLOPPY` and `HDD` folders stays "ok" with `diskmgr_sd_error()` set: it is
  readable, so it must not be offered for formatting. An unreadable card is shown as such in the
  overlay and on the page, and can be formatted from both (and `dm format erase`),
  after a choice of file system and a confirmation: **exFAT, the default, or FAT32**
  (FAT16 on a card under about 1 GB). `storage_sd_format()` tries the mount once
  more, then brings the card up itself and calls `f_fdisk()` and `f_mkfs()` (IDF's
  `format_if_mount_failed` gives no say in the type), and mounts. **The mount's
  `ESP_FAIL` covers every `f_mount()` failure, a read error on a full card among
  them**, so before erasing `sd_make_fs()` mounts the card itself and goes on only
  when FatFs answers `FR_NO_FILESYSTEM`; anything else leaves the card alone, with
  the reason in `sd.error`. A card that mounts at the second try becomes "ok"
  unformatted, with a note there. A readable
  card is never formatted (409), so a FAT32 card that should become exFAT is
  formatted on a computer; the API wants `{"confirm": "erase"}` in the body, and
  takes `"fs": "exfat"` (the default) or `"fat32"`. The card's type is `diskmgr_sd_fs()`, `sd.fs`.
- `dos/tools/webapi-test.sh [http://address]` runs the API against the board (266
  checks with an exFAT card with 4.4 GB free, folders, moves and renames among them, and the settings, changed and put back: it also uploads, whole and in parts,
  creates, a bootable 4 GB FAT32 image among them, writes, breaks uploads on purpose
  and deletes; fewer without a card or on FAT32). It never formats: with a readable
  card the only format request with `erase` in it names a file system that is
  refused (400) before anything else; the real one goes out only when there is no
  card. It deletes its `ZZT*` images at the start and at the end, also when stopped. It puts the built-in boot
  floppy in A: for the run and gives A: and B: back what they held; the PC is reset
  at the end.
- Create and format run on tasks whose stacks come from RTC RAM (`job_task_start()`,
  main heap only as a fallback); see "Internal RAM" for what that forbids.

Checked on the board (2026-12-03): overlay menus, live floppy swap seen by DOS, hard
disk detach and attach with reset, choices kept over a board reset, defaults, Ethernet
with DHCP and mDNS, the web page, downloads, browsing and file download from a built-in
image, the error answers; with a 16 GB card: upload, create (empty and bootable
FreeDOS), files into an image, delete, a card image put in a drive (all through
`webapi-test.sh`).

After the code review of 2026-12-04 (RTC RAM stacks for create and format, the claim
kept through a bootable create, uploads replacing by rename, the `.IMG` rule):
`webapi-test.sh` with the 16 GB card, 81 of 81. **Not checked from that change:** the
run without a card, the overlay's network and SD card lines and its error messages,
`ide_change_hd()` reading the size first (no hard disk was swapped), and a failed NVS
save.

Big disks and exFAT (2026-12-04), on a 16 GB exFAT card: `webapi-test.sh` 104 of 104;
a bootable 8 GB image made on the board (FAT32) boots FreeDOS from C:, which reports
8191 MB; `dos/tools/lbatest` run there writes sectors at 5.7 GB, 4 GB below (where
an offset cut to 31 or 32 bits would land) and 2 GB below, and reads each back right
(`LBATEST ABC OK`);
the overlay's main menu and create dialog; Doom unchanged (`PERFORMANCE.md`).
After the review of that change (2026-12-04: a card is erased only on
`FR_NO_FILESYSTEM`, `UPLOAD.BAK` rescued, IDE errors on failed image I/O, the
`exists` code, the parts time-out): `webapi-test.sh` 112 of 112 (give it the board's
address: `espc386.local` resolves, but curl on this Mac waits 5 s a request for an
IPv6 answer the board does not give, so test by IP), FreeDOS
boots and lists `C:\GAMES`. Not exercised: a failing card (the IDE error path, the
refusal to format a card that reads badly), a rescue of `UPLOAD.BAK`, the 15 minute
time-out.
**Not checked from that change:** formatting a card, as exFAT or FAT32 (there was no
unreadable card: only the refusals, and the page against the mock); an upload over
64 MB from the page to the board (the parts protocol was run by `webapi-test.sh` with
a floppy in three parts, and the page against the mock); any image over 8 GB, and
one upload over 4 GB; a FAT32 card (the 4 GB refusals); an image in many pieces
(the cluster map's second, bigger allocation).

Folders and several uploads at once (2026-12-04), on the 16 GB exFAT card:
`webapi-test.sh` 187 of 187 (folders four deep, upload and create into a folder,
image and folder moves and their refusals, rename and move inside an image, an image
in a folder held by drive B:, recursive delete); the overlay's picker walked
`FLOPPY\ZZTDIR\SUB` and put the image there in B: (`dm key`, HDMI snapshots); the
page's own tests against the mock (`npm run test:e2e`, 346 checks). After the review of
that change and a full flash: the page in a browser against the board (new folder,
two files uploaded at once into it, both moved, folder and image renamed, a file
moved and renamed inside the image, the image put in B: from the drive picker), DOS
reading that floppy in B:, the 65th folder refused, `dm mkdir`/`move`/`rmdir`
(`dm move` overflowed the console task's 3 KB stack: it is 6 KB now, 3 KB stay free),
`espc386.local` resolving. **Not checked from that change:** a hard disk image in a
folder booted from, a folder with a foreign file in it deleted on the board
(`DM_ERR_FOREIGN`: only the page against the mock), a read-only image deleted, more
than 160 images, a list that is cut.

**Also not checked:** DOS reading an image from the card that it did not boot from,
and game pacing after the overlay closes.

## CD-ROM

The PC always has one ATAPI CD-ROM drive, the master of the second IDE channel
(`DM_CDROM`, drive `e` in NVS and the API; where `hdc`/`cdc` of the ini is). It is
tiny386's own emulation (`ide.c`), which the port made usable with no disc and with
discs changed while running.

- **A disc is one file**, `.ISO` or `.BIN`, in `/sdcard/CDROM`, with
  folders like `FLOPPY` and `HDD` (id `cdrom/GAMES/QUAKE.ISO`): a plain image
  (2048-byte sectors) or a **raw dump** (2352-byte sectors: the BIN of a BIN/CUE, a
  CloneCD IMG). The drive tells the two by the file's first sector, not its name
  (`bf_cd_detect()` in `ide.c`: the sync bytes, then Mode 1 with the data at byte 16
  or Mode 2 XA at byte 24, by the mode byte and by where "CD001" is in sector 16),
  and reads a raw dump as it is: nothing is converted. **No cue sheet is stored or
  needed, there is no folder per disc, and audio tracks do not play** (the drive has
  no CD audio: of a disc with music the data works; the user decided on this,
  2026-12-05). No CISO on the board (needs zlib). A size is a CD's when it is whole
  2048-byte or whole 2352-byte sectors, 17 at least (`diskmgr_cd_size()`); a file
  that is only the second must begin with the sync bytes to go in the drive
  (`cd_file_ok()`, 400), and nothing else in the file is looked at. The page takes a
  `.bin` with or without its `.cue`, and a CloneCD `.img`, which it knows by the sync
  bytes (`esp/web/src/lib/cdimage.ts`); a cue is only read for a warning about audio
  tracks and to pick the data track's file. The image file limit is the card's (4 GB on FAT32), as for hard disks.
  None are built in.
- **The extension goes with the top folder**: `.ISO` or `.BIN` under `cdrom`, `.IMG` under
  `floppy` and `hdd` (`diskmgr_kind_name_ok()`); the other one is not listed, not
  taken (400) and counts as a foreign file when a folder is deleted. Nothing moves
  between the three tops.
- **A disc change is live**, like a floppy: `pc_change_cd()` swaps the file, the
  drive reports "medium changed" once and the guest reads the new disc. No reset.
  Ejecting leaves the drive there, not ready.
- **The drive has no letter of its own.** DOS gives it the first free one (D: with
  one hard disk partition), so the overlay says `CD:` and the page "CD-ROM"; `e` is
  only its key.
- **FreeDOS**: `UDVD2.SYS /D:ESPCD001` in `FDCONFIG.SYS` and `SHSUCDX.COM
  /D:?ESPCD001 /~+ /Q+` in `FDAUTO.BAT` (both on the floppy, packages `drivers/udvd2`
  and `base/shsucdx`). A bootable hard disk made on the board gets the same: the
  floppy's files are copied, and `dmsys.c`'s own `FDAUTO.BAT` has the SHSUCDX line.
  UDVD2 prints "BAD Controller at I-O address 0000h" at boot: the emulated PIIX3 has
  no bus-master DMA; it then uses PIO, which works.
- **UDVD2 never sends REQUEST SENSE**: it reads the sense key from the error
  register. Upstream (like old QEMU) failed every command with "unit attention"
  until a REQUEST SENSE came, so after a disc change DOS said "drive not ready" for
  ever. Now the attention fails one command (`ua_reported` in `ide.c`).
- The ini's `cdc = /path.iso` is the disc the drive starts with ("Back to the
  drives in tiny386.ini" returns to it); `hdc = ...` (a third hard disk) takes the
  drive's place and the manager shows it as fixed. `cda`/`cdb` still make C: or D:
  a fixed CD drive, as upstream.
- A CD image cannot be looked into from the web (`DM_ERR_NOFS`, 400): `imgfs.c` is
  FAT only.
- Console: `dm cd <path>|-`.

Checked on the board (2026-12-05, 16 GB exFAT card): FreeDOS from the floppy and
from a bootable 32 MB image made on the board finds the drive (`D: ESPCD001`); an
ISO uploaded from the API, put in while DOS runs, listed and a 1 MB file copied off
a second disc byte for byte (MD5); eject gives "drive not ready"; the disc is kept
over a reset; the overlay's `CD:` line and picker; the `jc4880p443` build (before
the raw dumps came in). Raw dumps: a 104 MB Mode 1 BIN of a real CD uploaded as it
was (4 minutes: 0.4 MB/s), a file copied off it byte for byte, Wolfenstein 3D started
from it and from a small ISO; a made-up Mode 2 dump listed; a `.BIN` without sync
bytes refused by the drive; `webapi-test.sh` 261 of 261; the page's tests against
the mock (588 checks).
**Not checked:** the page in a browser against the board (only the mock, and the API
by script), the page's bin/cue drop against the board, a real Mode 2 (CloneCD) dump, an image
of several hundred MB (upload in parts, read speed), one over 4 GB, booting from a CD (SeaBIOS lists the drive; the boot order tried floppy
then hard disk), other guests (Windows 9x/NT) and their media-change handling, MSCDEX
or other DOS drivers, `cdc`/`hdc` in the ini, a card without a `CDROM` folder that
is write-protected.

## Settings

What the user changes while the PC runs, from the overlay ("Settings..."), the web
page's Settings tab and `dm set` on the console. `esp/main/settings.c` holds them (a
table of key, label, help text, values; `settings.h`): **a new setting is an id in
`settings.h`, a line in that table and a case in `apply()`**, and the overlay, the API
(`GET`/`POST /api/settings`, `API.md`) and the page show whatever the table has. Add it
to the page's mock too (`esp/web/mock/api.mjs`, `SETTINGS`: the help texts are copied
there) and to `API.md`'s sample. The table is checked when the board starts
(`check_table()`: a mistake aborts with its place in the log), and the overlay's page
has room for `SET_HELP_LINES` (7) lines of help under the list: a build fails when
more settings leave less. A list's value is its place in the list and that is what
NVS holds, so lists grow at the end only. Stored in NVS
(namespace `settings`), read by `settings_init()` after `diskmgr_init()`.
`dos/tools/settings-test.sh` builds `settings.c` on the Mac against a stand-in NVS
(defaults, steps, parsing, storing, a store or a codec that fails).

| Key | Values | Default | What |
|---|---|---|---|
| `scale` | `1x`, `4:3`, `square` | `1x` | Picture size on HDMI |
| `filter` | `sharp`, `smooth` | `smooth` | How a scaled picture is made |
| `gfx_fps` | 5 to 30 | 10 | Looks at a graphics picture a second (`VGA_GRAPHIC_FPS_CAP` is the default) |
| `volume` | 0 to 100 | 80 | ES8311 output; 0 mutes |
| `panel` | `off`, `on` | `on` | The drive panel left of the picture ("Drive panel") |

Rules, and what to keep in mind:

- **Every setting is in force at once**, without a PC reset. One that cannot be
  (memory size, CPU) would need its own handling; none is there yet.
- **The picture is never stretched out of shape.** `1x` is the picture as before
  (800x600 buffer, a pixel for a pixel, centred). `4:3` scales the video mode's part of
  the buffer to 960x720, the shape a PC monitor gives every mode. `square` scales it as
  far as it goes with the shape of the picture as vga.c draws it (640x400 to 1152x720,
  720x400 text to 1280x711, 640x350 to 1280x700: the width stops those two; with the
  drive panel on they are 1192x662 and 1192x651, see "Drive panel"). vga.c
  draws 320x200 and 640x200 modes as 640x400, so `square` gives a 640x200 mode
  pixels twice as high as wide. Do not add a size that fills the frame by changing
  the shape.
- `settings_set()` puts a value in force; `settings_save()` writes NVS. The overlay
  saves when its settings page is left, so that a held key does not write flash at
  every step (a flash write can delay the HDMI frame interrupt: "Blue flashes"). The
  API and the console save with every request; the page sends a slider once it rests.
  A value the sound chip did not take is `SET_ERR_DEVICE` (500 from the API, a
  message in the overlay); the value is the setting's all the same.
- Scaling is `hdmi_scale.c` (no IDF in it; `dos/tools/scale-test.sh` builds it on the
  Mac and checks every mode's size, that every size from 160x100 to 800x600 gets a
  place the scaler takes, both filters against a floating-point reference, and that
  pushing only changed parts gives the same frame as pushing all). vga.c
  tells the driver where the video mode's picture is in the 800x600 buffer
  (`VGA_PICTURE_HOOK`, `lcd_set_picture()`); `lcd_draw_lines()` maps the changed lines
  and columns to the part of the frame they reach. `smooth` is area averaging with
  weights in 32nds (a destination pixel is the mean of what it covers: even widths,
  no blur inside a pixel), `sharp` is nearest pixel.
- **A new view is taken up only by the task that draws** (`lcd_view_sync()`): the
  display task before each refresh and when vga.c reports another picture size
  (`lcd_set_picture()`), or the overlay (in `show()` and on its settings page) while
  it keeps the display task out. It clears the frame and everything is drawn again
  (the display task: `pc->full_update = 2`; the overlay pushes its whole buffer).
  Other tasks only say what they want (`lcd_view_set()`). **The clear is flushed 16
  lines at a time** (`hdmi_clear()`): the cache write-back runs with interrupts off,
  and the whole frame in one call could hold up the frame interrupt ("Blue
  flashes"). A size the scaler cannot do, or no memory for it, shows the picture 1:1,
  logs it once and says so in `lcd_view_describe()`.
- The overlay's window lies in the 800x600 buffer, so a scaled view must have it on
  show: `lcd_view_hold()` makes the view the whole buffer while the menu is open if
  the video mode's picture does not contain the window (512x352: 400-line text,
  640x400 and 640x480 contain it; 640x350, 350-line text and anything smaller do
  not, and are shown smaller while the menu is open).
- Scaled pictures cost more driver time, in proportion to the pixels written to the
  PSRAM frame buffer (2.25 times for 640x480 at `4:3`). **Not measured** (the user
  asked for no benchmarks, 2026-12-04): Doom with `4:3` or `square`, and `gfx_fps`
  above 10. `bench.sh` and `doombench.sh` do not write NVS (only `flash.sh` does), so
  they run with the stored settings: `dm set defaults` before a benchmark.

Checked on the board (2026-12-04, after the review of this change): `scale` 1x, 4:3
and square in text mode and in Windows 3.11's 640x480, both filters, changed from
the API, the console, the overlay and the page in a browser; values kept over a
reset; the overlay's menu and settings page in scaled views, its "Now:" line
following a change at once; `webapi-test.sh` 211 of 211; `scale-test.sh`,
`settings-test.sh`, the page's tests against the mock (389 checks). Late HDMI
frames: none in 30 view changes in a row (each with an NVS save), none in 110 s idle
in `1x` and 110 s in `4:3`. One late frame now and then at other times (at 2.8 s
after reset on most starts; once at 11.6 s, 15.9 s, 60.7 s and 80.2 s in five
runs, the last in an idle stretch): not tied to a view change, not looked into.
**Not checked:** the volume by ear (also 0 at start), a 320x200 game or a switch
between text and graphics in a scaled view, the overlay over a mode smaller than
its window (the `lcd_view_hold()` path), a view changed from the web while the
overlay is open, a codec or NVS failure on the board (`settings-test.sh` only), no
memory for the scaler.

## Clock

The emulated PC has no clock of its own: its CMOS clock gives the board's time whenever
it is read (`misc.c`, `cmos_update_time()`, upstream), and the board has no battery, so
its time starts at 1970 at every power-up. `esp/main/hostclock.c` (`USE_HOSTCLOCK` in
the board header, needs `USE_ETH`) sets the board's clock; the emulator is not changed.

- **Three sources**, the better one wins: network time (SNTP: the server the DHCP
  server names, then `ntp` in `[esp]` of the ini, `pool.ntp.org` by default; `ntp = 0`
  turns it off; asked at every address the board gets and once an hour), the web page
  (`POST /api/time`, sent at every page load; the time is not taken once network time
  has arrived), and the time last stored in NVS (namespace `clock`), which a power-up
  starts from. A reset that is not a power-up keeps the time.
- **The board's clock runs in local time** (no time zone is set in the C library): DOS
  and Windows 9x expect local time in the CMOS clock, and FatFs dates files with it.
  Network time is UTC, so `hostclock.c` keeps an offset (minutes east of UTC, stored):
  the page sends the browser's with every load, also when network time rules, and
  `dm time zone <minutes>` sets it. **Nothing knows of daylight saving**: the offset
  is the last one told, so it follows a change only when the page is opened again.
  A board that has never seen the page gives the PC UTC.
- **DOS and Windows read the clock when they start**, and network time arrives a few
  seconds after the PC has started (Ethernet starts after the BIOS is loaded: "Internal
  RAM"), so the first boot after a power-up can still get the stored time: right on the
  date unless the board was off for long, wrong by the time it was off. A PC reset
  after that has the right time. Not done: holding the PC back until the time is there.
- A date set in the guest (`DATE`, the Windows clock) does not last over a PC restart:
  the CMOS clock is the board's, whatever is written to it (upstream).
- `sntp_sync_time()` in `hostclock.c` replaces lwIP's weak one and runs in the TCP/IP
  task, which has little stack: it logs nothing and writes no flash. Storing is handed
  to the web server's task by a timer (`hostclock_changed()` in `web.c`; a socket call
  from the TCP/IP task would wait for itself), so without the web server (`web = 0`)
  network time is not stored. It is stored at every sync, once an hour: an NVS write
  ("Blue flashes").
- `GET /api/state` has `clock` (time, source, offset); the page's Settings tab shows
  it. Console: `dm time`, `dm time 2026-12-07T07:15:00` (also over network time, until
  that comes again), `dm time zone 330`. The overlay does not show the clock.
- `sdkconfig.olimexp4pc`: `LWIP_DHCP_GET_NTP_SRV`, two SNTP servers, no start-up delay.

**Not checked on the board (built 2026-12-07, not flashed: the board was busy):**
everything: SNTP with and without a server from DHCP, the offset, the stored time after
a power-up, what DOS and Windows 9x show, the `dm time` commands, the new checks in
`webapi-test.sh`, late HDMI frames at the hourly store. Checked: the firmware builds,
the page's tests against the mock (605 checks).

## Drive panel

The top left corner of the HDMI frame, in the black bar left of the PC's picture, shows
the drives (the `panel` setting, on by default; off gives the plain black bar): an
"ESPC386" mark, then for A:, B:, C:, D: and the CD drive a small drawing (floppy, hard
disk, CD), the letter ("CD" for the CD drive), a green light for reads and a pink one
for writes (the CD drive: read only), and the name of the image in the drive. Floppy
and CD drives are always shown (an outline and "empty" with nothing in them), a hard
disk only when it has an image. A drive the ini fixed is drawn as what it is
(`diskmgr_drive_media()`: a CD as C: with `cda`, a hard disk labelled "HD" in the CD
drive's place with `hdc`); a fourth IDE drive (`hdd`) is not the disk manager's and is
not shown.

**How it has to look** (the user's words, 2026-12-05, after seeing a first version
that was twice the size, in the VGA font, grey, and in the middle of the bar's
height): small; thin small letters; in the top left corner, not centred; a dark
background but bright on it, "something like the Monokai theme", not dull. So: 88
columns wide, 40 lines a drive, a 5x7 font of its own, Monokai's colours on black,
round shapes and slanted lines with soft edges (`capsule()`: the user asked for
anti-aliasing).

- `drivepanel.c` draws (no IDF in it: `dos/tools/panel-test.sh` builds it on the Mac,
  checks that it writes only its strip, that drawing what changed gives the same frame
  as drawing all, and with a file name writes a PPM to look at). It draws straight
  into the RGB888 frame, only what differs from what is there: a light is 3 lines.
- `lcd_hdmi_lt8912b.c` feeds it (`lcd_panel_poll()`): the images from the disk manager
  twice a second, the lights from counters that `ide.c` and `misc.c` bump at every
  read and write of an image (`DISK_ACTIVITY_HOOK` in the board header,
  `disk_activity()`; unit 0 to 4 are the disk manager's drives). A light stays on
  120 ms after the last access (`DPANEL_LED_MS`), so one sector can be seen.
- **Only the task that draws calls `lcd_panel_poll()`**, as with `lcd_view_sync()`:
  the display task after each refresh, the overlay in `show()` and while it waits for
  a key (`getkey()`: or a light would stay on, the PC being paused). Its flushes are 16
  lines at a time ("Blue flashes"). A cleared frame (`hdmi_clear()`) must be followed
  by `dpanel_forget()`.
- The strip is the frame's first 88 columns (`DPANEL_W`); the bar is 240 wide in `1x`
  and 160 in `4:3`. **In `square` a picture that would leave under 88 is fitted into
  the 1192 columns right of the strip** (`hdmi_scale_fit_beside()`): 640x400 is still
  1152x720, 44 columns right of the middle; 720x400 text is 1192x662 and 640x350
  1192x651. With the panel off they are as before. The shape is kept either way.
- The settings page of the overlay has no spare row now (the static assert in
  `overlay.c` fails with a sixth setting): give up one of its blank rows, or raise
  `ROWS`, which makes the window higher than the 512x352 the `lcd_view_hold()` rule in
  "Settings" is written for.
- What cannot be shown is logged once, not drawn: a bar under 88 columns, more drives
  than fit (`dpanel_update()` returns -1), disk activity of a unit that is none.

Checked on the board (2026-12-05, the first, bigger version; exFAT card, C: a 4 GB
image, a CD image in the drive): the panel in `1x`, `4:3` and `square` in text mode,
`square` with the panel off (text 1280x711 again) and on; the image names, a CD put in
showing within a moment; the lights, in HDMI snapshots and by the user's eye: C: read
during `dir c: /s`, A: write and read during a copy to the floppy, the CD's read while
booting from it; the overlay's menu over a `square` view with the panel beside it;
`dm set panel off|on`; `webapi-test.sh` 265 of 266 (the one: `freedos.img` differs,
because the test before it had written to the flash floppy). Late HDMI frames: none in
`dir c: /s` and in idle with the panel on.
**Writes to the flash floppy make HDMI frames late**, 20 to 30 of them for one copied
file, gaps up to 78 ms (what "Blue flashes" expected of flash writes, now measured):
the same with the panel off (27 and 6 for a copy and a delete, against 23 and 9 on),
so it is not the panel.
The small Monokai version, the same day: the panel in `1x`, `4:3` and `square` in
text mode and beside Doom's graphics; lights (C: read while Doom loads, A: read at
boot, in HDMI snapshots: a lit bar is small, sample its place rather than look); no
light left on when the overlay opens in the middle of `dir c: /s`; a floppy put in B:
from the API while the overlay is open shows in the panel at once; the panel turned
off and on from the overlay's settings page and from the API; Doom 15.82 and 15.72
frames/s with the panel on (15.61 and 15.71 before it: `PERFORMANCE.md`), no late
HDMI frame in the second run.
**Not checked:** the page in a browser turning the panel off (the API call it makes
was; the page against the mock); a floppy changed from the overlay's picker while
watching the panel; `cda`/`hdc` in the ini; `webapi-test.sh` since the panel became
88 columns (its sizes changed: 1192x662).

## Internal RAM

The 512 KB L2 cache leaves 256 KB of internal RAM, and the firmware's own code and data
take most of it: the heap that drivers can use for DMA is about 100 KB, with 31 KB of
RTC RAM and 7 KB of TCM besides. It ran out when Ethernet came in (symptoms: `pc_new`
assert at boot, "no mem for RX DMA buffers", USB "EP Alloc error"). What keeps it
working, all of it needed:

- `SPIRAM_USE_MALLOC`: `malloc()` can fall back to PSRAM. `app_main()` and `pc_main()` set the size
  from which it prefers PSRAM (`heap_caps_malloc_extmem_enable()`): 4096 during
  start-up (the FAT mounts' caches), 128 KB while `pc_new()` runs (the
  emulator's own state must stay in internal RAM; a `WARNING: emulator state is in
  PSRAM` line is printed if it did not), 256 afterwards (network, web server).
- mDNS memory and task in PSRAM; USB transfer buffers in PSRAM
  (`USB_HOST_DWC_DMA_CAP_MEMORY_IN_PSRAM`); Ethernet with 10 receive and 5 transmit
  buffers. `SPIRAM_MALLOC_RESERVE_INTERNAL` stays small (16 KB): the Ethernet MAC's
  buffers come from the main heap, and a bigger reserve only takes that away.
- **Ethernet starts after the BIOS is loaded** (`BIT2` in `esp_main.c`). Reading the
  BIOS from flash into PSRAM borrows about 16 KB of the main heap for a moment; when
  the MAC allocated at the same time it failed on some boots and not on others
  ("no mem for TX DMA buffers" with 25 KB shown free).
- Stacks of tasks in no hurry (web server, sysmon, console, `usb_task`, imgfs) come
  from RTC RAM (`SLOW_TASK_STACK_CAPS`). RTC RAM is slow: the audio task took 30% of a
  core with its stack there, so it uses the TCM (`AUDIO_TASK_STACK_CAPS`).
- A 256 KB L2 cache would free 256 KB but costs Doom 6% (11.76 against 12.56 frames/s).

**Do not read or write the SD card with a buffer on a task's stack.** A task made
with plain `xTaskCreate` gets its stack from RTC RAM when the main heap has no block
that big, and the SD driver fails on a whole-sector transfer straight into RTC RAM or
TCM (`sdmmc_read_blocks failed (0x106)`: the cache sync it does first refuses memory
outside the cache). Buffers from PSRAM go through the driver's own buffer and work
(`dmsys.c`, found when the first bootable image was made on the board).

`sysmon:` prints internal heap and "internal for DMA" (the main heap, what drivers
get) every 10 s: about 27 KB and 11 KB free with everything running; the lowest
internal heap seen under three downloads at once was 11 KB. Flash reads into PSRAM
borrow from the same heap, so a figure taken once says little: look at `min`. New
code should allocate from PSRAM (`heap_caps_malloc(..., MALLOC_CAP_SPIRAM)`) and give
new tasks a stack from `SLOW_TASK_STACK_CAPS` unless they are time-critical.

## HDMI: constraints found on the hardware

All of these fail silently (no error, link comes up, no picture), so treat them as fixed:

- **LT8912B I2C at 100 kHz.** The bus is shared with the ES8311 codec and created in
  `esp/main/i2s.c` with a glitch filter; at 400 kHz on that bus the bridge's register
  writes are corrupted.
- **The DPI frame buffer must be RGB888.** RGB565-in/RGB888-out conversion in the DSI
  bridge gives a solid blue screen. The emulator renders RGB565 800x600 into its own
  buffer; `lcd_draw_lines()` (`lcd_draw()` on the old slice path) in
  `lcd_hdmi_lt8912b.c` converts and centres it in 1280x720, or scales the video mode's
  part of it up (the `scale` setting, see "Settings").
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
  emulator over 10%. Graphics modes are looked at at most `VGA_GRAPHIC_FPS_CAP` (10;
  the `gfx_fps` setting changes it while running)
  times a second, and only lines whose video memory changed are drawn and pushed
  (`VGA_LINE_TRACK`; its buffers come from the PSRAM heap, `malloc()` here only has
  the internal heap; each line is drawn from the kept copy of its bytes). Without
  it Doom is 23% slower.
- **The vertical retrace at port 3DAh follows the clock** (`VGA_RETRACE_HZ` 70, board
  header). Upstream moves it on in `vga_step()`, which is called per slice drawn;
  with little drawn it came about 25 times a second and games that wait for it
  (Dangerous Dave) ran in slow motion. Doom's timedemo does not show this: check
  game pacing by hand after video changes.
- **A brief blue flash of the whole screen is a frame interrupt that came late**; see
  "Blue flashes" below.
- The LT8912B only gets a software reset, so its registers survive ESP resets; status
  readbacks can be stale from the previous firmware. Its register readback is unreliable
  in general.
- `esp/components/esp_lcd_lt8912b` is Olimex's modified copy of the Espressif driver, not
  the registry version.

### Blue flashes

A flash of the whole 1280x720 picture to blue for a frame or two (not only the
emulator's part), seen on the capture card. Mechanism: the IDF DPI driver
(`esp_lcd_panel_dpi.c`, `mipi_dsi_dma_trans_done_cb`) restarts the read-out of the
frame buffer from its DMA interrupt, once a frame, on core 0. The vertical blanking
is 21 lines, 0.47 ms. When the interrupt is held off for longer than about that, the
read-out starts late and two frames go out broken. The driver's underrun message
does not appear and no frame is lost in the count.

How to see it: the `sysmon:   hdmi` line gives the shortest and longest time between
two frame interrupts (16.6 to 16.75 ms when all is well) and counts the late ones
(over 17.2 ms, `HDMI_LATE_US`); each late one gets a line with its time since start,
which is what to match against whatever else the log shows then. A pair of gaps that
add up to three frames (say 19 and 31 ms) is one event. Watch this figure rather than
the screen: the flashes are too rare and short to bisect by eye (tried 2026-12-04:
six builds, and the conclusions were wrong).

What can hold the interrupt off, and has to be kept short:

- **A critical section on core 0** (interrupts are off in it): FreeRTOS calls that
  walk every task under the kernel lock (`uxTaskGetSystemState()`, `vTaskList()`,
  `vTaskGetRunTimeStats()`: on two cores they read every task's stack inside it),
  heap calls that walk a heap under its lock (`heap_caps_get_info()`,
  `heap_caps_get_largest_free_block()`, `heap_caps_print_heap_info()`,
  `heap_caps_check_integrity*()`: the time grows with the number of blocks), a
  `portENTER_CRITICAL` around a loop.
- **The same on core 1** when core 0 then needs that lock in an interrupt: the tick
  interrupt on core 0 waits for the kernel lock with interrupts off.
- **Slow memory makes any of these long.** RTC RAM costs about a microsecond a byte:
  a task whose stack is there (`SLOW_TASK_STACK_CAPS`) runs every function call
  slowly, so a lock that is 0.05 ms from a normal stack was 0.5 to 1.1 ms from
  sysmon's. Do not hold a lock or keep interrupts off in such a task; hand the
  locked part to a task with a normal stack (`esp_ipc_call_blocking()`, as
  `sysmon_snapshot()` does).
- **Flash writes and erases** (from the source, not measured here): the DMA interrupt
  is not in IRAM (`CONFIG_DW_GDMA_ISR_IRAM_SAFE` and `CONFIG_LCD_DSI_ISR_CACHE_SAFE`
  are off), so it waits while the flash cache is off: NVS saves, writes to
  `/spiflash` (the guest writing the flash floppy or `hd.img`). A sector erase takes
  tens of milliseconds. If flashes turn up during such writes, those two options are
  the first thing to try.
- **A long interrupt handler on core 0** at the same or a higher priority.
- Not this: PSRAM bandwidth (the underrun message would show), the SD card, the
  Ethernet cable, where the audio task's stack is.

Found 2026-12-04: sysmon's `uxTaskGetSystemState()` took 2 to 8 ms once the disk
manager's tasks had stacks in RTC RAM, a flash every 10 s or so. `sysmon_snapshot()`
replaces it: handles under the lock (0.04 to 0.07 ms), figures and stacks outside.
With it, 0 late frames in 18 reports under ping flood and HTTP load. Sysmon still
calls `heap_caps_get_largest_free_block()` twice a report; that has shown no late
frame, but it is the first suspect if the heaps get many more blocks. Late frames in
the first 9 s after reset were seen on some starts and not on others; not looked into.

When HDMI misbehaves, suspect I2C integrity and colour format before DSI timing. Olimex's
demo source (`OLIMEX/ESP32-P4-PC`, `SOFTWARE/ESP-IDF/p4_board_demo`, builds on 5.5.5) is the
known-good reference; its `bsp_display_new()` is the function to bisect against.

## Other board specifics

- No WiFi coprocessor: `NO_WIFI` compiles `wifi.c` out and `esp_hosted` is disabled in
  sdkconfig (it auto-initialises at boot otherwise). The guest has no network; bridging
  the emulated NE2000 to the on-board Ethernet is not done.
- Ethernet (`USE_ETH`, `eth.c`) serves the disk manager's web page only. Internal EMAC
  with the on-board PHY: address 1, reset GPIO51, MDC GPIO31, MDIO GPIO52, 50 MHz RMII
  clock in on GPIO50 (IDF's default RMII data pins).
- All four USB-A ports are behind a high-speed hub (`CONFIG_USB_HOST_HUBS_SUPPORTED`).
  The IDF hub driver has no transaction translator support, so FS/LS devices (every
  keyboard and mouse) behind it are rejected with "Connected device is FS, transaction
  translator (TT) is not supported". `USB_HOST_FSLS_ONLY` in the board header makes
  `usb_input.c` install the host with `fsls_only`, so the hub itself runs at full speed.
  With that, a keyboard/mouse dongle enumerates (both HID interfaces connect).
- microSD is SDMMC slot 0 with card power on GPIO45 (low = on). With no card the log shows
  `sdmmc_init_ocr ... 0x107` at boot; that is normal.
- The USB keyboard works in the guest. Not yet verified on hardware: mouse movement in
  programs, audio, SD card, writes to the flash floppy. CTMOUSE loads and
  finds the emulated PS/2 mouse.

## Testing on the board

- **Resource monitor:** `esp/main/sysmon.c` prints `sysmon:` lines on the serial console
  every `SYSMON_PERIOD_MS` (10 s, board header): CPU per task as a percent of one core,
  stack headroom, internal and PSRAM heap, a `video` line (calls into the HDMI
  driver, lines and pixels converted, time in the video step, in the driver and in
  its cache flush), an `hdmi` line (frames sent, shortest and longest time between
  two, late ones; each late one gets a line with its time) and a `graphics` line
  (pictures looked at, drawn whole, lines drawn). It needs the FreeRTOS run-time stats options
  set in `sdkconfig.olimexp4pc`. JIT builds add two `jit` lines (runs, blocks, and
  what moved the code epoch) and leave the PSRAM heap's "largest" out: that call
  made a frame late at every report. FreeRTOS only updates a task's counter when the task is
  switched out, so the emulator task (which never yields) would read 0; `sysmon.c`
  credits each core's unaccounted time to the highest-priority runnable task pinned
  there. Interrupt time is charged to the interrupted task, and DMA work (HDMI read-out)
  does not appear.

- **Sound: the audio task must stay above every task on core 0 that can run for long**
  (`AUDIO_TASK_PRIO` 10, set in `vga_task()` in `lcd_hdmi_lt8912b.c`). It mixes 256
  frames (5.8 ms) in about 1 ms and the I2S driver holds about 30 ms; when it does
  not get the core in that time the driver plays old buffers again, heard as
  distortion. Found 2026-12-04 with Prince of Persia's title music: at priority 2
  the web server (priority 4) kept it out for about 250 ms every 2 s, each time the
  page asked for `/api/state` (45 s of sound took 53 s to make; at priority 10, 45 s,
  no buffer late; confirmed by ear). That request still takes the 250 ms from the
  video task while the page is open: not looked into. Also seen, not changed: the
  mixer clips at the loudest moments of that music (43 samples in 45 s), and
  `i2s.c` divides every sample by 16 (upstream), so 12 of the 16 bits are used.
- **Sound measurements: `AUDIO_DEBUG`** in the board header (off; `audiodbg.c`).
  `dm audio` prints the audio task's timing since the last time (mixer time, time
  between buffers, writes that did not have to wait: the driver was empty) and, per
  buffer that took over 10 ms, the tasks that ran meanwhile; `dm audio rec <s>`
  records up to 60 s of the mixer's output (left channel, before the division) with
  every OPL register write and its time, `GET /api/debug/audio` downloads it (a
  32-byte header, the samples, the writes, three times per buffer: see
  `audiodbg_part()`). Its I2S callbacks do not register (the codec library has the
  channel enabled by then), so "overflows" stays 0.

- **Where the emulator's time goes: `PERF_DEBUG`** in the board header (off;
  `perfdbg.c`). While the PC is in its first graphics mode a timer interrupt on core 1
  samples the emulator's program counter 2053 times a second, and the cache's hit and
  miss counters, the core's cycle and instruction counters and the guest instruction
  count are added up; all of it is printed between `perf: begin` and `perf: end` when
  the PC leaves that mode. Run `UNTIL='vga: mode 2[\s\S]*perf: end' dos/doombench.sh
  <label>`, then `dos/tools/perfreport.py dos/out/bench/<label>.log <elf>` (keep a
  copy of the build's ELF: the addresses are that build's). `dm perf start|stop` do
  the same by hand, `dm perf cal` times reads and writes in L1, L2 and PSRAM,
  `dm perf hdmi off|on` stops the frame buffer's read-out (colour bars; with
  `PERF_HDMI_OFF` it is stopped for the sampled time). The cache's "miss" counters
  count cycles waited, not misses; the fills are the misses. It costs Doom about
  1.4%. Results in `PERFORMANCE.md`, "Where the emulator's time goes".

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

- **Keys without a keyboard:** `dm key ...` and `dm type ...` on the serial console
  (see "Disk manager") go the same way as USB keys; with an HDMI snapshot that is
  enough to drive DOS and the overlay from a script.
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
