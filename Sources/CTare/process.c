// SPDX-License-Identifier: MIT

#include "CTare.h"

extern pid_t responsibility_get_pid_responsible_for_pid(pid_t pid) __attribute__((weak_import));

pid_t tare_responsible_pid(pid_t pid) {
    if (responsibility_get_pid_responsible_for_pid == NULL) return pid;
    pid_t responsible = responsibility_get_pid_responsible_for_pid(pid);
    return responsible > 0 ? responsible : pid;
}

bool tare_process_usage(pid_t pid, struct rusage_info_v6 *usage) {
    return proc_pid_rusage(pid, RUSAGE_INFO_V6, (rusage_info_t *)usage) == 0;
}
