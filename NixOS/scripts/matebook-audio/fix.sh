#!/usr/bin/env bash
set -u
set -o pipefail
COMPONENT=fix
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd) || exit 1
source "$SCRIPT_DIR/common.sh" || exit 1
mode=${1:-}
[[ -z "$mode" || "$mode" == --runtime ]] && [[ $# -le 1 ]] || { log 'Usage: fix.sh [--runtime]'; exit 2; }
supported_machine || { log 'Unsupported hardware'; exit 0; }
discover_codec "$mode" || { log 'Unable to identify codec'; exit 1; }
[[ -d /run/matebook-audio ]] || mkdir -m 0750 /run/matebook-audio || exit 1
exec 9>/run/matebook-audio/fix.lock || exit 1
flock -w 5 9 || { log 'Lock timed out'; exit 1; }
if [[ "$mode" == --runtime ]] && ! codec_is_active; then log 'Codec inactive; skipped'; exit 0; fi
invoke_verb() {
    local node=$1 verb=$2 parameter=$3 status
    [[ "$mode" != --runtime ]] || codec_is_active || { log 'Codec inactive before HDA operation'; return 1; }
    if VERB_OUTPUT=$(timeout -k 1s 5s hda-verb "$HWDEP_DEVICE" "$node" "$verb" "$parameter" 2>&1); then
        return 0
    else
        status=$?
        if (( status == 124 || status == 137 )); then
            log "HDA operation timed out: device=$HWDEP_DEVICE node=$node verb=$verb parameter=$parameter status=$status; output: $VERB_OUTPUT"
        else
            log "HDA operation failed: device=$HWDEP_DEVICE node=$node verb=$verb parameter=$parameter status=$status; output: $VERB_OUTPUT"
        fi
        return 1
    fi
}
read_verb() {
    local output values value
    invoke_verb "$1" "$2" 0 || return 1
    output=$VERB_OUTPUT
    values=$(printf '%s\n' "$output" | sed -n 's/^[[:space:]]*value = \(0x[0-9a-fA-F]\{1,8\}\)[[:space:]]*$/\1/p')
    [[ "$values" =~ ^0x[0-9a-fA-F]{1,8}$ ]] || { log "Invalid or ambiguous response: node=$1 verb=$2 output: $output"; return 1; }
    value=$((values)); (( value != 4294967295 )) || { log "Invalid response 0xffffffff: node=$1 verb=$2 output: $output"; return 1; }
    printf '%d' "$value"
}
write_verb() {
    invoke_verb "$1" "$2" "$3" || return 1
    log "Updated node $1 verb $2 to $3"
}
set_verb() {
    local node=$1 getter=$2 setter=$3 desired=$4 current
    current=$(read_verb "$node" "$getter") || return 1
    (( current == desired )) || write_verb "$node" "$setter" "$desired" || return 1
    current=$(read_verb "$node" "$getter") || return 1
    (( current == desired )) || { log "Register verification failed: node=$node verb=$getter expected=$desired actual=$current"; return 1; }
}
set_gpio_bit() {
    local getter=$1 setter=$2 current value
    current=$(read_verb 0x01 "$getter") || return 1
    value=$((current | 2))
    (( current == value )) || write_verb 0x01 "$setter" "$value" || return 1
    current=$(read_verb 0x01 "$getter") || return 1
    (( current == value )) || { log "Register verification failed: node=0x01 verb=$getter expected=$value actual=$current"; return 1; }
}
set_gpio_data_bit() {
    local desired=$1 current value
    current=$(read_verb 0x01 0xf15) || return 1
    value=$((current & ~2 | desired))
    (( current == value )) || write_verb 0x01 0x715 "$value" || return 1
    current=$(read_verb 0x01 0xf15) || return 1
    (( current == value )) || { log "Register verification failed: node=0x01 verb=0xf15 expected=$value actual=$current"; return 1; }
}
sync_codec() {
    local presence
    set_gpio_bit 0xf17 0x717 && set_gpio_bit 0xf16 0x716 || return 1
    presence=$(read_verb 0x16 0xf09) || return 1
    if (( presence & 0x80000000 )); then
        set_verb 0x17 0xf0c 0x70c 0 && set_verb 0x16 0xf01 0x701 0 && set_gpio_data_bit 0
    else
        set_gpio_data_bit 2 && set_verb 0x16 0xf01 0x701 1 && set_verb 0x17 0xf0c 0x70c 2
    fi
}
for attempt in 1 2 3; do
    if sync_codec; then exit 0; fi
    log "Sync attempt $attempt failed"
    [[ "$mode" != --runtime ]] || exit 1
    (( attempt == 3 )) || sleep 1
done
exit 1
