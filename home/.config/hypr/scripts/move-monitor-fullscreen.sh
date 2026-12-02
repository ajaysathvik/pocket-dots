#!/usr/bin/env bash
# Move the active window to the next monitor and ensure it is fullscreen.
fs=$(hyprctl activewindow -j 2>/dev/null | jq -r '.fullscreen // 0')
if [ "$fs" = "0" ]; then
    hyprctl --batch "dispatch hl.dsp.window.move({ monitor = '+1' }) ; dispatch hl.dsp.window.fullscreen(0)" >/dev/null
else
    hyprctl dispatch "hl.dsp.window.move({ monitor = '+1' })" >/dev/null
fi
