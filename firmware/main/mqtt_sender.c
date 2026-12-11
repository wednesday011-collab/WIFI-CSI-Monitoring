#include <stdbool.h>
#include <stdint.h>
#include <stdatomic.h>

#include "mqtt_sender.h"
#include "mqtt_config.h"
#include "mqtt_client.h"
#include "esp_log.h"
#include "esp_err.h"

// 펌웨어에 포함된 CA 인증서
extern const uint8_t ca_crt_start[]
    asm("_binary_ca_crt_start");

static const char *TAG = "MQTT_SENDER";

static esp_mqtt_client_handle_t mqtt_client = NULL;
static atomic_bool mqtt_connected = false;


static void mqtt_event_handler(void *handler_args,
                               esp_event_base_t base,
                               int32_t event_id,
                               void *event_data)
{
    esp_mqtt_event_handle_t event = event_data;

    switch (event_id)
    {
        case MQTT_EVENT_CONNECTED:
            mqtt_connected = true;

            ESP_LOGI(TAG, "Secure MQTT Broker connected");

            mqtt_sender_publish("ESP32_MQTTS_TEST");
            break;

        case MQTT_EVENT_DISCONNECTED:
            mqtt_connected = false;

            ESP_LOGW(TAG, "MQTT Broker disconnected");
            break;

        case MQTT_EVENT_ERROR:
            ESP_LOGE(TAG, "MQTT connection error");

            if (event != NULL &&
                event->error_handle != NULL)
            {
                ESP_LOGE(
                    TAG,
                    "Error type: %d",
                    event->error_handle->error_type
                );

                ESP_LOGE(
                    TAG,
                    "ESP-TLS error: 0x%x",
                    event->error_handle->esp_tls_last_esp_err
                );

                ESP_LOGE(
                    TAG,
                    "TLS stack error: 0x%x",
                    event->error_handle->esp_tls_stack_err
                );

                ESP_LOGE(
                    TAG,
                    "Certificate verify flags: 0x%x",
                    event->error_handle->esp_tls_cert_verify_flags
                );
            }

            break;

        default:
            break;
    }
}


void mqtt_sender_init(void)
{
    esp_mqtt_client_config_t mqtt_cfg = {
        .broker.address.uri = MQTT_URI,

        .broker.verification.certificate =
            (const char *)ca_crt_start,

        .broker.verification.skip_cert_common_name_check =
            false,

        .credentials.username = MQTT_USERNAME,

        .credentials.authentication.password =
            MQTT_PASSWORD,

        .credentials.client_id = "ESP32_CSI_001",

        .network.reconnect_timeout_ms = 5000,

        .network.timeout_ms = 10000,
    };

    ESP_LOGI(TAG, "Connecting to %s", MQTT_URI);

    mqtt_client = esp_mqtt_client_init(&mqtt_cfg);

    if (mqtt_client == NULL)
    {
        ESP_LOGE(TAG, "MQTT initialization failed");
        return;
    }

    ESP_ERROR_CHECK(esp_mqtt_client_register_event(
        mqtt_client,
        ESP_EVENT_ANY_ID,
        mqtt_event_handler,
        NULL
    ));

    ESP_ERROR_CHECK(esp_mqtt_client_start(mqtt_client));
}


void mqtt_sender_publish(const char *data)
{
    if (mqtt_client == NULL || !mqtt_connected)
    {
        return;
    }

    esp_mqtt_client_publish(
        mqtt_client,
        MQTT_TOPIC,
        data,
        0,
        0,
        0
    );
}