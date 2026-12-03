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
| `storage_root/freedos.img` | built by `build-floppy.sh`: `144m/x86BOOT.img` from the FreeDOS zip with the installer removed, `FDCONFIG.SYS`/`FDAUTO.BAT` from `floppy/`, and programs from the FreeDOS 1.4 package repository |

Extra programs on the floppy come from
https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/repositories/1.4/ (one zip per
package, kept in `downloads/packages/`). The package list is in `build-floppy.sh` and the
SHA-256 of each zip is in `floppy/packages.sha256`; the script downloads missing ones and
refuses a zip whose checksum differs.

`storage_root/hd.img` (not committed) is built by `build-hd.sh` from:

| File | Source | SHA-256 |
|---|---|---|
| `downloads/benchmarks/dosbench_v1.6.zip` | https://www.philscomputerlab.com/dos-benchmark-pack.html | `4d99356011d420c9f37f3f2f727e2c820fa3aa3878b86fdcc65db09699f547a6` |
| `downloads/benchmarks/TOPBV40C.ZIP` | https://github.com/MobyGamer/TOPBENCH/releases/tag/0.40c | `de3ebae63f0e7bff5b5b8cb513e96ff90480c1235f188e666a00f69894ad81e6` |

Games in `C:\GAMES` come from the DOS Games Archive
(https://www.dosgamesarchive.com/download/<game>, file `https://www.dosgamesarchive.com/file.php?id=<id>`),
kept in `downloads/games/`. Only titles that may be passed on freely: shareware episodes,
demos, and freeware as the archive's pages state it.

| File | Game, terms on its page | id | SHA-256 |
|---|---|---|---|
| `wolf3d.zip` | Wolfenstein 3D 1.0, shareware episode | 557 | `e9d2c095d3efa92995965c11c948093214cc7e8bccfcdcd0798abb5a0939429c` |
| `gameedge.zip` | Softdisk's Gamer's Edge Sampler Disk (Dangerous Dave, Catacomb): "free to distribute as long as its contents are unaltered", so the whole disk is copied | 386 | `5521f62645ccd6184804c24bc2f1e7ef605eb563ebf776f7f4373346865338c6` |
| `lemming.zip` | Lemmings playable demo (four levels) | 242 | `2691c56bc853e01eb6de4cc765675d62b86490c5f603c78d3dbe0d3532813a41` |
| `keen-box.zip` | Commander Keen 1: Marooned on Mars, shareware episode | 110 | `1fa30e6bf1f00834cf61a9a807c8f93b7699317931dcd11a172c148e5efa6ac3` |
| `pop1demo.zip` | Prince of Persia playable demo | 768 | `0d6ae855da186a60ce4d03e6192f578bb99249d49deca1d2e4cc0a04611c1e68` |
| `supaplex.zip` | Supaplex, freeware (released by Digital Integration) | 202 | `ff5a4555a755cb120d49d5c36fd83f5b878de58066cdcb99add10b03a56652f7` |
