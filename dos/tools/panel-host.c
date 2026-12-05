/*
 * Host test of the drive panel (tiny386/esp/main/drivepanel.c), run by
 * panel-test.sh.  Checks:
 *  - nothing is written outside the strip, and every line written is in a
 *    flush call;
 *  - a light that changes is one flush of its own few lines, and only those
 *    lines change;
 *  - drawing only what differs gives the same frame as drawing all, over a
 *    few thousand random changes (images in and out, lights, drives coming
 *    and going, the strip moving, the panel off and on);
 *  - the panel taken away, or moved, leaves its old place black;
 *  - what is drawn, as far as it can be said without a picture to compare
 *    with: the write light is another place and colour than the read
 *    light, an empty drive another drawing than a full one, each kind of
 *    drive its own, the mark there with no drive at all;
 *  - a drive whose image changes redraws its own card and no more;
 *  - a strip that does not fit is not drawn, and that is said;
 *  - the names' cut, the lights' timing;
 *  - no write outside the frame (with -fsanitize=address).
 *
 *   panel-host            the checks
 *   panel-host OUT.ppm    also a picture of the panel, to look at
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "drivepanel.h"

#define FR_W 1280
#define FR_H 720

static int fails;
#define CHECK(c, ...) do { if (!(c)) { fails++; printf("FAIL: " __VA_ARGS__); printf("\n"); } } while (0)

static unsigned rnd_state = 4711;
static unsigned rnd(void)
{
	rnd_state = rnd_state * 1103515245u + 12345u;
	return rnd_state >> 8;
}

static uint8_t flushed[FR_H];
static int flush_calls, flush_y, flush_h;
static void flush(int y, int h)
{
	flush_calls++;
	flush_y = y;
	flush_h = h;
	CHECK(y >= 0 && h > 0 && y + h <= FR_H, "flush of lines %d..%d", y, y + h - 1);
	for (int i = y; i < y + h && i < FR_H; i++)
		if (i >= 0)
			flushed[i] = 1;
}

static void flush_reset(void)
{
	memset(flushed, 0, sizeof(flushed));
	flush_calls = 0;
}

static void drive(dpanel_drive_t *d, int kind, const char *label, const char *path)
{
	memset(d, 0, sizeof(*d));
	d->kind = (uint8_t) kind;
	strcpy(d->label, label);
	if (path) {
		d->loaded = 1;
		dpanel_name(path, d->name);
	}
}

static void sample(dpanel_state_t *st)
{
	memset(st, 0, sizeof(*st));
	st->n = 5;
	drive(&st->d[0], DPANEL_FLOPPY, "A:", "/spiflash/freedos.img");
	drive(&st->d[1], DPANEL_FLOPPY, "B:", NULL);
	drive(&st->d[2], DPANEL_HD, "C:", "/sdcard/HDD/DOS/GAMES.IMG");
	drive(&st->d[3], DPANEL_HD, "D:", "/sdcard/HDD/WIN311.IMG");
	drive(&st->d[4], DPANEL_CD, "CD", "/sdcard/CDROM/QUAKE.ISO");
}

/* lines of a that differ from b: all in a flush?  columns outside the strip
   at x the same? */
static void compare(const uint8_t *a, const uint8_t *b, int x, const char *what)
{
	for (int y = 0; y < FR_H; y++) {
		const uint8_t *la = a + (size_t) y * FR_W * 3, *lb = b + (size_t) y * FR_W * 3;
		if (memcmp(la, lb, FR_W * 3) == 0)
			continue;
		if (!flushed[y]) {
			CHECK(0, "%s: line %d changed and was not flushed", what, y);
			return;
		}
		if (memcmp(la, lb, (size_t) x * 3) != 0 ||
		    memcmp(la + (x + DPANEL_W) * 3, lb + (x + DPANEL_W) * 3, (size_t) (FR_W - x - DPANEL_W) * 3) != 0) {
			CHECK(0, "%s: line %d changed outside the strip", what, y);
			return;
		}
	}
}

static void random_state(dpanel_state_t *st)
{
	static const char *const names[] = {
		"/sdcard/FLOPPY/A.IMG", "/sdcard/HDD/DOS/GAMES.IMG", "/spiflash/freedos.img",
		"/sdcard/CDROM/A/B/C/D/LONGNAME.ISO", "/a-name-longer-than-the-strip.img", NULL,
	};
	static const char *const labels[] = { "A:", "B:", "C:", "D:", "CD" };
	st->n = rnd() % 4 ? 5 : (int) (rnd() % 6);
	for (int i = 0; i < st->n; i++) {
		drive(&st->d[i], (int) (rnd() % 3), labels[rnd() % 5], names[rnd() % 6]);
		st->d[i].rd = rnd() & 1;
		st->d[i].wr = rnd() & 1;
	}
}

int main(int argc, char **argv)
{
	size_t bytes = (size_t) FR_W * FR_H * 3;
	uint8_t *frame = malloc(bytes), *before = malloc(bytes), *fresh = malloc(bytes);
	dpanel_t p, q;
	dpanel_state_t st;
	int y, h;
	if (!frame || !before || !fresh)
		return 2;

	/* the first drawing, on a frame that is not black: what is outside
	   the strip stays */
	memset(frame, 0x55, bytes);
	memcpy(before, frame, bytes);
	dpanel_init(&p, frame, FR_W, FR_H);
	sample(&st);
	flush_reset();
	CHECK(dpanel_update(&p, 60, &st, flush) == 1 && flush_calls == 1, "the first drawing: %d flushes", flush_calls);
	dpanel_extent(&p, st.n, &y, &h);
	CHECK(flush_y == y && flush_h == h && y >= 0 && y + h <= FR_H, "the first flush is %d+%d, not %d+%d", flush_y, flush_h, y, h);
	compare(frame, before, 60, "first drawing");
	CHECK(memcmp(frame, before, bytes) != 0, "nothing was drawn");
	flush_reset();
	CHECK(dpanel_update(&p, 60, &st, flush) == 0 && flush_calls == 0, "the same again drew");

	/* one light */
	memcpy(before, frame, bytes);
	st.d[2].rd = 1;
	flush_reset();
	CHECK(dpanel_update(&p, 60, &st, flush) == 1 && flush_h == DPANEL_LED_LINES, "a light: %d flushes of %d lines", flush_calls, flush_h);
	compare(frame, before, 60, "light on");
	CHECK(memcmp(frame, before, bytes) != 0, "the light did not change the frame");
	st.d[2].rd = 0;
	dpanel_update(&p, 60, &st, flush);
	sample(&st);
	memset(fresh, 0x55, bytes);
	dpanel_init(&q, fresh, FR_W, FR_H);
	dpanel_update(&q, 60, &st, flush);
	CHECK(memcmp(frame, fresh, bytes) == 0, "a light on and off again leaves another picture");
	/* the write light: its own few lines too, right of the read light,
	   red where that is green */
	{
		int rd_x0 = FR_W, rd_x1 = -1, wr_x0 = FR_W, wr_x1 = -1, green = 0, red = 0;
		memcpy(before, frame, bytes);
		st.d[2].rd = 1;
		dpanel_update(&p, 60, &st, flush);
		for (size_t i = 0; i < bytes; i += 3) {
			if (memcmp(frame + i, before + i, 3) == 0)
				continue;
			int px = (int) (i / 3 % FR_W);
			rd_x0 = px < rd_x0 ? px : rd_x0;
			rd_x1 = px > rd_x1 ? px : rd_x1;
			green += frame[i + 1] > frame[i + 2] && frame[i + 1] > frame[i];
		}
		st.d[2].rd = 0;
		dpanel_update(&p, 60, &st, flush);
		CHECK(memcmp(frame, before, bytes) == 0, "the read light off is not the picture from before");
		st.d[2].wr = 1;
		flush_reset();
		CHECK(dpanel_update(&p, 60, &st, flush) == 1 && flush_h == DPANEL_LED_LINES, "the write light: %d flushes of %d lines",
		      flush_calls, flush_h);
		compare(frame, before, 60, "write light on");
		for (size_t i = 0; i < bytes; i += 3) {
			if (memcmp(frame + i, before + i, 3) == 0)
				continue;
			int px = (int) (i / 3 % FR_W);
			wr_x0 = px < wr_x0 ? px : wr_x0;
			wr_x1 = px > wr_x1 ? px : wr_x1;
			red += frame[i + 2] > frame[i + 1] && frame[i + 2] > frame[i];
		}
		CHECK(rd_x1 >= rd_x0 && wr_x1 >= wr_x0, "a light that does not change the frame");
		CHECK(rd_x1 < wr_x0, "the write light (columns %d..%d) is not right of the read light (%d..%d)", wr_x0, wr_x1, rd_x0, rd_x1);
		CHECK(green >= 16 && red >= 16, "the read light is not green (%d pixels) or the write light not red (%d)", green, red);
		st.d[2].wr = 0;
		dpanel_update(&p, 60, &st, flush);
	}

	/* an image changed (a long name to a short one): that drive's card
	   and no other line, and nothing of the old name left */
	{
		dpanel_extent(&p, st.n, &y, &h);
		drive(&st.d[0], DPANEL_FLOPPY, "A:", "/sdcard/FLOPPY/LONGNAME.IMG");
		dpanel_update(&p, 60, &st, flush);
		memcpy(before, frame, bytes);
		drive(&st.d[0], DPANEL_FLOPPY, "A:", "/sdcard/FLOPPY/A.IMG");
		flush_reset();
		CHECK(dpanel_update(&p, 60, &st, flush) == 1 && flush_y > y && flush_y + flush_h < y + h / 2,
		      "another image in A: flushed lines %d..%d (%d calls)", flush_y, flush_y + flush_h - 1, flush_calls);
		compare(frame, before, 60, "image changed");
		int card_y = flush_y;
		memset(fresh, 0x55, bytes);
		dpanel_init(&q, fresh, FR_W, FR_H);
		dpanel_update(&q, 60, &st, flush);
		CHECK(memcmp(frame, fresh, bytes) == 0, "a shorter name leaves something of the longer one");
		/* the drawings: empty is not full, and each kind is its own
		   (the first 20 lines of the card: not only the name differs) */
		uint8_t *top[4];
		for (int k = 0; k < 4; k++) {
			drive(&st.d[0], k == 3 ? DPANEL_FLOPPY : k, "A:", k == 3 ? NULL : "/x/SAME.IMG");
			dpanel_update(&p, 60, &st, flush);
			top[k] = malloc((size_t) 20 * FR_W * 3);
			if (!top[k])
				return 2;
			memcpy(top[k], frame + (size_t) card_y * FR_W * 3, (size_t) 20 * FR_W * 3);
		}
		for (int a = 0; a < 4; a++)
			for (int b = a + 1; b < 4; b++)
				CHECK(memcmp(top[a], top[b], (size_t) 20 * FR_W * 3) != 0, "drawings %d and %d are the same", a, b);
		for (int k = 0; k < 4; k++)
			free(top[k]);
		sample(&st);
		dpanel_update(&p, 60, &st, flush);
	}

	/* no drive at all: the mark is there */
	{
		dpanel_state_t none;
		memset(&none, 0, sizeof(none));
		memset(fresh, 0, bytes);
		dpanel_init(&q, fresh, FR_W, FR_H);
		flush_reset();
		CHECK(dpanel_update(&q, 60, &none, flush) == 1 && flush_h > 0 && flush_h < 40, "no drives: %d flushes, %d lines", flush_calls, flush_h);
		int lit = 0;
		for (size_t i = 0; i < bytes; i++)
			lit += fresh[i] != 0;
		CHECK(lit > 150, "no drives: the mark is not drawn (%d bytes)", lit);
	}

	/* the first drawing leaves nothing of what was in its place */
	memset(fresh, 0x55, bytes);
	dpanel_init(&q, fresh, FR_W, FR_H);
	dpanel_update(&q, 60, &st, flush);
	dpanel_extent(&q, st.n, &y, &h);
	for (int l = y; l < y + h; l++)
		for (int c = 60; c < 60 + DPANEL_W; c++)
			if (memcmp(fresh + ((size_t) l * FR_W + c) * 3, "\x55\x55\x55", 3) == 0) {
				CHECK(0, "the first drawing left the old frame at %d,%d", c, l);
				l = FR_H;
				break;
			}

	/* a CD drive has no write light */
	memcpy(before, frame, bytes);
	st.d[4].wr = 1;
	dpanel_update(&p, 60, &st, flush);
	CHECK(memcmp(frame, before, bytes) == 0, "the CD drive has a write light");

	/* random changes on a black frame: always the same as drawn new */
	memset(frame, 0, bytes);
	dpanel_init(&p, frame, FR_W, FR_H);
	int x = 60, shown = 0;
	for (int i = 0; i < 3000 && !fails; i++) {
		int kind = (int) (rnd() % 16);
		if (kind == 0)
			x = (int) (rnd() % ((FR_W - DPANEL_W) / 4 + 1)) * 4;
		if (kind == 1) {
			/* the frame cleared under it (a new view) */
			memset(frame, 0, bytes);
			dpanel_forget(&p);
		}
		if (kind == 2 || kind == 3) {
			/* a light or two only */
			if (st.n) {
				st.d[rnd() % st.n].rd ^= 1;
				st.d[rnd() % st.n].wr ^= 1;
			}
		} else {
			random_state(&st);
		}
		shown = kind != 4;
		memcpy(before, frame, bytes);
		flush_reset();
		dpanel_update(&p, x, shown ? &st : NULL, flush);
		for (int l = 0; l < FR_H; l++) {
			if (!flushed[l] && memcmp(frame + (size_t) l * FR_W * 3, before + (size_t) l * FR_W * 3, FR_W * 3) != 0) {
				CHECK(0, "step %d: line %d changed and was not flushed", i, l);
				break;
			}
		}
		memset(fresh, 0, bytes);
		if (shown) {
			dpanel_init(&q, fresh, FR_W, FR_H);
			dpanel_update(&q, x, &st, flush);
		}
		CHECK(memcmp(frame, fresh, bytes) == 0, "step %d (kind %d, %d drives at %d): not the frame a new drawing gives",
		      i, kind, st.n, x);
	}

	/* a frame too low for the drives: refused */
	{
		dpanel_t low;
		sample(&st);
		memset(frame, 0, bytes);
		dpanel_init(&low, frame, FR_W, 100);
		CHECK(dpanel_update(&low, 0, &st, flush) == -1, "five drives in a frame of 100 lines were not refused");
		st.n = 1;
		CHECK(dpanel_update(&low, 0, &st, flush) == 1, "one drive in a frame of 100 lines was refused");
	}

	/* a strip that is not all in the frame, or more drives than there
	   are: not drawn, and what was there goes */
	sample(&st);
	memset(frame, 0, bytes);
	dpanel_init(&p, frame, FR_W, FR_H);
	memset(fresh, 0, bytes);
	CHECK(dpanel_update(&p, FR_W - DPANEL_W + 4, &st, flush) == -1 && memcmp(frame, fresh, bytes) == 0,
	      "a strip over the right edge was drawn, or not refused");
	CHECK(dpanel_update(&p, -4, &st, flush) == -1 && memcmp(frame, fresh, bytes) == 0,
	      "a strip over the left edge was drawn, or not refused");
	st.n = DPANEL_MAX_DRIVES + 1;
	CHECK(dpanel_update(&p, 0, &st, flush) == -1 && memcmp(frame, fresh, bytes) == 0,
	      "more drives than there can be were drawn, or not refused");
	st.n = -1;
	CHECK(dpanel_update(&p, 0, &st, flush) == -1 && memcmp(frame, fresh, bytes) == 0, "-1 drives were not refused");
	CHECK(dpanel_update(&p, 0, NULL, flush) == 0, "no panel wanted is not a refusal");
	sample(&st);
	dpanel_update(&p, 0, &st, flush);
	CHECK(memcmp(frame, fresh, bytes) != 0, "the strip at the left edge was not drawn");
	CHECK(dpanel_update(&p, FR_W, &st, flush) == -1 && memcmp(frame, fresh, bytes) == 0, "a strip that no longer fits stayed");
	dpanel_update(&p, FR_W - DPANEL_W, &st, flush);
	CHECK(memcmp(frame, fresh, bytes) != 0, "the strip at the right edge was not drawn");

	/* names */
	char name[DPANEL_NAME_MAX + 1];
	dpanel_name("/sdcard/HDD/DOS/GAMES.IMG", name);
	CHECK(strcmp(name, "GAMES.IMG") == 0, "name %s", name);
	dpanel_name("hd.img", name);
	CHECK(strcmp(name, "hd.img") == 0, "name %s", name);
	dpanel_name("/x/123456789012", name);
	CHECK(strcmp(name, "123456789012") == 0, "name %s", name);
	dpanel_name("/x/1234567890123", name);
	CHECK(strcmp(name, "12345678901\x7f") == 0, "name %s", name);
	dpanel_name("/x/", name);
	CHECK(strcmp(name, "?") == 0, "name %s", name);
	dpanel_name("", name);
	CHECK(name[0] == 0, "name %s", name);

	/* a light: on at an access, for DPANEL_LED_MS after the last */
	dpanel_led_t l = { 0 };
	CHECK(!dpanel_led(&l, 0, 1000), "a light on with no access");
	CHECK(dpanel_led(&l, 1, 1010) && dpanel_led(&l, 1, 1010 + DPANEL_LED_MS - 1), "a light off too soon");
	CHECK(!dpanel_led(&l, 1, 1010 + DPANEL_LED_MS), "a light that stays on");
	CHECK(dpanel_led(&l, 5, 2000) && dpanel_led(&l, 6, 2100) && dpanel_led(&l, 6, 2100 + DPANEL_LED_MS - 1) &&
	      !dpanel_led(&l, 6, 2100 + DPANEL_LED_MS), "a light under steady accesses");
	/* (the clock's 32 bits going round) */
	CHECK(dpanel_led(&l, 7, 0xfffffff0u) && dpanel_led(&l, 7, 5) && !dpanel_led(&l, 7, DPANEL_LED_MS), "a light over the clock's wrap");

	if (argc > 1) {
		/* a picture: the panel as it is in the 1x view (the frame's top
		   left corner), lights on */
		memset(frame, 0, bytes);
		dpanel_init(&p, frame, FR_W, FR_H);
		sample(&st);
		st.d[0].rd = 1;
		st.d[2].wr = 1;
		st.d[4].rd = 1;
		dpanel_update(&p, 0, &st, flush);
		/* where the PC's picture would be */
		for (int yy = 60; yy < 660; yy++)
			memset(frame + ((size_t) yy * FR_W + 240) * 3, 0x30, 800 * 3);
		FILE *f = fopen(argv[1], "wb");
		if (!f) {
			perror(argv[1]);
			return 2;
		}
		fprintf(f, "P6 %d %d 255\n", FR_W, FR_H);
		for (size_t i = 0; i < bytes; i += 3) {
			fputc(frame[i + 2], f);
			fputc(frame[i + 1], f);
			fputc(frame[i], f);
		}
		fclose(f);
	}

	free(frame);
	free(before);
	free(fresh);
	if (fails) {
		printf("panel-test: %d FAILED\n", fails);
		return 1;
	}
	printf("panel-test: ok\n");
	return 0;
}
