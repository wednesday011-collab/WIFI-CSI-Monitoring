#include <string.h>

#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "freertos/queue.h"

#include "esp_log.h"

#include "csi_queue.h"
#include "mqtt_sender.h"

static const char *TAG = "CSI_QUEUE";

typedef struct {
    char data[CSI_MAX_DATA_LEN];
} csi_packet_t;

static QueueHandle_t csi_queue = NULL;


/* MQTT 송신 Task */
static void csi_send_task(void *pvParameters)
{
    csi_packet_t packet;

    while (1)
    {
        if (xQueueReceive(csi_queue,
                          &packet,
                          portMAX_DELAY) == pdTRUE)
        {
            mqtt_sender_publish(packet.data);
        }
    }
}


/* Queue 및 Task 초기화 */
void csi_queue_init(void)
{
    if (csi_queue != NULL)
    {
        return;
    }

    csi_queue = xQueueCreate(
        CSI_QUEUE_LENGTH,
        sizeof(csi_packet_t)
    );

    if (csi_queue == NULL)
    {
        ESP_LOGE(TAG, "Queue creation failed");
        return;
    }

    BaseType_t result = xTaskCreate(
        csi_send_task,
        "csi_send_task",
        6144,
        NULL,
        5,
        NULL
    );

    if (result != pdPASS)
    {
        vQueueDelete(csi_queue);
        csi_queue = NULL;

        ESP_LOGE(TAG, "Task creation failed");
        return;
    }

    ESP_LOGI(TAG, "CSI Queue initialized");
}


/* CSI 데이터를 Queue에 저장 */
bool csi_queue_push(const char *data)
{
    if (csi_queue == NULL || data == NULL)
    {
        return false;
    }

    size_t len = strlen(data);

    if (len >= CSI_MAX_DATA_LEN)
    {
        return false;
    }

    csi_packet_t packet = {0};

    memcpy(packet.data, data, len + 1);

    return xQueueSend(csi_queue,
                      &packet,
                      0) == pdTRUE;
}