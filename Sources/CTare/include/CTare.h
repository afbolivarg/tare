// SPDX-License-Identifier: MIT
//
// The kernel interfaces Tare uses that are missing from the public SDK headers.
// Each one degrades to "no reading" when the system does not provide it.

#ifndef CTARE_H
#define CTARE_H

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <libproc.h>
#include <net/if.h>
#include <net/if_dl.h>
#include <net/if_types.h>
#include <net/route.h>
#include <stdbool.h>
#include <sys/proc_info.h>
#include <sys/sysctl.h>

CF_ASSUME_NONNULL_BEGIN

// MARK: Process ownership

/// The process macOS holds responsible for `pid`: Terminal for a shell, Safari
/// for its web content. Returns `pid` itself when there is nobody else.
pid_t tare_responsible_pid(pid_t pid);

/// Fills `usage` for a process of the current user.
bool tare_process_usage(pid_t pid, struct rusage_info_v6 *usage);

// MARK: System Management Controller

/// Opens a connection to the SMC, or returns `IO_OBJECT_NULL`.
io_connect_t tare_smc_open(void);

/// Reads a numeric key such as "F0Ac". Returns false when the key is missing.
bool tare_smc_read(io_connect_t connection, const char *key, double *value);

// MARK: Temperature sensors

typedef struct CF_BRIDGED_TYPE(id) __IOHIDEventSystemClient *TareSensorClientRef;
typedef struct CF_BRIDGED_TYPE(id) __IOHIDServiceClient *TareSensorRef;

/// Creates a client that matches only temperature sensors.
TareSensorClientRef _Nullable tare_sensor_client_create(void) CF_RETURNS_RETAINED;

/// The sensors a client can see, as `TareSensorRef`s.
CFArrayRef _Nullable tare_sensor_client_copy_sensors(TareSensorClientRef client) CF_RETURNS_RETAINED;

/// A sensor's product name, such as "PMU tdie1".
CFStringRef _Nullable tare_sensor_copy_name(TareSensorRef sensor) CF_RETURNS_RETAINED;

/// Reads a sensor in degrees Celsius. Returns false when it has no reading.
bool tare_sensor_read(TareSensorRef sensor, double *celsius);

CF_ASSUME_NONNULL_END

#endif
