/*
 * Host test of the HDMI scaler (tiny386/esp/main/hdmi_scale.c), run by
 * scale-test.sh.  Checks, for the picture sizes of the PC's video modes and
 * the two scaled ways of showing them (4:3, square), each with both filters:
 *  - where the picture goes: full height or width, in the middle, the shape
 *    kept (4:3, or the picture's own), and for the common sizes the exact
 *    place; and that every size from 160x100 to 800x600 can be set up;
 *  - every pixel against one worked out here in floating point: exactly for
 *    the sharp filter, within what weights in 32nds allow for the smooth one;
 *  - a plain colour stays that colour;
 *  - redrawing only what changed gives the same frame as redrawing all,
 *    nothing outside the picture's place is written, and a change reaches
 *    no more of the frame than it has to;
 *  - no read outside the emulator's buffer (with -fsanitize=address, which
 *    scale-test.sh uses when the compiler has it).
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include "hdmi_scale.h"

#define FB_W 800
#define FB_H 600
#define FR_W 1280
#define FR_H 720

static int fails;
#define CHECK(c, ...) do { if (!(c)) { fails++; printf("FAIL: " __VA_ARGS__); printf("\n"); } } while (0)

static unsigned rnd_state = 12345;
static unsigned rnd(void)
{
	rnd_state = rnd_state * 1103515245u + 12345u;
	return rnd_state >> 8;
}

static void to888(unsigned c, double *rgb)
{
	unsigned b = c & 31, g = (c >> 5) & 63, r = c >> 11;
	rgb[0] = (b << 3) | (b >> 2);
	rgb[1] = (g << 2) | (g >> 4);
	rgb[2] = (r << 3) | (r >> 2);
}

/* how much of picture pixel p the destination pixel d covers, as a part of d */
static double cover(int d, int p, int n_src, int n_dst)
{
	double a = (double) d * n_src / n_dst, b = (double) (d + 1) * n_src / n_dst;
	double lo = a > p ? a : p, hi = b < p + 1 ? b : p + 1;
	return hi > lo ? (hi - lo) / (b - a) : 0;
}

static void reference(const uint16_t *fb, const hdmi_scale_t *s, int smooth, int dx, int dy, double *rgb)
{
	if (!smooth) {
		int px = (int) floor((dx + 0.5) * s->sw / s->dw);
		int py = (int) floor((dy + 0.5) * s->sh / s->dh);
		to888(fb[(s->sy + py) * FB_W + s->sx + px], rgb);
		return;
	}
	rgb[0] = rgb[1] = rgb[2] = 0;
	int px0 = (int) floor((double) dx * s->sw / s->dw), py0 = (int) floor((double) dy * s->sh / s->dh);
	for (int py = py0; py <= py0 + 1 && py < s->sh; py++) {
		for (int px = px0; px <= px0 + 1 && px < s->sw; px++) {
			double c[3], w = cover(dx, px, s->sw, s->dw) * cover(dy, py, s->sh, s->dh);
			to888(fb[(s->sy + py) * FB_W + s->sx + px], c);
			for (int k = 0; k < 3; k++)
				rgb[k] += w * c[k];
		}
	}
}

static void fill(uint16_t *fb, int kind)
{
	for (int i = 0; i < FB_W * FB_H; i++)
		fb[i] = kind == 0 ? rnd() :                 /* noise */
			kind == 1 ? ((i % FB_W) ^ (i / FB_W)) & 1 ? 0xffff : 0 :  /* checks */
			(uint16_t) ((i % FB_W) * 80 + (i / FB_W) * 7);     /* ramps */
}

static void one(int sw, int sh, int view, int smooth)
{
	static const char *const views[] = { "1x", "4:3", "square" };
	char what[64];
	snprintf(what, sizeof(what), "%dx%d %s %s", sw, sh, views[view], smooth ? "smooth" : "sharp");
	/* the buffers exactly as big as they are, so that a read or write
	   past them is seen */
	uint16_t *fb = malloc(FB_W * FB_H * 2);
	uint8_t *frame = malloc(FR_W * FR_H * 3), *frame2 = malloc(FR_W * FR_H * 3);
	void *mem = malloc(hdmi_scale_mem(FR_W, FR_H));
	hdmi_scale_t s;
	int dx, dy, dw, dh, ox, oy, ow, oh;
	int sx = (FB_W - sw) / 2, sy = (FB_H - sh) / 2;

	hdmi_scale_init(&s, mem, FR_W, FR_H);
	hdmi_scale_fit(view, sw, sh, FR_W, FR_H, &dx, &dy, &dw, &dh);
	/* the place: all the height or (within the four pixels the width is
	   rounded to) all the width, in the middle, inside the frame */
	CHECK(dh == FR_H || dw >= FR_W - 3, "%s: %dx%d fills neither way", what, dw, dh);
	CHECK(dx >= 0 && dy >= 0 && dx + dw <= FR_W && dy + dh <= FR_H, "%s: outside the frame", what);
	CHECK(abs(dx - (FR_W - dx - dw)) <= 4 && abs(dy - (FR_H - dy - dh)) <= 1, "%s: not in the middle", what);
	CHECK(!(dw & 3) && !(dx & 3), "%s: not in fours", what);
	/* the shape, to within the rounding of the width */
	double want = view == HDMI_VIEW_43 ? 4.0 / 3 : (double) sw / sh;
	CHECK(fabs((double) dw / dh - want) < 5.0 / dh, "%s: shape %dx%d is not %.3f", what, dw, dh, want);
	if (view == HDMI_VIEW_43)
		CHECK(dw == 960 && dh == 720 && dx == 160 && dy == 0, "%s: 4:3 is %dx%d at %d,%d", what, dw, dh, dx, dy);

	CHECK(hdmi_scale_setup(&s, sx, sy, sw, sh, dx, dy, dw, dh, smooth) == 0, "%s: setup", what);

	for (int kind = 0; kind < 3; kind++) {
		fill(fb, kind);
		memset(frame, 0x5a, FR_W * FR_H * 3);
		/* everything, as the emulator's redraw of the whole buffer does it:
		   18 lines at a time */
		for (int y = 0; y < FB_H; y += 18)
			if (hdmi_scale_span(&s, 0, y, FB_W, 18, &ox, &oy, &ow, &oh))
				hdmi_scale_draw(&s, fb, FB_W, frame, ox, oy, ow, oh);
		double worst = 0;
		int bad = 0;
		for (int y = 0; y < FR_H; y++) {
			for (int x = 0; x < FR_W; x++) {
				const uint8_t *p = frame + (y * FR_W + x) * 3;
				if (x < dx || x >= dx + dw || y < dy || y >= dy + dh) {
					bad += p[0] != 0x5a || p[1] != 0x5a || p[2] != 0x5a;
					continue;
				}
				double rgb[3];
				reference(fb, &s, smooth, x - dx, y - dy, rgb);
				for (int k = 0; k < 3; k++)
					if (fabs(p[k] - rgb[k]) > worst)
						worst = fabs(p[k] - rgb[k]);
			}
		}
		CHECK(bad == 0, "%s: %d pixels written outside the picture's place", what, bad);
		/* two weights in 32nds, each up to 1/64 off, of 255, and rounding */
		CHECK(worst <= (smooth ? 9.5 : 0), "%s (pattern %d): off by %.1f", what, kind, worst);

		/* changes, pushed one by one, against all of it pushed again */
		for (int n = 0; n < 60; n++) {
			int w = 1 + rnd() % (n & 1 ? 12 : 300), h = 1 + rnd() % (n & 2 ? 3 : 120);
			int x = rnd() % FB_W, y = rnd() % FB_H;
			for (int yy = y; yy < y + h && yy < FB_H; yy++)
				for (int xx = x; xx < x + w && xx < FB_W; xx++)
					fb[yy * FB_W + xx] = rnd();
			/* (as the caller may: a part that sticks out of the buffer's
			   lines is its to cut, the columns are not) */
			if (h > FB_H - y)
				h = FB_H - y;
			if (hdmi_scale_span(&s, x, y, w, h, &ox, &oy, &ow, &oh)) {
				hdmi_scale_draw(&s, fb, FB_W, frame, ox, oy, ow, oh);
				/* no more of the frame than the change's own size
				   scaled, a pixel at each end for the mixing, and
				   the columns rounded out to fours: writes to the
				   frame are what costs time on the board */
				int cw = w < FB_W - x ? w : FB_W - x;
				CHECK(ow <= (cw * dw + sw - 1) / sw + 2 + 6 && oh <= (h * dh + sh - 1) / sh + 2,
				      "%s: a change of %dx%d reaches %dx%d of the frame", what, cw, h, ow, oh);
			}
		}
		memset(frame2, 0x5a, FR_W * FR_H * 3);
		if (hdmi_scale_span(&s, 0, 0, FB_W, FB_H, &ox, &oy, &ow, &oh))
			hdmi_scale_draw(&s, fb, FB_W, frame2, ox, oy, ow, oh);
		CHECK(memcmp(frame, frame2, FR_W * FR_H * 3) == 0, "%s (pattern %d): changes pushed singly differ from a whole redraw", what, kind);
	}

	/* a plain colour stays as it is */
	for (int i = 0; i < FB_W * FB_H; i++)
		fb[i] = 0xffff;
	if (hdmi_scale_span(&s, 0, 0, FB_W, FB_H, &ox, &oy, &ow, &oh))
		hdmi_scale_draw(&s, fb, FB_W, frame, ox, oy, ow, oh);
	int grey = 0;
	for (int y = dy; y < dy + dh; y++)
		for (int x = dx * 3; x < (dx + dw) * 3; x++)
			grey += frame[y * FR_W * 3 + x] != 0xff;
	CHECK(grey == 0, "%s: %d bytes of a white picture are not white", what, grey);
	free(fb); free(frame); free(frame2); free(mem);
}

int main(void)
{
	/* the picture sizes vga.c makes: text, modes 12h, 13h/0Dh, 10h, VBE
	   800x600 (which fills the buffer to its last pixel); and sizes it
	   does not make now, for the arithmetic: among them 364x400, whose
	   square width is no multiple of eight (the edges are cut to fours) */
	static const int sizes[][2] = { { 720, 400 }, { 640, 480 }, { 640, 400 }, { 640, 350 },
					{ 800, 600 }, { 640, 200 }, { 360, 400 }, { 320, 200 }, { 720, 480 },
					{ 364, 400 } };
	for (unsigned i = 0; i < sizeof(sizes) / sizeof(sizes[0]); i++)
		for (int view = HDMI_VIEW_43; view < HDMI_VIEW_N; view++)
			for (int smooth = 0; smooth < 2; smooth++)
				one(sizes[i][0], sizes[i][1], view, smooth);

	/* the square view's places, to the pixel (API.md and the web page's
	   mock quote them) */
	static const int places[][6] = {
		{ 720, 400, 0, 4, 1280, 711 }, { 640, 400, 64, 0, 1152, 720 },
		{ 320, 200, 64, 0, 1152, 720 }, { 640, 350, 0, 10, 1280, 700 },
		{ 640, 480, 160, 0, 960, 720 }, { 800, 600, 160, 0, 960, 720 },
	};
	for (unsigned i = 0; i < sizeof(places) / sizeof(places[0]); i++) {
		const int *p = places[i];
		int dx, dy, dw, dh;
		hdmi_scale_fit(HDMI_VIEW_SQUARE, p[0], p[1], FR_W, FR_H, &dx, &dy, &dw, &dh);
		CHECK(dx == p[2] && dy == p[3] && dw == p[4] && dh == p[5],
		      "%dx%d square is %dx%d at %d,%d, not %dx%d at %d,%d", p[0], p[1], dw, dh, dx, dy,
		      p[4], p[5], p[2], p[3]);
	}

	/* beside the drive panel (120 columns kept on the left): a picture
	   that leaves them free anyway stays where it was, a wider one is as
	   big as fits in the other 1160, in their middle */
	static const int beside[][7] = {
		{ HDMI_VIEW_SQUARE, 720, 400, 120, 38, 1160, 644 }, { HDMI_VIEW_SQUARE, 640, 400, 124, 0, 1152, 720 },
		{ HDMI_VIEW_SQUARE, 640, 350, 120, 43, 1160, 634 }, { HDMI_VIEW_SQUARE, 640, 480, 160, 0, 960, 720 },
		{ HDMI_VIEW_43, 720, 400, 160, 0, 960, 720 }, { HDMI_VIEW_43, 320, 200, 160, 0, 960, 720 },
		/* (just enough left free: stays in the middle) */
		{ HDMI_VIEW_SQUARE, 520, 360, 120, 0, 1040, 720 },
	};
	for (unsigned i = 0; i < sizeof(beside) / sizeof(beside[0]); i++) {
		const int *p = beside[i];
		int dx, dy, dw, dh;
		hdmi_scale_fit_beside(p[0], p[1], p[2], FR_W, FR_H, 120, &dx, &dy, &dw, &dh);
		CHECK(dx == p[3] && dy == p[4] && dw == p[5] && dh == p[6],
		      "%dx%d view %d beside the panel is %dx%d at %d,%d, not %dx%d at %d,%d", p[1], p[2], p[0],
		      dw, dh, dx, dy, p[5], p[6], p[3], p[4]);
		int ex, ey, ew, eh;
		hdmi_scale_fit(p[0], p[1], p[2], FR_W, FR_H, &ex, &ey, &ew, &eh);
		hdmi_scale_fit_beside(p[0], p[1], p[2], FR_W, FR_H, 0, &dx, &dy, &dw, &dh);
		CHECK(dx == ex && dy == ey && dw == ew && dh == eh, "%dx%d: nothing kept free is another place", p[1], p[2]);
	}
	{
		hdmi_scale_t s;
		void *mem = malloc(hdmi_scale_mem(FR_W, FR_H));
		int bad = 0;
		hdmi_scale_init(&s, mem, FR_W, FR_H);
		for (int view = HDMI_VIEW_43; view < HDMI_VIEW_N; view++) {
			for (int sw = 160; sw <= FB_W; sw++) {
				for (int sh = 100; sh <= FB_H; sh++) {
					int dx, dy, dw, dh;
					hdmi_scale_fit_beside(view, sw, sh, FR_W, FR_H, 120, &dx, &dy, &dw, &dh);
					if (dx < 120 || dy < 0 || dx + dw > FR_W || dy + dh > FR_H ||
					    (dx & 3) || (dw & 3) || dw < sw || dh < sh ||
					    (int64_t) dw * sh - (int64_t) sw * dh > (view == HDMI_VIEW_SQUARE ? (int64_t) sw : INT32_MAX) ||
					    hdmi_scale_setup(&s, 0, 0, sw, sh, dx, dy, dw, dh, 1) != 0) {
						if (!bad++)
							printf("FAIL: %dx%d view %d beside the panel: %dx%d at %d,%d\n", sw, sh, view, dw, dh, dx, dy);
					}
				}
			}
		}
		CHECK(bad == 0, "%d sizes from 160x100 to 800x600 get no good place beside the panel", bad);
		free(mem);
	}

	/* every size there could be: its place is in the frame, in fours, no
	   smaller than the picture, and the scaler takes it */
	{
		hdmi_scale_t s;
		void *mem = malloc(hdmi_scale_mem(FR_W, FR_H));
		int bad = 0;
		hdmi_scale_init(&s, mem, FR_W, FR_H);
		for (int view = HDMI_VIEW_43; view < HDMI_VIEW_N; view++) {
			for (int sw = 160; sw <= FB_W; sw++) {
				for (int sh = 100; sh <= FB_H; sh++) {
					int dx, dy, dw, dh;
					hdmi_scale_fit(view, sw, sh, FR_W, FR_H, &dx, &dy, &dw, &dh);
					if (dx < 0 || dy < 0 || dx + dw > FR_W || dy + dh > FR_H ||
					    (dx & 3) || (dw & 3) || dw < sw || dh < sh ||
					    hdmi_scale_setup(&s, 0, 0, sw, sh, dx, dy, dw, dh, 1) != 0) {
						if (!bad++)
							printf("FAIL: %dx%d view %d: %dx%d at %d,%d\n", sw, sh, view, dw, dh, dx, dy);
					}
				}
			}
		}
		CHECK(bad == 0, "%d sizes from 160x100 to 800x600 get no good place", bad);
		free(mem);
	}

	/* what setup must refuse */
	hdmi_scale_t s;
	void *mem = malloc(hdmi_scale_mem(FR_W, FR_H));
	int ox, oy, ow, oh;
	hdmi_scale_init(&s, mem, FR_W, FR_H);
	CHECK(!hdmi_scale_span(&s, 0, 0, FB_W, FB_H, &ox, &oy, &ow, &oh), "a span before any setup");
	CHECK(hdmi_scale_setup(&s, 0, 0, 800, 600, 240, 60, 640, 480, 1) == -1, "scaling down taken");
	CHECK(hdmi_scale_setup(&s, 0, 0, 0, 600, 160, 0, 960, 720, 1) == -1, "an empty picture taken");
	CHECK(hdmi_scale_setup(&s, 0, 0, 640, 480, 161, 0, 960, 720, 1) == -1, "a left edge not in fours taken");
	CHECK(hdmi_scale_setup(&s, 0, 0, 640, 480, 324, 0, 960, 720, 1) == -1, "a place past the frame's right edge taken");
	CHECK(hdmi_scale_setup(&s, 0, 0, 640, 480, 160, 1, 960, 720, 1) == -1, "a place past the frame's last line taken");
	CHECK(hdmi_scale_setup(&s, 80, 60, 640, 480, 160, 0, 960, 720, 1) == 0, "640x480 refused");
	CHECK(!hdmi_scale_span(&s, 0, 0, 80, 600, &ox, &oy, &ow, &oh), "a span left of the picture");
	CHECK(!hdmi_scale_span(&s, 0, 540, 800, 60, &ox, &oy, &ow, &oh), "a span below the picture");
	CHECK(hdmi_scale_span(&s, 80, 60, 2, 2, &ox, &oy, &ow, &oh) && ox == 160 && oy == 0 && ow == 4 && oh == 3,
	      "the first two pixels reach %d,%d %dx%d", ox, oy, ow, oh);
	free(mem);
	printf(fails ? "%d checks failed\n" : "scale-test: all right\n", fails);
	return fails != 0;
}
