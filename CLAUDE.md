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
  - `floppy/` — the `FDCONFIG.SYS`/`FDAUTO.BAT` that were put into `freedos.img`.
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

The port is one commit on branch `olimexp4pc` on top of the commit above: fetch upstream,
rebase onto its `master`, force-push the branch to the fork, and commit the new submodule
pointer in this repo. See
what changed upstream with
`git log d74b3a7..origin/master` and `git diff d74b3a7..origin/master -- esp/ seabios/`.

Files the port adds (no upstream conflict expected): `esp/main/board_olimexp4pc.h`,
`esp/main/lcd_hdmi_lt8912b.c`, `esp/main/wifi_none.c`, `esp/sdkconfig.olimexp4pc`,
`esp/tiny386_olimexp4pc.ini`, `esp/components/esp_lcd_lt8912b/`.

Upstream files the port edits (re-check these after a pull):

- `esp/main/CMakeLists.txt` — two extra source files.
- `esp/main/storage.c` — `SD_SLOT` and `SD_PWR_GPIO` blocks.
- `esp/main/wifi.c` — wrapped in `#ifndef NO_WIFI`.
- `esp/main/usb_input.c` — `fsls_only` under `#ifdef USB_HOST_FSLS_ONLY`.
- `esp/dependencies.lock` — rewritten by every build; not a real change, left uncommitted
  (the submodule is set to `ignore = dirty` for this reason).

Things to check when upstream moves:

- `esp/sdkconfig.olimexp4pc` started as a copy of `sdkconfig.jc4880p443` with ESP-Hosted
  disabled and USB hub support added. If upstream changes the jc4880p443 config, carry the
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
  partition table, 0x10000 app, 0x1d0000 `bios.bin`, 0x1f0000 `vgabios.bin`, 0x600000
  `storage.bin`).

## Flash boot

With no SD card the firmware mounts the 10 MB `storage` FAT partition at `/spiflash` and
reads `tiny386.ini` from it. In the ini, a path starting with `/` is a file; a bare name
(`bios.bin`) is read from the flash partition of that name.

- `dos/storage_root/` is the content of that partition (ini + `freedos.img`);
  `build-image.sh` packs it with `wl_fatfsgen.py`. Keep file names 8.3.
- `freedos.img` is the official FreeDOS 1.4 boot floppy with `FDCONFIG.SYS`/`FDAUTO.BAT`
  replaced (sources in `dos/floppy/`) so it boots to a prompt instead of the installer. Edit
  it with mtools (`mcopy -i`).
- BIOS files come from tiny386's GitHub release, not built locally.
- Use FreeDOS, not MS-DOS: MS-DOS has no legitimate free download.

## HDMI: constraints found on the hardware

All of these fail silently (no error, link comes up, no picture), so treat them as fixed:

- **LT8912B I2C at 100 kHz.** The bus is shared with the ES8311 codec and created in
  `esp/main/i2s.c` with a glitch filter; at 400 kHz on that bus the bridge's register
  writes are corrupted.
- **The DPI frame buffer must be RGB888.** RGB565-in/RGB888-out conversion in the DSI
  bridge gives a solid blue screen. The emulator renders RGB565 800x600 into its own
  buffer; `lcd_draw()` in `lcd_hdmi_lt8912b.c` converts and centres it in 1280x720.
- Link settings are Olimex's: 1280x720@60, 80 MHz pixel clock from `PLL_F160M`, 2 lanes at
  1500 Mbps, `disable_lp`. The IDF version (5.5.5 vs 6.0.3) makes no difference.
- `lcd_draw()` depends on `redraw()` in `esp_main.c`: it is called once per slice with
  `y_start = LCD_WIDTH / NN * i`. `FB_SLICES` must equal `NN` (32).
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
- Not yet verified on hardware: keystrokes/mouse movement actually reaching the guest
  (enumeration is verified), audio, SD card, writes to the flash floppy. FreeDOS on the
  floppy has no mouse driver loaded.

## Testing on the board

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
