#!/usr/bin/env bash
set -euo pipefail
umask 077
STATE_DIR="${XDG_RUNTIME_DIR:-/tmp/screenrec-$UID}/screenrec"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/screenrec"
VIDEOS_DIR="${SCREENREC_DIR:-$HOME/Videos/Recordings}"
DEFAULT_FPS="${SCREENREC_FPS:-60}"
WAYBAR_SIGNAL="${WAYBAR_SIGNAL:-10}"
mkdir -p "$STATE_DIR"
ACTIVE="$STATE_DIR/active"
SETTINGS="$CONFIG_DIR/audio"
have() { command -v "$1" >/dev/null 2>&1; }
notify() { if have notify-send; then notify-send -a 'Screen Recorder' -i media-record "$@" || true; fi; }
signal_waybar() { pkill -SIGRTMIN+"$WAYBAR_SIGNAL" -x waybar 2>/dev/null || true; }
put() { printf '%s\n' "$2" > "$1.tmp"; mv -f -- "$1.tmp" "$1"; }
get() { cat -- "$1" 2>/dev/null || true; }
fail() { notify 'Screen Recorder' "$*"; printf '%s\n' "$*" >&2; return 1; }
# PID identity includes Linux start time; zombies are not live.
identity() { local stat tail; stat=$(cat "/proc/$1/stat" 2>/dev/null) || return 1; tail=${stat##*) }; local -a fields; read -ra fields <<< "$tail"; [[ ${fields[0]} != Z && ${fields[0]} != X ]] || return 1; printf '%s\n' "${fields[19]}"; }
live() { local p t; read -r p t 2>/dev/null < "$1" || return 1; [[ $p =~ ^[0-9]+$ && $t =~ ^[0-9]+$ ]] || return 1; [[ $(identity "$p" || true) == "$t" ]]; }
mark_pid() { local t; t=$(identity "$2") || return 1; put "$1" "$2 $t"; }
send_signal() { local p t; live "$1" || return 1; read -r p t < "$1"; kill -"$2" "$p"; }
load_settings() { system_audio=0; microphone=0; local a b; if read -r a b 2>/dev/null < "$SETTINGS"; then [[ $a == 1 ]] && system_audio=1; [[ $b == 1 ]] && microphone=1; fi; return 0; }
# Only unload modules whose current arguments still refer to our unique sink.
cleanup_mix() {
    local dir=$1 mix id name args listing failed=0
    mix=$(get "$dir/mix"); [[ -n $mix ]] || return 0
    listing=$(pactl list short modules) || return 1
    while IFS=$'\t' read -r id name args; do
        [[ $id =~ ^[0-9]+$ ]] || continue
        if [[ $name == module-loopback && "$args" == *"$mix"* ]]; then
            pactl unload-module "$id" || failed=1
        fi
    done <<< "$listing"
    (( failed == 0 )) || return 1
    listing=$(pactl list short modules) || return 1
    while IFS=$'\t' read -r id name args; do
        [[ $id =~ ^[0-9]+$ ]] || continue
        if [[ $name == module-null-sink && "$args" == *"$mix"* ]]; then
            pactl unload-module "$id" || failed=1
        fi
    done <<< "$listing"
    (( failed == 0 )) || return 1
    rm -f -- "$dir/mix"
}
# Worker owns exactly one recorder segment and its audio resources.
worker() {
    local dir=$1 part=$2 child='' rc=0 stopping=0 source='' mix='' a b
    local -a args audio=()
    worker_exit() {
        local result=$?
        trap - EXIT TERM INT HUP
        if [[ -n $child ]] && live "$dir/child"; then
            send_signal "$dir/child" INT || true
            wait "$child" || true
        fi
        cleanup_mix "$dir" || result=1
        put "$dir/result" "$result"
        signal_waybar
        exit "$result"
    }
    trap worker_exit EXIT
    trap 'stopping=1; if [[ -n $child ]]; then send_signal "$dir/child" INT || true; fi' TERM INT HUP
    local j
    for ((j=0;j<50;j++)); do
        if [[ $(get "$dir/worker") == "$$ $(identity "$$")" ]]; then break; fi
        sleep .1
    done
    [[ $(get "$dir/worker") == "$$ $(identity "$$")" ]] || exit 1
    read -r a b < "$dir/audio"
    if [[ $a == 1 && $b == 1 ]]; then
        mix="screenrec_${UID}_${dir##*.}_${part}"
        # Journal intent before any module is created, for recovery after a crash.
        put "$dir/mix" "$mix"
        pactl load-module module-null-sink sink_name="$mix" rate=48000 channels=2 >/dev/null
        pactl load-module module-loopback source="$(get "$dir/sink").monitor" sink="$mix" source_dont_move=true sink_dont_move=true >/dev/null
        pactl load-module module-loopback source="$(get "$dir/source")" sink="$mix" source_dont_move=true sink_dont_move=true >/dev/null
        source="$mix.monitor"
    elif [[ $a == 1 ]]; then source="$(get "$dir/sink").monitor"
    elif [[ $b == 1 ]]; then source=$(get "$dir/source")
    fi
    if [[ -n $source ]]; then audio=(--audio-backend=pulse "--audio=$source" -C aac -R 48000); fi
    if [[ $(get "$dir/mode") == monitor ]]; then args=(-o "$(get "$dir/target")"); else args=(-g "$(get "$dir/target")"); fi
    (( stopping == 0 )) || exit 1
    wf-recorder "${args[@]}" "${audio[@]}" -r "$(get "$dir/fps")" -f "$dir/part-$part.mp4" &
    child=$!
    mark_pid "$dir/child" "$child" || exit 1
    if (( stopping )); then send_signal "$dir/child" INT || true; fi
    sleep 0.5
    live "$dir/child" || exit 1
    put "$dir/ready" 1
    # A trapped signal interrupts wait; wait again until the child really exits.
    while :; do
        rc=0; wait "$child" || rc=$?
        live "$dir/child" || break
    done
    child=''
    # wf-recorder may report SIGINT as 130; validate the media in the controller.
    if (( stopping )) && [[ $rc == 0 || $rc == 130 ]]; then exit 0; fi
    exit 1
}
if [[ ${1:-} == --worker ]]; then worker "$2" "$3"; exit; fi

session() { get "$ACTIVE"; }
state() { local d; d=$(session); if [[ -z $d || ! -d $d ]]; then printf 'idle\n'; else local st; st=$(get "$d/state"); if [[ $st == recording ]] && ! live "$d/worker"; then printf 'error\n'; else printf '%s\n' "$st"; fi; fi; }
choose_monitor_name() {
    local entries chosen
    entries=$(hyprctl -j monitors | jq -r '.[] | "\(.name)\t\(.width)x\(.height) @ \(.x),\(.y)"')
    [[ -n $entries ]] || return 1
    if [[ $entries != *$'\n'* ]]; then chosen=$entries; else
        chosen=$(printf '%s\n' "$entries" | rofi -dmenu -i -p Monitor -config "$HOME/.config/RofiScripts/Recorder/R.rasi") || return 1
    fi
    printf '%s\n' "${chosen%%$'\t'*}"
}
open_dir() {
    mkdir -p "$VIDEOS_DIR"
    if have kitty && have yazi; then kitty -e yazi "$VIDEOS_DIR" 9>&- &
    elif have yazi && have x-terminal-emulator; then x-terminal-emulator -e yazi "$VIDEOS_DIR" 9>&- &
    elif have xdg-open; then setsid -f xdg-open "$VIDEOS_DIR" 9>&- >/dev/null 2>&1
    else fail 'No file manager found'; fi
}
stop_worker() {
    local d=$1 i
    if live "$d/worker"; then
        send_signal "$d/worker" TERM || true
        for ((i=0;i<150;i++)); do live "$d/worker" || break; sleep .1; done
    fi
    if live "$d/worker"; then fail "Recorder still stopping; retry Stop. Log: $d/record.log"; return 1; fi
    # If the worker was killed, stop the orphan recorder before touching its mix.
    if live "$d/child"; then
        send_signal "$d/child" INT || true
        for ((i=0;i<150;i++)); do live "$d/child" || break; sleep .1; done
    fi
    if live "$d/child"; then fail "Recorder still running; retry Stop. Log: $d/record.log"; return 1; fi
    cleanup_mix "$d" || { fail "Audio cleanup failed; retry Stop. Log: $d/record.log"; return 1; }
}
start_part() {
    local d=$1 n p i
    n=$(get "$d/count"); n=$((n+1)); printf -v p '%06d' "$n"
    put "$d/count" "$n"
    rm -f -- "$d/ready" "$d/result" "$d/child" "$d/worker"
    # Detach from Rofi and close the command lock in the worker.
    setsid bash "$0" --worker "$d" "$p" </dev/null >> "$d/record.log" 2>&1 9>&- &
    local pid=$!
    mark_pid "$d/worker" "$pid" || { fail "Worker failed to start: $d/record.log"; return 1; }
    for ((i=0;i<100;i++)); do
        if [[ -f $d/ready ]] && live "$d/worker"; then
            put "$d/started" "$(date +%s)"; put "$d/state" recording; signal_waybar; return 0
        fi
        live "$d/worker" || break
        sleep .1
    done
    stop_worker "$d" || return 1
    put "$d/state" error; signal_waybar
    fail "Recording failed; log: $d/record.log. Use Stop to recover."
}
start_recording() {
    local mode=$1 target d sink='' source=''
    [[ $(state) == idle ]] || { fail 'A recording session already exists'; return 1; }
    for cmd in wf-recorder ffmpeg ffprobe setsid; do have "$cmd" || { fail "$cmd is missing"; return 1; }; done
    case $mode in monitor) target=$(choose_monitor_name) || return 1;; region) target=$(slurp) || return 1;; *) fail 'Unknown capture mode'; return 1;; esac
    [[ -n $target ]] || return 1
    load_settings
    if (( system_audio || microphone )); then
        have pactl || { fail 'pactl is missing'; return 1; }
        if (( system_audio )); then sink=$(pactl get-default-sink) || return 1; [[ -n $sink ]] || return 1; fi
        if (( microphone )); then source=$(pactl get-default-source) || return 1; [[ -n $source ]] || return 1; fi
    fi
    mkdir -p "$VIDEOS_DIR"; d=$(mktemp -d "$VIDEOS_DIR/.screenrec-$(date +%Y-%m-%d_%H-%M-%S).XXXXXXXX")
    d=$(realpath "$d")
    put "$d/output" "${d%/*}/${d##*/.screenrec-}.mp4"
    put "$d/mode" "$mode"; put "$d/target" "$target"; put "$d/fps" "$DEFAULT_FPS"
    put "$d/audio" "$system_audio $microphone"; put "$d/sink" "$sink"; put "$d/source" "$source"
    put "$d/count" 0; put "$d/elapsed" 0; put "$d/state" starting; put "$ACTIVE" "$d"
    start_part "$d" || return 1
    notify 'Recording Started' "$mode · System: $system_audio · Mic: $microphone"
}
freeze_elapsed() { local d=$1 s e; s=$(get "$d/started"); e=$(get "$d/elapsed"); if [[ $s =~ ^[0-9]+$ ]]; then put "$d/elapsed" "$(( ${e:-0}+$(date +%s)-s ))"; rm -f "$d/started"; fi; }
pause_recording() {
    local d; d=$(session); [[ $(state) == recording ]] || { fail 'No running recording'; return 1; }
    freeze_elapsed "$d"; put "$d/state" stopping
    stop_worker "$d" || return 1
    if [[ $(get "$d/result") != 0 ]]; then put "$d/state" error; signal_waybar; fail "Segment failed: $d/record.log"; return 1; fi
    put "$d/state" paused; signal_waybar; notify 'Recording Paused' 'Capture suspended'
}
resume_recording() { local d; d=$(session); [[ $(state) == paused ]] || { fail 'Recording is not paused'; return 1; }; put "$d/state" starting; start_part "$d" || return 1; notify 'Recording Resumed' 'Capture resumed'; }
stop_recording() {
    local d output p tmp n count a b valid=0 bad=0
    d=$(session); [[ -n $d && -d $d ]] || { rm -f "$ACTIVE"; signal_waybar; return 0; }
    freeze_elapsed "$d"; put "$d/state" finalizing; signal_waybar
    stop_worker "$d" || return 1
    output=$(get "$d/output"); count=$(get "$d/count"); read -r a b < "$d/audio"
    : > "$d/segments.txt"
    for ((n=1;n<=count;n++)); do
        printf -v p 'part-%06d.mp4' "$n"
        if [[ -s $d/$p ]] && [[ $(ffprobe -v error -select_streams v:0 -show_entries stream=codec_type -of csv=p=0 "$d/$p" 2>> "$d/record.log") == video ]]; then
            if (( a || b )) && [[ $(ffprobe -v error -select_streams a:0 -show_entries stream=codec_type -of csv=p=0 "$d/$p" 2>> "$d/record.log") != audio ]]; then bad=1; continue; fi
            printf "file '%s'\n" "$p" >> "$d/segments.txt"; valid=$((valid+1))
        else bad=1; fi
    done
    if (( bad || valid == 0 )); then put "$d/state" error; signal_waybar; fail "Incomplete segments; retained in $d. Use --recover to release session."; return 1; fi
    tmp="$d/final.mp4"
    if (( valid == 1 )); then
        # No concat or re-encoding for a single segment.
        tmp="$d/part-000001.mp4"
    else
        if ! ffmpeg -nostdin -y -f concat -safe 1 -i "$d/segments.txt" -c copy "$tmp" >> "$d/record.log" 2>&1; then
            put "$d/state" error; signal_waybar; fail "Join failed; segments retained in $d"; return 1
        fi
    fi
    # Same filesystem; hard link publishes atomically without overwriting a file.
    if ! ln -- "$tmp" "$output"; then put "$d/state" error; fail "Cannot publish recording; retained in $d"; return 1; fi
    rm -f -- "$ACTIVE"; rm -rf -- "$d"; signal_waybar; notify 'Recording Saved' "${output##*/}"
}
recover() { local d; d=$(session); [[ -n $d && -d $d ]] || return 0; stop_worker "$d" || return 1; rm -f "$ACTIVE"; signal_waybar; notify 'Recording Recovery' "Files retained: $d"; printf '%s\n' "$d"; }
status_json() {
    local d st elapsed started text='' class=idle tooltip=''
    d=$(session); st=$(state)
    if [[ $st != idle && -n $d && -d $d ]]; then
        elapsed=$(get "$d/elapsed"); elapsed=${elapsed:-0}; started=$(get "$d/started")
        if [[ $st == recording ]] && ! live "$d/worker"; then st=error; fi
        if [[ $st == recording && $started =~ ^[0-9]+$ ]]; then elapsed=$((elapsed+$(date +%s)-started)); fi
        (( elapsed >= 0 )) || elapsed=0
        printf -v text '󰑊 %02d:%02d' "$((elapsed/60))" "$((elapsed%60))"
        class=recording; tooltip="${st^}. Left click: stop. Right click: menu."
        case $st in paused) text="󰏤 ${text#* }";; error) text='󰀪 REC';; finalizing) text='󰔟 Saving';; esac
    fi
    jq -cn --arg text "$text" --arg class "$class" --arg tooltip "$tooltip" '{text:$text,class:$class,tooltip:$tooltip}'
}
case ${1:-} in
    --waybar) status_json; exit;;
    --waybar-watch) while true; do status_json; sleep 1; done;;
    --is-recording) [[ $(state) != idle ]]; exit;;
    --is-paused) [[ $(state) == paused ]]; exit;;
    --audio-status) load_settings; printf '%s %s\n' "$system_audio" "$microphone"; exit;;
    --status) state; exit;;
esac
exec 9> "$STATE_DIR/lock"
flock -x 9
case ${1:-} in
    --start) start_recording "${2:-}";;
    --stop) stop_recording;;
    --pause) pause_recording;;
    --resume) resume_recording;;
    --toggle-pause) if [[ $(state) == paused ]]; then resume_recording; else pause_recording; fi;;
    --toggle) if [[ $(state) == idle ]]; then start_recording region; else stop_recording; fi;;
    --toggle-system-audio|--toggle-microphone)
        [[ $(state) == idle ]] || { fail 'Audio settings are locked during a session'; exit 1; }
        load_settings; if [[ $1 == --toggle-system-audio ]]; then system_audio=$((1-system_audio)); else microphone=$((1-microphone)); fi
        mkdir -p "$CONFIG_DIR"; put "$SETTINGS" "$system_audio $microphone";;
    --recover) recover;;
    --open-dir) open_dir;;
    --waybar-click) if [[ $(state) == idle ]]; then flock -u 9; exec 9>&-; exec "$HOME/.config/RofiScripts/Recorder/Recorder.sh"; else stop_recording; fi;;
    *) printf 'Usage: %s --start monitor|region | --stop | --pause | --resume | --recover | --audio-status\n' "$0" >&2; exit 2;;
esac
