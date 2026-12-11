/*
 * SPDX-FileCopyrightText: 2026 Espressif Systems (Shanghai) CO LTD
 *
 * SPDX-License-Identifier: Apache-2.0
 */
/* Get recv router csi

   This example code is in the Public Domain (or CC0 licensed, at your option.)

   Unless required by applicable law or agreed to in writing, this
   software is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR
   CONDITIONS OF ANY KIND, either express or implied.
*/
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <stdarg.h>

#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "freertos/event_groups.h"

#include "nvs_flash.h"

#include "esp_mac.h"
#include "rom/ets_sys.h"
#include "esp_log.h"
#include "esp_wifi.h"
#include "esp_netif.h"
#include "esp_now.h"

#include "lwip/inet.h"
#include "lwip/netdb.h"
#include "lwip/sockets.h"
#include "ping/ping_sock.h"

#include "protocol_examples_common.h"
#include "esp_csi_gain_ctrl.h"
#include "mqtt_sender.h"

#include "csi_queue.h"

#include <time.h>
#include "esp_netif_sntp.h"
#include "esp_err.h"


#define CONFIG_SEND_FREQUENCY      20   // 100->20Hz: 라우터 ICMP throttle 회피(100Hz면 ~1.5s뒤 응답끊김). 재실감지엔 충분
#if CONFIG_IDF_TARGET_ESP32C5 || CONFIG_IDF_TARGET_ESP32C61
#define CSI_FORCE_LLTF                      0
#endif
#define CONFIG_FORCE_GAIN                   0

#if CONFIG_IDF_TARGET_ESP32S3 || CONFIG_IDF_TARGET_ESP32C3 || CONFIG_IDF_TARGET_ESP32C5 || CONFIG_IDF_TARGET_ESP32C6 || CONFIG_IDF_TARGET_ESP32C61
#define CONFIG_GAIN_CONTROL                 1
#endif

#if ESP_IDF_VERSION >= ESP_IDF_VERSION_VAL(6, 0, 0)
#define ESP_IF_WIFI_STA ESP_MAC_WIFI_STA
#endif

#define CSI_SERIAL_OUTPUT 0

static const char *TAG = "csi_recv_router";

static bool csi_append(char *buffer, size_t capacity,
                       size_t *offset, const char *format, ...)
{
    if (*offset >= capacity) {
        return false;
    }

    va_list args;
    va_start(args, format);

    int written = vsnprintf(
        buffer + *offset,
        capacity - *offset,
        format,
        args
    );

    va_end(args);

    if (written < 0 ||
        (size_t)written >= capacity - *offset) {
        return false;
    }

    *offset += written;

    return true;
}

static void wifi_csi_rx_cb(void *ctx, wifi_csi_info_t *info)
{
    if (!info || !info->buf || info->len == 0) {
        ESP_LOGW(TAG, "Invalid CSI data");
        return;
    }

    if (memcmp(info->mac, ctx, 6)) {
        return;
    }

    const wifi_pkt_rx_ctrl_t *rx_ctrl = &info->rx_ctrl;

    static int s_count = 0;
    float compensate_gain = 1.0f;

    static uint8_t agc_gain = 0;
    static int8_t fft_gain = 0;

#if CONFIG_GAIN_CONTROL
    static uint8_t agc_gain_baseline = 0;
    static int8_t fft_gain_baseline = 0;

    esp_csi_gain_ctrl_get_rx_gain(
        rx_ctrl, &agc_gain, &fft_gain
    );

    if (s_count < 100) {
        esp_csi_gain_ctrl_record_rx_gain(
            agc_gain, fft_gain
        );
    } else if (s_count == 100) {
        esp_csi_gain_ctrl_get_rx_gain_baseline(
            &agc_gain_baseline,
            &fft_gain_baseline
        );

#if CONFIG_FORCE_GAIN
        esp_csi_gain_ctrl_set_rx_force_gain(
            agc_gain_baseline,
            fft_gain_baseline
        );

        ESP_LOGI(TAG, "fft_force %d, agc_force %d",
                 fft_gain_baseline,
                 agc_gain_baseline);
#endif
    }

    esp_csi_gain_ctrl_get_gain_compensation(
        &compensate_gain,
        agc_gain,
        fft_gain
    );
#endif

    /* CSI 문자열 생성용 버퍼 */
    static char csi_data[CSI_MAX_DATA_LEN];
    size_t offset = 0;
    bool success;

    /* 기존 CSV 메타데이터 구성 */
    success = csi_append(
        csi_data,
        sizeof(csi_data),
        &offset,
        "CSI_DATA,%d," MACSTR
        ",%d,%d,%d,%d,%d,%d,%d,%d,%d,%d"
        ",%d,%d,%d,%d,%d,%u,%d,%d,%d",
        s_count,
        MAC2STR(info->mac),
        rx_ctrl->rssi,
        rx_ctrl->rate,
        rx_ctrl->sig_mode,
        rx_ctrl->mcs,
        rx_ctrl->cwb,
        rx_ctrl->smoothing,
        rx_ctrl->not_sounding,
        rx_ctrl->aggregation,
        rx_ctrl->stbc,
        rx_ctrl->fec_coding,
        rx_ctrl->sgi,
        rx_ctrl->noise_floor,
        rx_ctrl->ampdu_cnt,
        rx_ctrl->channel,
        rx_ctrl->secondary_channel,
        rx_ctrl->timestamp,
        rx_ctrl->ant,
        rx_ctrl->sig_len,
        rx_ctrl->sig_mode
    );

    if (!success) {
        s_count++;
        return;
    }

    /* CSI 길이 및 배열 시작 */
    success = csi_append(
        csi_data,
        sizeof(csi_data),
        &offset,
        ",%d,%d,\"[%d",
        info->len,
        info->first_word_invalid,
        (int16_t)(compensate_gain * info->buf[0])
    );

    if (!success) {
        s_count++;
        return;
    }

    /* CSI 배열 구성 */
    for (int i = 1; i < info->len; i++) {
        success = csi_append(
            csi_data,
            sizeof(csi_data),
            &offset,
            ",%d",
            (int16_t)(compensate_gain * info->buf[i])
        );

        if (!success) {
            s_count++;
            return;
        }
    }

    /* CSV 문자열 완성 */
    success = csi_append(
        csi_data,
        sizeof(csi_data),
        &offset,
        "]\"\n"
    );

    if (!success) {
        s_count++;
        return;
    }

    /* 시리얼 출력 선택 */
#if CSI_SERIAL_OUTPUT
    ets_printf("%s", csi_data);
#endif

    /* MQTT 송신 Queue에 저장 */
    static unsigned int dropped_count = 0;

    if (!csi_queue_push(csi_data)) {
        dropped_count++;

        if (dropped_count % 100 == 1) {
            ESP_LOGW(TAG, "Dropped CSI packets: %u",
                     dropped_count);
        }
    }

    s_count++;
}

static void wifi_csi_init()
{
    /**
     * @brief In order to ensure the compatibility of routers, only LLTF sub-carriers are selected.
     */
#if CONFIG_IDF_TARGET_ESP32C5 || CONFIG_IDF_TARGET_ESP32C61
    wifi_csi_config_t csi_config = {
        .enable                   = true,
        .acquire_csi_legacy       = true,
        .acquire_csi_force_lltf   = CSI_FORCE_LLTF,
        .acquire_csi_ht20         = true,
        .acquire_csi_ht40         = true,
        .acquire_csi_vht          = false,
        .acquire_csi_su           = false,
        .acquire_csi_mu           = false,
        .acquire_csi_dcm          = false,
        .acquire_csi_beamformed   = false,
        .acquire_csi_he_stbc_mode = 2,
        .val_scale_cfg            = 0,
        .dump_ack_en              = false,
        .reserved                 = false
    };
#elif CONFIG_IDF_TARGET_ESP32C6
    wifi_csi_config_t csi_config = {
        .enable                 = true,
        .acquire_csi_legacy     = true,
        .acquire_csi_ht20       = true,
        .acquire_csi_ht40       = true,
        .acquire_csi_su         = false,
        .acquire_csi_mu         = false,
        .acquire_csi_dcm        = false,
        .acquire_csi_beamformed = false,
        .acquire_csi_he_stbc    = 2,
        .val_scale_cfg          = false,
        .dump_ack_en            = false,
        .reserved               = false
    };
#else
    wifi_csi_config_t csi_config = {
        .lltf_en           = true,
        .htltf_en          = false,
        .stbc_htltf2_en    = false,
        .ltf_merge_en      = true,
        .channel_filter_en = true,
        .manu_scale        = true,
        .shift             = true,
    };
#endif
    static wifi_ap_record_t s_ap_info = {0};
    ESP_ERROR_CHECK(esp_wifi_sta_get_ap_info(&s_ap_info));
    ESP_ERROR_CHECK(esp_wifi_set_csi_config(&csi_config));
    ESP_ERROR_CHECK(esp_wifi_set_csi_rx_cb(wifi_csi_rx_cb, s_ap_info.bssid));
    ESP_ERROR_CHECK(esp_wifi_set_csi(true));
}

static esp_err_t wifi_ping_router_start()
{
    static esp_ping_handle_t ping_handle = NULL;

    esp_ping_config_t ping_config = ESP_PING_DEFAULT_CONFIG();
    ping_config.count             = 0;
    ping_config.interval_ms       = 1000 / CONFIG_SEND_FREQUENCY;
    ping_config.task_stack_size   = 3072;
    ping_config.data_size         = 1;

    esp_netif_ip_info_t local_ip;
    esp_netif_get_ip_info(esp_netif_get_handle_from_ifkey("WIFI_STA_DEF"), &local_ip);
    ESP_LOGI(TAG, "got ip:" IPSTR ", gw: " IPSTR, IP2STR(&local_ip.ip), IP2STR(&local_ip.gw));
    ping_config.target_addr.u_addr.ip4.addr = ip4_addr_get_u32(&local_ip.gw);
    ping_config.target_addr.type = ESP_IPADDR_TYPE_V4;

    esp_ping_callbacks_t cbs = { 0 };
    esp_ping_new_session(&ping_config, &cbs, &ping_handle);
    esp_ping_start(ping_handle);

    return ESP_OK;
}

static esp_err_t sync_time(void)
{
    ESP_LOGI(TAG, "Starting SNTP time synchronization");

    esp_sntp_config_t config =
        ESP_NETIF_SNTP_DEFAULT_CONFIG("pool.ntp.org");

    esp_err_t err = esp_netif_sntp_init(&config);

    if (err != ESP_OK) {
        ESP_LOGE(TAG, "SNTP initialization failed");
        return err;
    }

    err = esp_netif_sntp_sync_wait(pdMS_TO_TICKS(30000));

    if (err != ESP_OK) {
        ESP_LOGE(TAG, "Time synchronization failed");
        esp_netif_sntp_deinit();
        return err;
    }

    time_t now;
    struct tm timeinfo;
    char time_str[64];

    time(&now);
    gmtime_r(&now, &timeinfo);

    strftime(
        time_str,
        sizeof(time_str),
        "%Y-%m-%d %H:%M:%S UTC",
        &timeinfo
    );

    ESP_LOGI(TAG, "Time synchronized: %s", time_str);

    return ESP_OK;
}

void app_main()
{
    ESP_ERROR_CHECK(nvs_flash_init());
    ESP_ERROR_CHECK(esp_netif_init());
    ESP_ERROR_CHECK(esp_event_loop_create_default());

    ESP_ERROR_CHECK(example_connect());

    // SNTP 시간 동기화
    if (sync_time() != ESP_OK) {
        ESP_LOGE(TAG, "Cannot start secure MQTT without time sync");
        return;
    }

    mqtt_sender_init();

    csi_queue_init();

    wifi_csi_init();

    wifi_ping_router_start();
}
