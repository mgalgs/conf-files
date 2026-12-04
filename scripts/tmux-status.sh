#!/usr/bin/env bash
# Render the status-right widgets off the tmux server, and read them back.
#
# `run` loops forever (tmux-status.service in claude-config runs it, niced),
# rendering every widget into one state file. `show` is the only thing
# status-right runs through #(): it prints that file, so the server's per-tick
# job is trivial and the status line redraws once per tick, not once per
# widget. Do not "simplify" this into `tmux set -g @widget ...`: every
# set-option, user options included, makes tmux repaint every pane on every
# client.
#
# Usage: tmux-status.sh run|show
set -uo pipefail

state="${XDG_RUNTIME_DIR:-/tmp}/tmux-status.${UID}"
# A rendering older than this means the updater is gone. Say so loudly rather
# than leave the last reading frozen on screen looking healthy.
stale_seconds=10

sep='#[fg=green,bg=black,nobright]'
label='#[fg=colour245,nobright]'
icon_load=$'\U000f04c5'   # nf-md-speedometer
icon_ram=$'\U000f035b'    # nf-md-memory

show() {
    local stamp="" line=""
    if { read -r stamp && IFS= read -r line; } 2>/dev/null < "$state" &&
        [[ "$stamp" =~ ^[0-9]+$ ]] &&
        (( EPOCHSECONDS - stamp < stale_seconds )); then
        printf '%s' "$line"
    else
        printf ' [#[fg=colour196,bright]tmux-status down%s]' "$sep"
    fi
}

run() {
    local dir tick=0 load="" cpu ram quota="" sunset=""
    dir="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
    # Builtin sleep, so an idle tick forks nothing but the widgets.
    enable -f /usr/lib/bash/sleep sleep 2>/dev/null || true

    while :; do
        # Each widget at the rate its source changes: the kernel updates load
        # averages every 5 s, the quota cache once a minute, sunset once a day.
        (( tick % 5 == 0 )) && load="$("$dir/tmux-cpu-spark.sh" icefire)"
        cpu="$("$dir/tmux-gauge.sh" cpu icefire)"
        ram="$("$dir/tmux-gauge.sh" ram vivid)"
        (( tick % 10 == 0 )) && quota="$("$dir/tmux-quota-spark.sh" vivid)"
        (( tick % 60 == 0 )) && sunset="$("$dir/tmux-sunset.sh")"

        # Written whole and renamed into place, so `show` never reads half.
        printf '%s\n%s\n' "$EPOCHSECONDS" \
            " [${label}${icon_load}${load}${sep}][${label}${cpu}${sep}][${label}${icon_ram}${ram}${sep}][${quota}${sep}][${sunset}${sep}]" \
            > "$state.tmp" && mv -f "$state.tmp" "$state"

        tick=$(( tick + 1 ))
        sleep 1
    done
}

case "${1:-}" in
    run)  run ;;
    show) show ;;
    *)    echo "usage: $(basename "$0") run|show" >&2; exit 2 ;;
esac
