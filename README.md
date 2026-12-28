# ESPC386

ESPC386 turns a $30 ESP32 board into a 486-class PC. It runs DOS, Windows 3.11 and
Windows 95 on the [Olimex ESP32-P4-PC](https://www.olimex.com/Products/IoT/ESP32-P4/ESP32-P4-PC/open-source-hardware),
with HDMI, sound, and a USB keyboard and mouse. FreeDOS boots from on-board flash, so you
don't need an SD card to start.

![The ESPC386 start screen in FreeDOS 1.4](images/boot.jpg)

It is built on [tiny386](https://github.com/hchunhui/tiny386). A just-in-time compiler
based on [SLJIT](https://github.com/zherczeg/sljit) turns hot x86 code into RISC-V.

## What it runs

<table>
<tr>
<td align="center" width="50%"><img src="images/win95.jpg" alt="Windows 95 with the Start menu open"><br>Windows 95</td>
<td align="center" width="50%"><img src="images/win311.jpg" alt="Program Manager and Control Panel"><br>Windows 3.11 for Workgroups</td>
</tr>
<tr>
<td align="center" width="50%"><img src="images/prince.jpg" alt="Prince of Persia title screen"><br>Prince of Persia, with sound</td>
<td align="center" width="50%"><img src="images/turboc.jpg" alt="Turbo C after compiling a program"><br>Turbo C on MS-DOS 6.22</td>
</tr>
</table>

| Software | Result |
|---|---|
| FreeDOS 1.4, MS-DOS 6.22 | Runs well |
| Windows 3.11 for Workgroups | Runs well |
| Windows 95 | Usable |
| Windows 98 SE | Boots, but very slow |
| Games up to Wolfenstein 3D | Playable |
| Doom | A stretch |
| Quake | No |

Landmark 6.00 rates it as a 163 MHz AT:

<img src="images/landmark.jpg" width="600" alt="Landmark System Speed Test 6.00: CPU 162.89 MHz, FPU 132.15 MHz">

[PERFORMANCE.md](PERFORMANCE.md) has the measurements.

## Features

- **PC:** 486 with FPU, 16 MB of RAM, VGA, Sound Blaster 16 and AdLib.
- **Drives:** two floppies, two hard disks and a CD-ROM.
- **Video:** 1280×720 HDMI. Show the picture at its original size, at 4:3 or as large as fits.
- **Drive panel:** the image in each drive, with read and write lights, beside the picture.
- **Clock:** set from network time or your browser.
- **In flash:** FreeDOS, benchmarks, and demos or shareware of Prince of Persia, Commander
  Keen, Lemmings and Dangerous Dave.

The emulated PC has no network yet. CD audio tracks don't play.

## Managing disks

Press **Ctrl+Alt+F12** to pause the PC and open the menu. Swap disks, create a hard disk
or change settings.

<img src="images/menu.jpg" width="720" alt="The on-screen menu, listing the drives and settings">

Or plug in an Ethernet cable and open **http://espc386.local**. The web page also uploads
and downloads images, and copies files in and out of floppy and hard disk images.

<table>
<tr>
<td align="center" width="50%"><img src="images/web-drives.jpg" alt="The web page's Drives tab"><br>Drives</td>
<td align="center" width="50%"><img src="images/web-images.jpg" alt="The web page's Images tab"><br>Images</td>
</tr>
</table>

> [!WARNING]
> The web page has no login. Use it on a network you trust, or set `web = 0` in
> `tiny386.ini`.

Floppies and CDs change live. Changing a hard disk resets the PC.

Images live on a microSD card:

| Folder | Holds | Names |
|---|---|---|
| `FLOPPY` | Floppy images | `NAME.IMG` |
| `HDD` | Hard disk images | `NAME.IMG` |
| `CDROM` | ISO files and raw BIN dumps | `NAME.ISO`, `NAME.BIN` |

Use upper-case 8.3 names, and format the card exFAT: FAT32 limits a file to 4 GB. The board
creates hard disks from 32 MB to 32 GB, blank or bootable with FreeDOS. Uploaded images can
be up to 128 GB.

## Hardware

![The ESP32-P4-PC, with its parts labelled](images/board.jpg)

You need the board, a USB-C cable, an HDMI monitor and a USB keyboard. A mouse, a microSD
card, an Ethernet cable and speakers are optional. The board has no WiFi.

## Build and flash

You need Python 3.10 or newer, `mtools`, `curl` and `unzip`.

```sh
git clone --recurse-submodules https://github.com/shuveb/espc386.git
cd espc386

# ESP-IDF v6.0.3. The scripts in dos/ expect it at this path.
git clone -b v6.0.3 --recursive --depth 1 --shallow-submodules \
    https://github.com/espressif/esp-idf.git ~/esp/esp-idf-v6.0.3
~/esp/esp-idf-v6.0.3/install.sh esp32p4
. ~/esp/esp-idf-v6.0.3/export.sh

# Patch ESP-IDF, once. Don't use this copy for other projects.
(cd tiny386 && scripts/build.sh patch_idf_60)
git -C ~/esp/esp-idf-v6.0.3 apply "$PWD"/patches/esp-idf/*.patch

# Build the firmware.
(cd tiny386 && make prepare)
(cd tiny386/esp && idf.py -DBOARD=olimexp4pc build)

# Build the 16 MB flash image and write it over USB-C.
dos/build-hd.sh        # drive C:, downloads the games and benchmarks
dos/build-image.sh
dos/flash.sh           # optional argument: serial port
```

`flash.sh` overwrites all of the board's flash. It leaves the SD card alone.

[CLAUDE.md](CLAUDE.md) covers the internals: versions, hardware constraints, debugging and
how to update tiny386.

## Credits

[tiny386](https://github.com/hchunhui/tiny386) by hchunhui,
[SLJIT](https://github.com/zherczeg/sljit) by Zoltan Herczeg, and
[FreeDOS](https://www.freedos.org). For the story behind the project, read
[the article](https://unixism.net/2026/12/espc386-an-esp32-powered-pc-emulator/).

## License

[BSD-3-Clause](LICENSE), like tiny386. Third-party parts keep their own licenses; see
[THIRD_PARTY.md](THIRD_PARTY.md).
