# Third-party software

The [BSD-3-Clause license](LICENSE) covers the code written for ESPC386. Everything below
keeps its own license. URLs and checksums of the downloaded files are in
[dos/SOURCES.md](dos/SOURCES.md) and [dos/floppy/packages.sha256](dos/floppy/packages.sha256).

## Firmware

| Component | License | Source |
|---|---|---|
| tiny386 | BSD-3-Clause | `tiny386/`, from [hchunhui/tiny386](https://github.com/hchunhui/tiny386) |
| SLJIT | BSD-2-Clause | `tiny386/sljit/`, from [zherczeg/sljit](https://github.com/zherczeg/sljit) |
| Device emulation from QEMU and TinyEMU | MIT | `tiny386/`, marked in each file |
| `fmopl.c` (AdLib) | LGPL-2.1-or-later | `tiny386/fmopl.c` |
| inih | BSD-3-Clause | `tiny386/ini.c` |
| LT8912B driver, modified by Olimex | Apache-2.0 | `tiny386/esp/components/esp_lcd_lt8912b/` |
| ESP-IDF, patched | Apache-2.0; parts under other licenses | [espressif/esp-idf](https://github.com/espressif/esp-idf) v6.0.3, `patches/esp-idf/`, `tiny386/esp/esp-idf-6.0.patch` |
| ESP-IDF components fetched by the build | See each component | `tiny386/esp/main/idf_component.yml` |
| Web page libraries | See each package | `tiny386/esp/web/package.json` |

The firmware links `fmopl.c` statically. To use a modified copy, replace the file and
rebuild.

## BIOS

`dos/bios/bios.bin` and `vgabios.bin` are [SeaBIOS](https://github.com/coreboot/seabios)
`rel-1.17.0-24-g28aa4634` with tiny386's patch, under LGPL-3.0. They come from tiny386's
release. The patch and configuration are in `tiny386/seabios/`, and `build_seabios` in
`tiny386/scripts/build.sh` builds them.

## FreeDOS floppy

`dos/storage_root/freedos.img` is the FreeDOS 1.4 boot floppy, changed by
`dos/build-floppy.sh`. Apart from what is on the original floppy, it holds these programs.
Licenses are as each package states them.

| Program | License |
|---|---|
| CHKDSK, CHOICE, CTMOUSE, Doszip, EDIT, FIND, LABEL, MODE, MOVE, PG, SORT | GPL-2.0 |
| TREE | GPL |
| HIMEMX | GPL, Artistic License and public domain |
| DEBUG, Flappy Bird | MIT |
| UNZIP | Info-ZIP |
| UDVD2 | "Free w/sources" |
| SHSUCDX | "Copyright reserved, free use program" |

The boot sectors `fat16bs.bin` and `fat32bs.bin` in `dos/storage_root/` are built from the
FreeDOS kernel source, GPL-2.0, by `dos/build-bootsect.sh`.

Source for these programs and the kernel is in the `SOURCE` folder of each package in the
[FreeDOS 1.4 repository](https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/repositories/1.4/).

## Games and benchmarks

These are not in this repository. `dos/build-hd.sh` downloads them to build drive C:, and
they end up in the flash image you build. Each has its own terms: check them before you
pass that image on.

## Olimex manual

`board_info/` holds the Olimex ESP32-P4-PC user manual and a Markdown copy of it. It
belongs to Olimex.
