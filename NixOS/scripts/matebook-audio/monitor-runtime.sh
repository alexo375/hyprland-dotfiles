#!/usr/bin/env bash
set -u
set -o pipefail
export LC_ALL=C
COMPONENT=runtime
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd) || exit 1
source "$SCRIPT_DIR/common.sh" || exit 1
TRACE_ROOT=/sys/kernel/tracing
INSTANCE=$TRACE_ROOT/instances/matebook-audio-runtime
EVENT=$INSTANCE/events/rpm/rpm_status
[[ -d /run/matebook-audio ]] || mkdir -m 0750 /run/matebook-audio || exit 1
exec 9>/run/matebook-audio/runtime.lock || exit 1
flock -n 9 || { log 'Runtime monitor is already running'; exit 1; }
cleanup() {
    if [[ -d "$INSTANCE" && -f /run/matebook-audio/trace-owned ]] &&
       [[ "$(stat -Lc '%d:%i' "$INSTANCE")" == "$(cat /run/matebook-audio/trace-owned)" ]]; then
        printf '0\n' > "$INSTANCE/tracing_on" || log 'Failed to stop tracing'
        printf '0\n' > "$EVENT/enable" || log 'Failed to disable trace event'
        if rmdir -- "$INSTANCE"; then rm -f /run/matebook-audio/trace-owned; else log 'Failed to remove trace instance'; fi
    elif [[ -d "$INSTANCE" ]]; then
        log 'Trace instance exists but ownership marker is missing or mismatched; refusing to remove it'
    fi
}
if [[ ${1:-} == --cleanup ]]; then cleanup; exit 0; fi
[[ $# == 0 ]] || exit 2
OWN_INSTANCE=0
READER_OPEN=0
on_exit() {
    if (( READER_OPEN )); then exec 8<&-; READER_OPEN=0; fi
    if (( OWN_INSTANCE )); then cleanup; fi
}
trap on_exit EXIT
trap 'exit 0' TERM INT
supported_machine || { log 'Unsupported hardware; runtime monitor disabled'; exit 0; }
discover_codec --runtime || { log 'Unable to identify codec'; exit 1; }
[[ -r "$CODEC_SYSFS/power/runtime_status" ]] || { log 'Runtime status unavailable'; exit 1; }
[[ "$CODEC_NAME" =~ ^(e)?hdaudioC?[0-9]+D[0-9]+$ ]] || { log 'Unexpected codec name'; exit 1; }
[[ -d "$TRACE_ROOT/instances" ]] || { log 'Tracefs unavailable'; exit 1; }
mkdir -- "$INSTANCE" || { log 'Cannot create dedicated trace instance'; exit 1; }
OWN_INSTANCE=1
if ! stat -Lc '%d:%i' "$INSTANCE" > /run/matebook-audio/trace-owned; then rmdir "$INSTANCE"; exit 1; fi
printf '0\n' > "$INSTANCE/tracing_on" || exit 1
printf '0\n' > "$EVENT/enable" || exit 1
printf 'name == "%s"\n' "$CODEC_NAME" > "$EVENT/filter" || exit 1
printf '1\n' > "$EVENT/enable" || exit 1
printf '1\n' > "$INSTANCE/tracing_on" || exit 1
exec 8< "$INSTANCE/trace_pipe" || exit 1
READER_OPEN=1
log "Monitoring $CODEC_NAME runtime resume"
WINDOW_START=$SECONDS
ATTEMPTS=0
while IFS= read -r line <&8; do
    case "$line" in *"rpm_status: $CODEC_NAME status=RPM_ACTIVE") ;; *) continue ;; esac
    [[ "$line" =~ ^[[:space:]]*hda-verb-[0-9]+[[:space:]] ]] && continue
    codec_is_active || continue
    if (( SECONDS - WINDOW_START >= 60 )); then WINDOW_START=$SECONDS; ATTEMPTS=0; fi
    ATTEMPTS=$((ATTEMPTS + 1))
    if (( ATTEMPTS > 8 )); then
        log 'Circuit breaker: excessive runtime events; runtime monitor stopped, AUX remains available'
        exit 0
    fi
    log 'Codec resumed'
    sleep 1
    codec_is_active || continue
    if timeout -k 5s 90s "$SCRIPT_DIR/fix.sh" --runtime; then
        :
    else
        status=$?
        if (( status == 124 || status == 137 )); then
            log "Runtime state sync timed out (status=$status)"
        else
            log "Runtime state sync failed (status=$status)"
        fi
    fi
done
log 'Trace reader terminated unexpectedly'
exit 1
