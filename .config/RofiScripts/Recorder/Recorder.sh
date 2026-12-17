#!/bin/sh
: "${LC_ALL:=C.UTF-8}"
: "${LANG:=C.UTF-8}"
export LC_ALL LANG
rec="$HOME/.config/hypr/scripts/screenrec.sh"
back_label='← Back'
open_folder_label='󰉋 Open Recordings Folder'
selected=1
while :; do
    state=$("$rec" --status) || exit 1
    audio=$("$rec" --audio-status) || exit 1
    sys=${audio% *}; mic=${audio#* }
    sys_label='󰕾 System Audio: OFF'; mic_label='󰍭 Microphone: OFF'
    [ "$sys" = 1 ] && sys_label='󰕾 System Audio: ON'
    [ "$mic" = 1 ] && mic_label='󰍬 Microphone: ON'
    chosen=$(
        {
            printf '%s\n' "$back_label"
            case "$state" in
                idle) printf '%s\n' '󰖟 Record Monitor' '󰹑 Record Region' "$sys_label" "$mic_label";;
                recording) printf '%s\n' '󰏤 Pause Recording' '󰓛 Stop Recording';;
                paused) printf '%s\n' '󰐊 Resume Recording' '󰓛 Stop Recording';;
                *) printf '%s\n' '󰓛 Stop Recording' '󰁨 Recover Session';;
            esac
            printf '%s\n' "$open_folder_label"
        } | rofi -dmenu -i -selected-row "$selected" -config "$HOME/.config/RofiScripts/Recorder/R.rasi" \
            -kb-move-char-back '' -kb-move-char-forward '' -kb-custom-1 Left \
            -kb-accept-entry 'Control+j,Control+m,Return,KP_Enter,Right'
    )
    rc=$?
    if [ "$rc" -eq 10 ] || [ "$chosen" = "$back_label" ]; then
        exec "$HOME/.config/RofiScripts/Launcher/Capture.sh"
    fi
    [ "$rc" -eq 0 ] || exit 0
    case "$chosen" in
        '󰖟 Record Monitor') exec "$rec" --start monitor;;
        '󰹑 Record Region') exec "$rec" --start region;;
        '󰏤 Pause Recording') exec "$rec" --pause;;
        '󰐊 Resume Recording') exec "$rec" --resume;;
        '󰓛 Stop Recording') exec "$rec" --stop;;
        '󰁨 Recover Session') exec "$rec" --recover;;
        "$sys_label") "$rec" --toggle-system-audio || exit 1; selected=3;;
        "$mic_label") "$rec" --toggle-microphone || exit 1; selected=4;;
        "$open_folder_label") exec "$rec" --open-dir;;
        *) exit 1;;
    esac
done
