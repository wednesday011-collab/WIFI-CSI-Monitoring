idf_component_register(
    SRCS
        "app_main.c"
        "mqtt_sender.c"
        "csi_queue.c"

    INCLUDE_DIRS "."

    EMBED_TXTFILES
        "ca.crt"

    PRIV_REQUIRES
        mqtt
        nvs_flash
        esp_wifi
        esp_netif
        esp_event
        esp_hw_support
        esp_rom
        lwip
        freertos
        log
        protocol_examples_common
)