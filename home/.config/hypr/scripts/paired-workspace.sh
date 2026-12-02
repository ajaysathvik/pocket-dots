#!/usr/bin/env bash
# Switch paired workspaces across eDP-1 (1..5) and HDMI-A-1 (6..10),
# keeping focus on whichever monitor was active, and respecting any
# monitor locked via toggle-workspace-lock.sh.
w1="$1"
[ -n "$w1" ] || exit 1
w2=$((w1 + 5))

lock_file="${XDG_RUNTIME_DIR:-/tmp}/hypr-locked-monitor"
locked_mon=""
[ -f "$lock_file" ] && locked_mon=$(<"$lock_file")

monitors_json=$(hyprctl monitors -j 2>/dev/null)
has_hdmi=$(printf '%s' "$monitors_json" | jq -r 'any(.[]; .name == "HDMI-A-1")')

if [ "$has_hdmi" = "true" ]; then
    cur_mon=$(printf '%s' "$monitors_json" | jq -r '.[] | select(.focused) | .name')
    if [ "$locked_mon" = "eDP-1" ]; then
        if [ "$cur_mon" = "HDMI-A-1" ]; then
            hyprctl dispatch "hl.dsp.focus({ workspace = $w2 })" >/dev/null
        else
            hyprctl --batch "dispatch hl.dsp.focus({ monitor = 'HDMI-A-1' }) ; dispatch hl.dsp.focus({ workspace = $w2 }) ; dispatch hl.dsp.focus({ monitor = '$cur_mon' })" >/dev/null
        fi
    elif [ "$locked_mon" = "HDMI-A-1" ]; then
        if [ "$cur_mon" = "eDP-1" ]; then
            hyprctl dispatch "hl.dsp.focus({ workspace = $w1 })" >/dev/null
        else
            hyprctl --batch "dispatch hl.dsp.focus({ monitor = 'eDP-1' }) ; dispatch hl.dsp.focus({ workspace = $w1 }) ; dispatch hl.dsp.focus({ monitor = '$cur_mon' })" >/dev/null
        fi
    elif [ "$cur_mon" = "HDMI-A-1" ]; then
        hyprctl --batch "dispatch hl.dsp.focus({ monitor = 'eDP-1' }) ; dispatch hl.dsp.focus({ workspace = $w1 }) ; dispatch hl.dsp.focus({ monitor = 'HDMI-A-1' }) ; dispatch hl.dsp.focus({ workspace = $w2 })" >/dev/null
    else
        hyprctl --batch "dispatch hl.dsp.focus({ monitor = 'HDMI-A-1' }) ; dispatch hl.dsp.focus({ workspace = $w2 }) ; dispatch hl.dsp.focus({ monitor = 'eDP-1' }) ; dispatch hl.dsp.focus({ workspace = $w1 })" >/dev/null
    fi
else
    [ "$locked_mon" = "eDP-1" ] && exit 0
    hyprctl dispatch "hl.dsp.focus({ workspace = $w1 })" >/dev/null
fi
