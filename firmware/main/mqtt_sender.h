#ifndef MQTT_SENDER_H
#define MQTT_SENDER_H

void mqtt_sender_init(void);
void mqtt_sender_publish(const char *data);

#endif