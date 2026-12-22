#!/bin/bash
# SPDX-License-Identifier: MIT
#
# Builds Tare and replaces the copy that is running.

set -euo pipefail
cd "$(dirname "$0")/.."

scripts/bundle.sh
pkill -x Tare || true
pkill -x "Tare Menu Bar" || true
open build/Tare.app
