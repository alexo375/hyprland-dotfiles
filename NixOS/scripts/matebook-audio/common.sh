#!/usr/bin/env bash
set -u
set -o pipefail
export LC_ALL=C
log() { printf '[matebook-audio/%s] %s\n' "${COMPONENT:-common}" "$*" >&2; }
supported_machine() {
    local pair file expected actual
    for pair in 'sys_vendor:HUAWEI' 'product_name:HKF-WXX' 'product_version:M1010' 'board_name:HKF-WXX-PCB'; do
        file=${pair%%:*}; expected=${pair#*:}
        actual=$(cat "/sys/class/dmi/id/$file" 2>/dev/null) || return 1
        [[ "$actual" == "$expected" ]] || return 1
    done
}
codec_is_active() {
    local status
    [[ -n "${CODEC_SYSFS:-}" ]] || return 1
    status=$(cat "$CODEC_SYSFS/power/runtime_status" 2>/dev/null) || return 1
    [[ "$status" == active ]]
}
discover_codec() {
    local hw path controller codec real parent vendor subsystem count=0 candidate card addr file
    CARD_INDEX= CODEC_INDEX= HWDEP_DEVICE= CODEC_SYSFS= CODEC_NAME=
    for hw in /sys/class/sound/hwC*D*; do
        [[ -e "$hw" && ${hw##*/} =~ ^hwC([0-9]+)D([0-9]+)$ ]] || continue
        card=${BASH_REMATCH[1]}; addr=${BASH_REMATCH[2]}
        path=$(readlink -f "$hw") || continue
        controller=$path
        while [[ -n "$controller" && "$controller" != / ]]; do
            if [[ -d "$controller/power" && -e "$controller/vendor" ]]; then
                break
            fi
            controller=${controller%/*}
        done
        [[ -n "$controller" && "$controller" != / ]] || continue
        for codec in /sys/bus/hdaudio/devices/*D"$addr"; do
            [[ -e "$codec" ]] || continue
            real=$(readlink -f "$codec") || continue
            parent=${real%/*}
            [[ "$parent" == "$controller" ]] || continue
            vendor=$(cat "$codec/vendor_id" 2>/dev/null) || continue
            subsystem=$(cat "$codec/subsystem_id" 2>/dev/null) || continue
            [[ "${vendor,,}" == 0x14f11f87 && "${subsystem,,}" == 0x19e53283 ]] || continue
            count=$((count + 1)); CARD_INDEX=$card; CODEC_INDEX=$addr
            HWDEP_DEVICE="/dev/snd/hwC${card}D${addr}"; CODEC_SYSFS=$real; CODEC_NAME=${real##*/}
        done
    done
    (( count == 1 )) && [[ -e "$HWDEP_DEVICE" ]] && return 0
    (( count > 1 )) && { log 'Ambiguous codec mapping'; return 1; }
    [[ "${1:-}" != --runtime ]] || return 1
    count=0
    for file in /proc/asound/card*/codec#*; do
        [[ -r "$file" ]] || continue
        grep -qi '^Vendor Id: 0x14f11f87$' "$file" && grep -qi '^Subsystem Id: 0x19e53283$' "$file" || continue
        candidate=${file%/*}; card=${candidate##*card}; addr=${file##*#}
        count=$((count + 1)); CARD_INDEX=$card; CODEC_INDEX=$addr; HWDEP_DEVICE="/dev/snd/hwC${card}D${addr}"
    done
    CODEC_SYSFS= CODEC_NAME=
    (( count == 1 )) && [[ -e "$HWDEP_DEVICE" ]]
}
