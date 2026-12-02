# Third-party files under dos/

`downloads/` is not committed. Re-download from these URLs and check the SHA-256.

| File | Source | SHA-256 |
|---|---|---|
| `downloads/freedos/FD14-FloppyEdition.zip` | https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/distributions/1.4/FD14-FloppyEdition.zip | `45b1fa7c52dd996c3bfa5e352ffcd410781b952a6ad629f15a4c9ec4bbaefc5a` |
| `downloads/tiny386/tiny386.tar.xz` | https://github.com/hchunhui/tiny386/releases/download/continuous/tiny386.tar.xz (rolling tag; this copy was published 2026-11-25) | `7be29b46b6101c9f5029d10e78e74ab183d46a6b4fad8e195bba4797157aa695` |

Committed files derived from them:

| File | Origin |
|---|---|
| `bios/bios.bin` | from `tiny386.tar.xz`, SHA-256 `da045c6e14bb40b59f65704efcc00b46fac7beeaa82b685d03c12779aa63223e` |
| `bios/vgabios.bin` | from `tiny386.tar.xz`, SHA-256 `d5fee0ea41ed375b2fc98a43c8e7fc1fe6e7aecc9633a7ef8aa2bcb619652f08` |
| `storage_root/freedos.img` | `144m/x86BOOT.img` from the FreeDOS zip, with `FDCONFIG.SYS` and `FDAUTO.BAT` replaced by the files in `floppy/` and `SETUP.BAT` removed |
