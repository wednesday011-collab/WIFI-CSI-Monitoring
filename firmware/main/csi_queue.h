#ifndef CSI_QUEUE_H
#define CSI_QUEUE_H

#include <stdbool.h>

#define CSI_MAX_DATA_LEN 2048
#define CSI_QUEUE_LENGTH 20

void csi_queue_init(void);
bool csi_queue_push(const char *data);

#endif