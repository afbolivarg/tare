// SPDX-License-Identifier: MIT

#include "CTare.h"

#include <math.h>

typedef struct __IOHIDEvent *IOHIDEventRef;

// Undocumented, so a version of macOS without them has to be survivable.
#define PRIVATE __attribute__((weak_import))
extern TareSensorClientRef IOHIDEventSystemClientCreate(CFAllocatorRef allocator) PRIVATE;
extern void IOHIDEventSystemClientSetMatching(TareSensorClientRef client, CFDictionaryRef matching) PRIVATE;
extern CFArrayRef IOHIDEventSystemClientCopyServices(TareSensorClientRef client) PRIVATE;
extern IOHIDEventRef IOHIDServiceClientCopyEvent(TareSensorRef service, int64_t type, int32_t options, int64_t timestamp) PRIVATE;
extern CFTypeRef IOHIDServiceClientCopyProperty(TareSensorRef service, CFStringRef key) PRIVATE;
extern double IOHIDEventGetFloatValue(IOHIDEventRef event, int32_t field) PRIVATE;

enum {
    VENDOR_USAGE_PAGE = 0xff00,
    TEMPERATURE_USAGE = 5,
    TEMPERATURE_EVENT = 15,
    TEMPERATURE_FIELD = TEMPERATURE_EVENT << 16,
};

TareSensorClientRef tare_sensor_client_create(void) {
    if (!IOHIDEventSystemClientCreate || !IOHIDEventSystemClientSetMatching || !IOHIDEventSystemClientCopyServices ||
        !IOHIDServiceClientCopyProperty || !IOHIDServiceClientCopyEvent || !IOHIDEventGetFloatValue) {
        return NULL;
    }
    TareSensorClientRef client = IOHIDEventSystemClientCreate(kCFAllocatorDefault);
    if (client == NULL) return NULL;

    int page = VENDOR_USAGE_PAGE, usage = TEMPERATURE_USAGE;
    const void *keys[] = {CFSTR("PrimaryUsagePage"), CFSTR("PrimaryUsage")};
    const void *values[] = {
        CFNumberCreate(kCFAllocatorDefault, kCFNumberIntType, &page),
        CFNumberCreate(kCFAllocatorDefault, kCFNumberIntType, &usage),
    };
    CFDictionaryRef matching = CFDictionaryCreate(
        kCFAllocatorDefault, keys, values, 2,
        &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    IOHIDEventSystemClientSetMatching(client, matching);
    CFRelease(matching);
    CFRelease(values[0]);
    CFRelease(values[1]);
    return client;
}

CFArrayRef tare_sensor_client_copy_sensors(TareSensorClientRef client) {
    return IOHIDEventSystemClientCopyServices(client);
}

CFStringRef tare_sensor_copy_name(TareSensorRef sensor) {
    CFTypeRef name = IOHIDServiceClientCopyProperty(sensor, CFSTR("Product"));
    if (name == NULL) return NULL;
    if (CFGetTypeID(name) == CFStringGetTypeID()) return name;
    CFRelease(name);
    return NULL;
}

bool tare_sensor_read(TareSensorRef sensor, double *celsius) {
    IOHIDEventRef event = IOHIDServiceClientCopyEvent(sensor, TEMPERATURE_EVENT, 0, 0);
    if (event == NULL) return false;
    double value = IOHIDEventGetFloatValue(event, TEMPERATURE_FIELD);
    CFRelease(event);
    // Absent sensors report zero, or a value no Mac would survive.
    if (!isfinite(value) || value <= 0 || value >= 150) return false;
    *celsius = value;
    return true;
}
