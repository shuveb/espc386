#!/bin/sh
# Checks the firmware's settings store on this machine: builds
# tiny386/esp/main/settings.c with settings-host.c (what it checks is said
# there) against stand-ins for the FreeRTOS, log and NVS headers, made here.
# Needs cc.
#
#   dos/tools/settings-test.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
src=$here/../../tiny386/esp/main
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/inc/freertos"
cat > "$tmp/inc/freertos/FreeRTOS.h" <<EOT
#define portMAX_DELAY 0
EOT
# (one task here: a lock that is there and does nothing)
cat > "$tmp/inc/freertos/semphr.h" <<EOT
typedef int SemaphoreHandle_t;
#define xSemaphoreCreateMutex() 1
#define xSemaphoreTake(l, t) ((void) (l))
#define xSemaphoreGive(l) ((void) (l))
EOT
# (the firmware's warnings and errors are expected here: not shown)
cat > "$tmp/inc/esp_log.h" <<EOT
static inline void log_none(const char *text, ...) { (void) text; }
#define ESP_LOGE(tag, ...) ((void) (tag), log_none(__VA_ARGS__))
#define ESP_LOGW(tag, ...) ((void) (tag), log_none(__VA_ARGS__))
#define ESP_LOGI(tag, ...) ((void) (tag), log_none(__VA_ARGS__))
EOT
cat > "$tmp/inc/nvs_flash.h" <<EOT
#include <stdint.h>
typedef int esp_err_t;
typedef int nvs_handle_t;
#define ESP_OK 0
#define ESP_FAIL -1
#define ESP_ERR_NVS_NOT_FOUND 0x1102
enum { NVS_READONLY, NVS_READWRITE };
esp_err_t nvs_open(const char *ns, int mode, nvs_handle_t *h);
esp_err_t nvs_get_i32(nvs_handle_t h, const char *key, int32_t *v);
esp_err_t nvs_set_i32(nvs_handle_t h, const char *key, int32_t v);
esp_err_t nvs_commit(nvs_handle_t h);
void nvs_close(nvs_handle_t h);
const char *esp_err_to_name(esp_err_t e);
EOT

san="-fsanitize=address,undefined -fno-sanitize-recover=undefined"
if ! cc $san -o "$tmp/t" -x c - 2> /dev/null <<EOT
int main(void) { return 0; }
EOT
then
	san=
fi
# as the board's header has them
cc -Wall -Wextra -Werror -O1 -g $san -DUSE_DISKMGR -DUSE_LCD_HDMI_LT8912B -DVGA_GRAPHIC_FPS_CAP=10 \
	-I"$tmp/inc" -I"$src" -o "$tmp/settings" "$here/settings-host.c" "$src/settings.c"
"$tmp/settings"
