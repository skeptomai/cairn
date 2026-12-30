#!/usr/bin/env bash
# The actual screensaver loop -- runs inside the fullscreen ghostty window
# launch-screensaver.sh spawns. Animates screensaver/cairn.txt with a random
# ttfx effect on repeat, exiting the moment any key is pressed. Modeled on
# Omarchy's omarchy-screensaver.
#
# Fail closed: EVERY way this script can end -- keypress, SIGTERM/HUP/INT/QUIT
# (swayidle resume, ghostty closing), or ttfx crashing -- hands off to the real
# lock instead of revealing the desktop. The screensaver is only a plain
# window, not a session lock, so a crash that merely closed it would bypass
# the password. (2026-12-05: ttfx aborted 5s into a screensaver run and the
# session was lost; see screensaver/launch-screensaver.sh.)
#
# $1: lock script to chain into (launch-screensaver.sh always passes
# lockscreen/lock.sh; falls back to it if run by hand with no argument).

set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BANNER="$SCRIPT_DIR/cairn.txt"
LOCK_ON_EXIT="${1:-$SCRIPT_DIR/../lockscreen/lock.sh}"
LOG="${XDG_RUNTIME_DIR:-/tmp}/screensaver-ttfx.log"

# Dismissal (keypress, or swayidle resume/lock.sh killing us): just exit. The
# desktop is not locked yet during the 150-300s window by design, and lock.sh
# only kills us AFTER the session lock is up, so nothing leaks.
dismiss() {
  trap '' SIGINT SIGTERM SIGHUP SIGQUIT
  pkill -x ttfx 2>/dev/null
  exit 0
}

# Crash path only: ttfx died on its own, so lock rather than leave a dead
# black window (or nothing) over an unlocked desktop.
cleanup() {
  trap '' SIGINT SIGTERM SIGHUP SIGQUIT   # don't re-enter while handing off
  pkill -x ttfx 2>/dev/null
  # Deliberately does NOT try to kill sibling screensaver instances on other
  # outputs here (single-output machine, not needed). A `pgrep -f
  # run-screensaver.sh`-based version of that was tried and removed
  # 2026-09-10: ghostty itself is launched as `ghostty ... -e
  # .../run-screensaver.sh ...`, so its own argv matches that same pattern
  # -- the kill loop was killing its own parent ghostty window right as it
  # tried to exec into $LOCK_ON_EXIT, silently taking the whole process
  # down before the real lock ever started. If multi-monitor support is
  # ever needed, coordinate cleanup centrally from launch-screensaver.sh
  # (which already tracks what it spawned) rather than pattern-matching
  # from inside an instance that can't safely distinguish "sibling script"
  # from "my own hosting terminal."
  exec "$LOCK_ON_EXIT"
}
trap dismiss SIGINT SIGTERM SIGHUP SIGQUIT

printf '\033]11;rgb:00/00/00\007'   # black background
tput civis                          # hide cursor
trap 'tput cnorm' EXIT

# The pty starts at the default 80x24 and only resizes once the compositor
# reports the real window size -- ttfx measures the terminal once at
# startup, so starting it before the resize lands draws an 80x24 canvas in
# the corner of the fullscreen window instead of filling it.
deadline=$((SECONDS + 2))
while ((SECONDS < deadline)) && [[ "$(stty size 2>/dev/null)" == "24 80" ]]; do
  sleep 0.02
done

while true; do
  ttfx -i "$BANNER" \
    --frame-rate 60 --canvas-width 0 --canvas-height 0 --reuse-canvas \
    --anchor-canvas c --anchor-text c \
    --random-effect --no-eol --no-restore-cursor 2>>"$LOG" &
  ttfx_pid=$!

  while kill -0 "$ttfx_pid" 2>/dev/null; do
    if read -r -n1 -t1; then
      dismiss
    fi
  done

  # ttfx exited by itself. 0 = effect finished, loop for another. Anything
  # else (e.g. 134 = abort) is a crash: log it and lock rather than spin or
  # leave a dead black window up.
  wait "$ttfx_pid"; rc=$?
  if [ "$rc" -ne 0 ]; then
    echo "$(date -Is) ttfx exited rc=$rc -- locking" >>"$LOG"
    cleanup
  fi
done
