# espc

[tiny386](https://github.com/hchunhui/tiny386) (an x86 PC emulator) on the Olimex
ESP32-P4-PC, with HDMI output and USB keyboard, booting FreeDOS from the on-board flash.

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
