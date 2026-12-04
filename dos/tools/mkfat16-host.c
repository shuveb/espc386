/*
 * Host build of the firmware's hard disk image formatter
 * (tiny386/esp/main/mkfat16.c), for mkfat16-test.sh.
 *
 *   mkfat16-host IMAGE SIZE_MB [BOOTSECT]
 *
 * makes IMAGE the way the board's "create hard disk image" does: FAT16 to
 * 2048 MB, FAT32 above; with BOOTSECT (dos/storage_root/fat16bs.bin, or
 * fat32bs.bin for a FAT32 image) the volume gets FreeDOS's boot sector as
 * well, the way dmsys.c does it.  The file is sparse: a 32 GB image takes
 * a few MB on this machine.
 */
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include "diskmgr.h"

static int wr(void *ctx, uint32_t lba, const uint8_t *buf, uint32_t nsect)
{
	FILE *f = ctx;
	if (fseeko(f, (off_t) lba * 512, SEEK_SET) != 0)
		return -1;
	return fwrite(buf, 512, nsect, f) == nsect ? 0 : -1;
}

int main(int argc, char **argv)
{
	if (argc < 3) {
		fprintf(stderr, "usage: %s IMAGE SIZE_MB [BOOTSECT]\n", argv[0]);
		return 2;
	}
	int size_mb = atoi(argv[2]);
	/* as diskmgr_create_hd(): whole cylinders of 16 heads x 63 sectors */
	uint32_t sectors = (uint32_t) ((int64_t) size_mb * 1024 * 1024 / 512 / 1008) * 1008;
	FILE *f = fopen(argv[1], "w+b");
	if (!f) {
		perror(argv[1]);
		return 1;
	}
	int fat32 = size_mb > MKFAT16_MAX_MB;
	static uint8_t work[64 * 512];
	if ((fat32 ? mkfat32(sectors, 0x12345678, wr, f, work, 64, NULL) :
	     mkfat16(sectors, 0x12345678, wr, f)) != 0) {
		fprintf(stderr, "mkfat%d failed for %d MB\n", fat32 ? 32 : 16, size_mb);
		return 1;
	}
	if (ftruncate(fileno(f), (off_t) sectors * 512) != 0) {
		perror("ftruncate");
		return 1;
	}
	if (argc > 3) {
		uint8_t bs[512], cur[512], out[512];
		FILE *b = fopen(argv[3], "rb");
		if (!b || fread(bs, 1, 512, b) != 512) {
			fprintf(stderr, "%s: not a boot sector\n", argv[3]);
			return 1;
		}
		fclose(b);
		fseeko(f, MKFAT_PART_START * 512, SEEK_SET);
		if (fread(cur, 1, 512, f) != 512 ||
		    (fat32 ? mkfat32_bootsect(cur, bs, out) : mkfat16_bootsect(cur, bs, out)) != 0) {
			fprintf(stderr, "boot sector not accepted\n");
			return 3;       /* (the test tells this from other failures) */
		}
		/* FAT32: also the copy at sector 6 */
		for (int at = 0; at <= (fat32 ? 6 : 0); at += 6) {
			if (fseeko(f, (MKFAT_PART_START + at) * 512, SEEK_SET) != 0 ||
			    fwrite(out, 1, 512, f) != 512) {
				perror("boot sector");
				return 1;
			}
		}
	}
	return fclose(f) == 0 ? 0 : 1;
}
