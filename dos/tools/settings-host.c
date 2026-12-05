/*
 * Host test of the settings store (tiny386/esp/main/settings.c), run by
 * settings-test.sh, which gives it stand-ins for FreeRTOS, the log and NVS.
 * The NVS here is a small table that can be told to fail; the HDMI driver
 * and the codec are functions that note what they were given.  Checks:
 *  - the defaults, and that they reach the driver and the codec at start;
 *  - values: taken, refused, parsed from text and written back as text;
 *  - the menu's steps: lists go round, numbers stop at their ends and land
 *    on the step's grid from a value in between;
 *  - storing: only what changed, only at a save, read back at the next
 *    start; a stored value this firmware does not take gives the default;
 *  - a store that fails says so, and the next save writes it after all;
 *  - a codec that fails is reported, and the value is the setting's all the
 *    same.
 */
#include <stdio.h>
#include <string.h>
#include "nvs_flash.h"
#include "settings.h"
#include "hdmi_scale.h"

static int fails;
#define CHECK(c, ...) do { if (!(c)) { fails++; printf("FAIL (line %d): ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

/* ---- the stand-ins ---- */
static struct { char key[16]; int32_t value; int used; } nvs[16];
int nvs_fail_set, nvs_fail_commit, nvs_fail_open, nvs_sets, nvs_commits;

esp_err_t nvs_open(const char *ns, int mode, nvs_handle_t *h)
{
	int any = 0;
	(void) mode;
	*h = 1;
	if (strcmp(ns, "settings") != 0 || nvs_fail_open)
		return ESP_FAIL;
	for (int i = 0; i < 16; i++)
		any |= nvs[i].used;
	/* as the real one: a namespace nothing was written to is not there
	   for a reader */
	return any || mode == NVS_READWRITE ? ESP_OK : ESP_ERR_NVS_NOT_FOUND;
}
esp_err_t nvs_get_i32(nvs_handle_t h, const char *key, int32_t *v)
{
	(void) h;
	for (int i = 0; i < 16; i++) {
		if (nvs[i].used && strcmp(nvs[i].key, key) == 0) {
			*v = nvs[i].value;
			return ESP_OK;
		}
	}
	return ESP_ERR_NVS_NOT_FOUND;
}
esp_err_t nvs_set_i32(nvs_handle_t h, const char *key, int32_t v)
{
	int slot = -1;
	(void) h;
	nvs_sets++;
	if (nvs_fail_set || strlen(key) > 15)
		return ESP_FAIL;
	for (int i = 0; i < 16; i++) {
		if (nvs[i].used && strcmp(nvs[i].key, key) == 0)
			slot = i;
		else if (!nvs[i].used && slot < 0)
			slot = i;
	}
	strcpy(nvs[slot].key, key);
	nvs[slot].value = v;
	nvs[slot].used = 1;
	return ESP_OK;
}
esp_err_t nvs_commit(nvs_handle_t h)
{
	(void) h;
	nvs_commits++;
	return nvs_fail_commit ? ESP_FAIL : ESP_OK;
}
void nvs_close(nvs_handle_t h) { (void) h; }
const char *esp_err_to_name(esp_err_t e) { return e == ESP_OK ? "ESP_OK" : "ESP_FAIL"; }

static int view = -1, smooth = -1, view_calls, volume = -1, volume_calls, volume_fail;
void lcd_view_set(int v, int s) { view = v; smooth = s; view_calls++; }
static int panel = -1, panel_calls;
void lcd_panel_set(int on) { panel = on; panel_calls++; }
int i2s_set_volume(int percent) { volume = percent; volume_calls++; return volume_fail ? -1 : 0; }
extern volatile int settings_graphics_fps;

static int stored(const char *key)
{
	int32_t v = -999;
	nvs_get_i32(1, key, &v);
	return v;
}

int main(void)
{
	char text[64];
	int v;

	/* a new board: the defaults, in force */
	settings_init();
	CHECK(settings_get(SET_SCALE) == HDMI_VIEW_1X && settings_get(SET_FILTER) == 1 &&
	      settings_get(SET_GFX_FPS) == 10 && settings_get(SET_VOLUME) == 80 &&
	      settings_get(SET_PANEL) == 1 && panel == 1, "the defaults");
	/* the drive panel: off and on, by name, and in force at once */
	CHECK(settings_parse(SET_PANEL, "off", &v) == SET_OK && v == 0 && settings_set(SET_PANEL, v) == SET_OK && panel == 0,
	      "panel off");
	CHECK(settings_set(SET_PANEL, 2) == SET_ERR_VALUE && settings_parse(SET_PANEL, "1", &v) == SET_ERR_VALUE,
	      "a panel value that is none");
	CHECK(settings_set(SET_PANEL, settings_next(SET_PANEL, 1)) == SET_OK && panel == 1 && settings_find("panel") == SET_PANEL,
	      "panel on again");
	CHECK(view == HDMI_VIEW_1X && smooth == 1 && volume == 80 && settings_graphics_fps == 10,
	      "the defaults did not reach the driver, the codec or vga.c (%d %d %d %d)", view, smooth, volume,
	      (int) settings_graphics_fps);
	CHECK(settings_save() == SET_OK && nvs_sets == 0, "a save with nothing changed wrote %d values", nvs_sets);
	CHECK(settings_find("volume") == SET_VOLUME && settings_find("scale") == SET_SCALE &&
	      settings_find("nothing") == -1 && settings_find("") == -1, "settings_find");
	CHECK(settings_info(SET_COUNT) == NULL && settings_info(-1) == NULL && settings_info(0) != NULL, "settings_info");

	/* values */
	volume_calls = view_calls = 0;
	CHECK(settings_set(SET_VOLUME, 35) == SET_OK && volume == 35 && settings_get(SET_VOLUME) == 35, "volume 35");
	CHECK(settings_set(SET_VOLUME, 35) == SET_OK && volume_calls == 1, "the same value again went to the codec again");
	CHECK(settings_set(SET_VOLUME, 101) == SET_ERR_VALUE && settings_set(SET_VOLUME, -1) == SET_ERR_VALUE &&
	      settings_get(SET_VOLUME) == 35, "volume 101 or -1 taken");
	CHECK(settings_set(SET_GFX_FPS, 4) == SET_ERR_VALUE && settings_set(SET_GFX_FPS, 31) == SET_ERR_VALUE &&
	      settings_set(SET_GFX_FPS, 30) == SET_OK && settings_graphics_fps == 30, "graphics refresh's ends");
	CHECK(settings_set(SET_SCALE, HDMI_VIEW_N) == SET_ERR_VALUE && settings_set(SET_SCALE, -1) == SET_ERR_VALUE,
	      "a picture size that is none taken");
	CHECK(settings_set(SET_SCALE, HDMI_VIEW_43) == SET_OK && view == HDMI_VIEW_43 && smooth == 1, "scale 4:3");
	CHECK(settings_set(SET_FILTER, 0) == SET_OK && view == HDMI_VIEW_43 && smooth == 0, "filter sharp keeps the size");
	CHECK(settings_set(SET_COUNT, 0) == SET_ERR_VALUE && settings_set(-1, 0) == SET_ERR_VALUE, "an id that is none");
	CHECK(stored("volume") == -999, "a value was stored before any save");

	/* as text */
	settings_value_text(SET_SCALE, HDMI_VIEW_43, text, sizeof(text));
	CHECK(strcmp(text, "4:3") == 0, "4:3 is written %s", text);
	settings_value_text(SET_VOLUME, 35, text, sizeof(text));
	CHECK(strcmp(text, "35") == 0, "35 is written %s", text);
	settings_value_name(SET_VOLUME, 0, text, sizeof(text));
	CHECK(strcmp(text, "Off") == 0, "volume 0 is called %s", text);
	settings_value_name(SET_VOLUME, 35, text, sizeof(text));
	CHECK(strcmp(text, "35 %") == 0, "volume 35 is called %s", text);
	settings_value_name(SET_SCALE, HDMI_VIEW_SQUARE, text, sizeof(text));
	CHECK(strcmp(text, "Largest, square pixels") == 0, "square is called %s", text);
	settings_value_name(SET_SCALE, 7, text, sizeof(text));
	CHECK(strcmp(text, "?") == 0, "a value that is none is called %s", text);
	CHECK(settings_parse(SET_SCALE, "square", &v) == SET_OK && v == HDMI_VIEW_SQUARE, "square is not read");
	CHECK(settings_parse(SET_SCALE, "1x", &v) == SET_OK && v == HDMI_VIEW_1X, "1x is not read");
	CHECK(settings_parse(SET_SCALE, "stretch", &v) == SET_ERR_VALUE && settings_parse(SET_SCALE, "1", &v) == SET_ERR_VALUE &&
	      settings_parse(SET_SCALE, "", &v) == SET_ERR_VALUE && settings_parse(SET_SCALE, "4:3 ", &v) == SET_ERR_VALUE,
	      "a size that is none is read");
	CHECK(settings_parse(SET_VOLUME, "0", &v) == SET_OK && v == 0 && settings_parse(SET_VOLUME, "100", &v) == SET_OK && v == 100,
	      "0 and 100 are not read");
	static const char *const no_numbers[] = { "", "80x", "101", "-1", "99999999999", "4:3", " ", "8 0", "0x10" };
	for (unsigned i = 0; i < sizeof(no_numbers) / sizeof(no_numbers[0]); i++)
		CHECK(settings_parse(SET_VOLUME, no_numbers[i], &v) == SET_ERR_VALUE, "\"%s\" is read as a volume", no_numbers[i]);
	CHECK(settings_parse(SET_COUNT, "1", &v) == SET_ERR_VALUE, "a value for an id that is none");

	/* the menu's steps */
	settings_set(SET_VOLUME, 33);
	CHECK(settings_next(SET_VOLUME, 1) == 35 && settings_next(SET_VOLUME, -1) == 30, "33 steps to %d and %d",
	      settings_next(SET_VOLUME, 1), settings_next(SET_VOLUME, -1));
	settings_set(SET_VOLUME, 35);
	CHECK(settings_next(SET_VOLUME, 1) == 40 && settings_next(SET_VOLUME, -1) == 30, "35 steps to %d and %d",
	      settings_next(SET_VOLUME, 1), settings_next(SET_VOLUME, -1));
	settings_set(SET_VOLUME, 0);
	CHECK(settings_next(SET_VOLUME, -1) == 0 && settings_next(SET_VOLUME, 1) == 5, "0 steps wrongly");
	settings_set(SET_VOLUME, 100);
	CHECK(settings_next(SET_VOLUME, 1) == 100 && settings_next(SET_VOLUME, -1) == 95, "100 steps wrongly");
	settings_set(SET_VOLUME, 98);
	CHECK(settings_next(SET_VOLUME, 1) == 100 && settings_next(SET_VOLUME, -1) == 95, "98 steps wrongly");
	settings_set(SET_GFX_FPS, 5);
	CHECK(settings_next(SET_GFX_FPS, -1) == 5 && settings_next(SET_GFX_FPS, 1) == 10, "graphics 5 steps wrongly");
	settings_set(SET_GFX_FPS, 7);
	CHECK(settings_next(SET_GFX_FPS, -1) == 5 && settings_next(SET_GFX_FPS, 1) == 10, "graphics 7 steps wrongly");
	settings_set(SET_SCALE, HDMI_VIEW_SQUARE);
	CHECK(settings_next(SET_SCALE, 1) == HDMI_VIEW_1X && settings_next(SET_SCALE, -1) == HDMI_VIEW_43, "the sizes do not go round");
	settings_set(SET_SCALE, HDMI_VIEW_1X);
	CHECK(settings_next(SET_SCALE, -1) == HDMI_VIEW_SQUARE && settings_next(SET_SCALE, 1) == HDMI_VIEW_43, "the sizes do not go round back");
	settings_set(SET_FILTER, 1);
	CHECK(settings_next(SET_FILTER, 1) == 0 && settings_next(SET_FILTER, -1) == 0, "the two filters do not go round");

	/* storing: scale 1x and filter smooth are the defaults again, so only
	   the two numbers are written */
	settings_set(SET_VOLUME, 35);
	nvs_sets = nvs_commits = 0;
	CHECK(settings_save() == SET_OK && nvs_sets == 2 && nvs_commits == 1 && stored("volume") == 35 &&
	      stored("gfx_fps") == 7 && stored("scale") == -999, "a save wrote %d values, %d commits", nvs_sets, nvs_commits);
	CHECK(settings_save() == SET_OK && nvs_sets == 2, "a second save wrote again");

	/* a store that fails: said, in force, and written by the next save */
	settings_set(SET_SCALE, HDMI_VIEW_43);
	nvs_fail_set = 1;
	CHECK(settings_save() == SET_ERR_NOTSAVED && settings_get(SET_SCALE) == HDMI_VIEW_43 && stored("scale") == -999,
	      "a failing store was not reported");
	nvs_fail_set = 0;
	nvs_fail_commit = 1;
	CHECK(settings_save() == SET_ERR_NOTSAVED, "a failing commit was not reported");
	nvs_fail_commit = 0;
	nvs_fail_open = 1;
	CHECK(settings_save() == SET_ERR_NOTSAVED, "a store that does not open was not reported");
	nvs_fail_open = 0;
	CHECK(settings_save() == SET_OK && stored("scale") == HDMI_VIEW_43, "the save after a failed one did not write");

	/* the next start: what was stored is in force */
	view = smooth = volume = -1;
	settings_init();
	CHECK(settings_get(SET_SCALE) == HDMI_VIEW_43 && settings_get(SET_VOLUME) == 35 && settings_get(SET_GFX_FPS) == 7 &&
	      settings_get(SET_FILTER) == 1, "what was stored is not what a start reads");
	CHECK(view == HDMI_VIEW_43 && smooth == 1 && volume == 35 && settings_graphics_fps == 7, "and it is not in force");

	/* the drive panel turned off: stored, and off at the next start (the
	   driver is told at start, or the panel would be there all the same) */
	CHECK(settings_set(SET_PANEL, 0) == SET_OK && settings_save() == SET_OK && stored("panel") == 0, "panel off is not stored");
	panel = -1;
	settings_init();
	CHECK(settings_get(SET_PANEL) == 0 && panel == 0, "panel off is not what a start reads and puts in force (%d)", panel);

	/* a stored value this firmware does not take: the default, and that
	   is written at the next save */
	nvs_set_i32(1, "volume", 250);
	nvs_set_i32(1, "scale", 9);
	nvs_set_i32(1, "panel", 2);
	settings_init();
	CHECK(settings_get(SET_VOLUME) == 80 && settings_get(SET_SCALE) == HDMI_VIEW_1X && settings_get(SET_GFX_FPS) == 7 &&
	      settings_get(SET_PANEL) == 1 && panel == 1,
	      "stored values that are none are not replaced by the defaults");
	CHECK(settings_save() == SET_OK && stored("volume") == 80 && stored("scale") == HDMI_VIEW_1X && stored("panel") == 1,
	      "the defaults did not replace them in the store (%d, %d, %d)", stored("volume"), stored("scale"), stored("panel"));

	/* a store that cannot be read: the defaults */
	nvs_fail_open = 1;
	settings_init();
	CHECK(settings_get(SET_GFX_FPS) == 10, "a store that cannot be read did not give the defaults");
	nvs_fail_open = 0;
	settings_init();
	CHECK(settings_get(SET_GFX_FPS) == 7, "and the store is not read again when it can be");

	/* the codec fails: said, and the value is the setting's */
	volume_fail = 1;
	CHECK(settings_set(SET_VOLUME, 20) == SET_ERR_DEVICE && settings_get(SET_VOLUME) == 20, "a failing codec was not reported");
	volume_fail = 0;

	/* back to the defaults: only what differs goes out, and it is stored */
	settings_set(SET_SCALE, HDMI_VIEW_SQUARE);
	settings_set(SET_PANEL, 0);
	volume_calls = view_calls = panel_calls = 0;
	CHECK(settings_defaults() == SET_OK && settings_get(SET_SCALE) == HDMI_VIEW_1X && settings_get(SET_VOLUME) == 80 &&
	      settings_get(SET_GFX_FPS) == 10 && volume == 80 && view == HDMI_VIEW_1X && settings_graphics_fps == 10,
	      "the defaults are not back");
	CHECK(volume_calls == 1 && view_calls == 1 && panel_calls == 1, "the defaults went out %d, %d and %d times",
	      volume_calls, view_calls, panel_calls);
	CHECK(settings_get(SET_PANEL) == 1 && panel == 1, "the drive panel is not back on with the defaults");
	CHECK(stored("gfx_fps") == 10 && stored("volume") == 80 && stored("scale") == HDMI_VIEW_1X && stored("panel") == 1,
	      "the defaults are not stored");
	settings_set(SET_VOLUME, 5);
	settings_save();
	nvs_fail_set = 1;
	CHECK(settings_defaults() == SET_ERR_NOTSAVED && settings_get(SET_VOLUME) == 80, "defaults that could not be stored were not reported");
	nvs_fail_set = 0;

	/* every text the three front ends show for an error is one */
	CHECK(strstr(settings_strerror(SET_ERR_NOTSAVED), "could not be stored") && settings_strerror(SET_ERR_VALUE)[0] &&
	      settings_strerror(SET_ERR_DEVICE)[0] && settings_strerror(99)[0], "settings_strerror");

	printf(fails ? "%d checks failed\n" : "settings-test: all right\n", fails);
	return fails != 0;
}
