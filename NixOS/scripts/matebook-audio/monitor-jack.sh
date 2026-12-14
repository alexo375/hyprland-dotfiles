#!/usr/bin/env bash
set -u
set -o pipefail
COMPONENT=jack
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd) || exit 1
source "$SCRIPT_DIR/common.sh" || exit 1
supported_machine || { log 'Unsupported hardware'; exit 0; }
while true; do
    if ! discover_codec; then log 'Codec unavailable; retrying'; sleep 5; continue; fi
    alsactl monitor "hw:$CARD_INDEX" | while IFS= read -r event; do
        case "$event" in
            *' (0,'*',Headphone Jack,'*' VALUE'*)
                "$SCRIPT_DIR/fix.sh" || log 'AUX state sync failed' ;;
        esac
    done &
    monitor_pid=$!
    sleep 1
    "$SCRIPT_DIR/fix.sh" || log 'Initial state sync failed'
    wait "$monitor_pid" || log 'ALSA monitor exited with an error'
    log 'ALSA monitor exited; restarting'
    sleep 2
done
