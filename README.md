# espc

[tiny386](https://github.com/hchunhui/tiny386) (an x86 PC emulator) on the Olimex
ESP32-P4-PC, with HDMI output and USB keyboard, booting FreeDOS from the on-board flash.

Floppy and hard disk images are managed on the board itself: **Ctrl+Alt+F12** opens a
menu on the screen, and with an Ethernet cable plugged in the same and more (uploading
images, creating hard disks, copying files into them) is at **http://tiny386.local**.
Images live on a microSD card in the folders `FLOPPY` and `HDD` (`NAME.IMG`, upper-case
8.3 names); without a card only the two images in flash exist. The web page has no
login: use it on a network you trust, or set `web = 0` in `tiny386.ini`.

Hard disk images can be made on the board from 32 MB to 32 GB: one FAT16 partition up
to 2 GB (every DOS reads it up to 504 MB; 1 GB and 2 GB need FreeDOS or MS-DOS 7 and
later), FAT32 from 4 GB (FreeDOS, MS-DOS 7.1, Windows 95 OSR2 and
later), empty or bootable with FreeDOS. Uploaded images can be up to 128 GB, where the
emulated drive ends. **Format the card exFAT** (the board offers that first for a card
it cannot read): on FAT32 a file stops at 4 GB, so images there stay under 4 GB and
the board makes them up to 2 GB.

`CLAUDE.md` has the details: versions in use, hardware findings and how to update tiny386.

## Setting up on a new machine

```sh
git clone --recurse-submodules git@github.com:shuveb/espc.git
cd espc

# ESP-IDF v6.0.3. The scripts in dos/ expect it at this path.
git clone -b v6.0.3 --recursive --depth 1 --shallow-submodules \
    https://github.com/espressif/esp-idf.git ~/esp/esp-idf-v6.0.3
~/esp/esp-idf-v6.0.3/install.sh esp32p4          # needs Python 3.10 or newer
. ~/esp/esp-idf-v6.0.3/export.sh

# Patch the IDF tree, once: tiny386's own patch, then the USB host patch.
(cd tiny386 && scripts/build.sh patch_idf_60)
git -C ~/esp/esp-idf-v6.0.3 apply "$PWD"/patches/esp-idf/*.patch

# Build the firmware.
(cd tiny386 && make prepare)
(cd tiny386/esp && idf.py -DBOARD=olimexp4pc build)

# Build the 16 MB image (firmware + BIOS + FreeDOS) and flash it over USB-C.
dos/build-hd.sh                                   # drive C: with benchmarks (downloads them)
dos/build-image.sh
dos/flash.sh                                      # optional argument: serial port
```

The patched IDF tree should not be used for other projects.
