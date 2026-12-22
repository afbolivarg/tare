// SPDX-License-Identifier: MIT

#include "CTare.h"

#include <string.h>

// The layout the AppleSMC driver expects. The driver rejects any other size.
typedef struct {
    uint32_t key;
    uint8_t version[6];
    uint8_t power_limits[16];
    struct {
        uint32_t size;
        uint32_t type;
        uint8_t attributes;
    } info;
    uint8_t result;
    uint8_t status;
    uint8_t command;
    uint32_t index;
    uint8_t bytes[32];
} smc_message;

_Static_assert(sizeof(smc_message) == 80, "AppleSMC expects an 80 byte message");

enum { SMC_SELECTOR = 2, SMC_READ_VALUE = 5, SMC_READ_INFO = 9 };

static uint32_t four_char_code(const char *text) {
    return (uint32_t)text[0] << 24 | (uint32_t)text[1] << 16 | (uint32_t)text[2] << 8 | (uint32_t)text[3];
}

static bool smc_call(io_connect_t connection, smc_message *message) {
    smc_message reply = {0};
    size_t size = sizeof(reply);
    kern_return_t status = IOConnectCallStructMethod(
        connection, SMC_SELECTOR, message, sizeof(*message), &reply, &size);
    if (status != KERN_SUCCESS || reply.result != 0) return false;
    *message = reply;
    return true;
}

io_connect_t tare_smc_open(void) {
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (service == IO_OBJECT_NULL) return IO_OBJECT_NULL;
    io_connect_t connection = IO_OBJECT_NULL;
    kern_return_t status = IOServiceOpen(service, mach_task_self(), 0, &connection);
    IOObjectRelease(service);
    return status == KERN_SUCCESS ? connection : IO_OBJECT_NULL;
}

bool tare_smc_read(io_connect_t connection, const char *key, double *value) {
    if (connection == IO_OBJECT_NULL || strlen(key) != 4) return false;

    smc_message message = {.key = four_char_code(key), .command = SMC_READ_INFO};
    if (!smc_call(connection, &message)) return false;
    uint32_t type = message.info.type;
    uint32_t size = message.info.size;

    message = (smc_message){.key = four_char_code(key), .command = SMC_READ_VALUE};
    message.info.size = size;
    if (!smc_call(connection, &message)) return false;

    if (type == four_char_code("flt ") && size == sizeof(float)) {
        float number;
        memcpy(&number, message.bytes, sizeof(number));
        *value = number;
        return true;
    }
    if (type == four_char_code("ui8 ") && size == 1) {
        *value = message.bytes[0];
        return true;
    }
    return false;
}
