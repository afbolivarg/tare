#!/bin/bash
# SPDX-License-Identifier: MIT
#
# Prints the memory footprint and the CPU use of running apps over 30 seconds.
#
#     scripts/measure.sh                       # Tare and its menu bar item
#     scripts/measure.sh "Activity Monitor"    # Any other app, by process name
#
# Both numbers come from the kernel: the footprint is what Activity Monitor
# calls Memory, and the CPU use is the time spent, as a share of one core. The
# footprint of processes that belong to root is private.

set -euo pipefail

seconds="${SECONDS_TO_MEASURE:-30}"
names=("$@")
[[ $# -gt 0 ]] || names=("Tare" "Tare Menu Bar")

cpu_time() { ps -o time= -p "$1" | awk -F: '{ total = 0; for (i = 1; i <= NF; i++) total = total * 60 + $i; print total }'; }

pids=()
before=()
for name in "${names[@]}"; do
    pid="$(pgrep -x "$name" | head -1 || true)"
    pids+=("${pid:-0}")
    before+=("$([[ -n "$pid" ]] && cpu_time "$pid" || echo 0)")
done
sleep "$seconds"

printf "%-24s %12s %8s\n" "PROCESS" "FOOTPRINT" "CPU"
for index in "${!names[@]}"; do
    pid="${pids[$index]}"
    if [[ "$pid" == 0 ]]; then
        printf "%-24s %12s\n" "${names[$index]}" "not running"
        continue
    fi
    memory="$(footprint -p "$pid" 2>/dev/null | sed -n 's/.*Footprint: \([0-9.]* [KMG]B\).*/\1/p' || true)"
    share="$(awk -v a="${before[$index]}" -v b="$(cpu_time "$pid")" -v s="$seconds" 'BEGIN { printf "%.2f%%", (b - a) / s * 100 }')"
    printf "%-24s %12s %8s\n" "${names[$index]}" "${memory:-unknown}" "$share"
done
