#!/usr/bin/env bash
# Toggle workspace lock for the currently focused monitor.
# When a monitor is locked, paired-workspace.sh only switches the other monitor.

lock_file="${XDG_RUNTIME_DIR:-/tmp}/hypr-locked-monitor"
cur_mon=$(hyprctl monitors -j 2>/dev/null | jq -r '.[] | select(.focused) | .name')
[ -n "$cur_mon" ] || exit 1

locked_mon=""
[ -f "$lock_file" ] && locked_mon=$(<"$lock_file")

icon_dir="$(cd -- "$(dirname -- "$0")" && pwd)/icons"

if [ "$locked_mon" = "$cur_mon" ]; then
    rm -f "$lock_file"
    qs ipc call notch workspaceLock "" >/dev/null 2>&1 || true
    notify-send -a "" -t 2000 -i "$icon_dir/workspace-unlocked.svg" "Unlocked" "$cur_mon" 2>/dev/null || true
else
    printf '%s' "$cur_mon" > "$lock_file"
    qs ipc call notch workspaceLock "$cur_mon" >/dev/null 2>&1 || true
    notify-send -a "" -t 2000 -i "$icon_dir/workspace-locked.svg" "Locked" "$cur_mon" 2>/dev/null || true
fi
