#!/bin/sh
# Launched by sway/config via exec_always. Lives in a script (not inline in
# sway/config) because sway treats ';' as its own command separator, so
# `exec_always pkill -x swayidle; swayidle ...` ran pkill and then tried to run
# "swayidle" as a *sway* command ("Unknown/invalid command"), leaving no idle
# daemon at all -- no screensaver, lock, or DPMS timers.
#
# pkill first so a `swaymsg reload` replaces the old daemon (stale command
# strings in its argv) instead of piling up duplicates.
pkill -x swayidle

CAIRN="$HOME/.local/share/cairn-repo"
STOP_SAVER='pkill -f "[r]un-screensaver.sh" 2>/dev/null; pkill -x ttfx 2>/dev/null'

exec swayidle -w \
    lock "$STOP_SAVER; $CAIRN/lockscreen/lock.sh" \
    timeout 150 "$CAIRN/screensaver/launch-screensaver.sh" \
        resume "$STOP_SAVER" \
    timeout 300 "$STOP_SAVER; $CAIRN/lockscreen/lock.sh" \
    timeout 600 'swaymsg "output * dpms off"' \
        resume 'swaymsg "output * dpms on"' \
    before-sleep "$STOP_SAVER; $CAIRN/lockscreen/lock.sh"
