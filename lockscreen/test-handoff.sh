#!/usr/bin/env bash
# Leak test for the screensaver -> lock handoff. Run in a fresh terminal and
# leave that terminal focused; it acts as the "app in the foreground" that must
# NOT receive keystrokes once the lock is coming up.
#
#   ./test-handoff.sh [saver_seconds=10] [lock_seconds=20]
#
# 1. Swaps your swayidle for a throwaway one with short timers.
# 2. Hands off the keyboard: saver starts at saver_seconds, lock at lock_seconds.
# 3. When the animation vanishes / lock appears, MASH KEYS (e.g. "leakxyz"),
#    then type your password to unlock.
# 4. Back here, press Esc. Anything this terminal captured leaked past the lock.
#
# Restores your real swayidle (swaymsg reload) on exit, however it exits.

set -u
SAVER_S="${1:-10}"
LOCK_S="${2:-20}"
CAIRN="$HOME/.local/share/cairn-repo"
STOP_SAVER='pkill -f "[r]un-screensaver.sh" 2>/dev/null; pkill -x ttfx 2>/dev/null'

restore() {
  stty "$saved_tty" 2>/dev/null
  [ -n "${idle_pid:-}" ] && kill "$idle_pid" 2>/dev/null
  swaymsg reload >/dev/null 2>&1   # exec_always restarts the real swayidle
  echo
  echo "Restored real swayidle."
}
saved_tty="$(stty -g)"
trap restore EXIT

pkill -x swayidle
swayidle -w \
  timeout "$SAVER_S" "$CAIRN/screensaver/launch-screensaver.sh" \
    resume "$STOP_SAVER" \
  timeout "$LOCK_S" "$CAIRN/lockscreen/lock.sh" &
idle_pid=$!

echo "Test swayidle running: saver at ${SAVER_S}s, lock at ${LOCK_S}s."
echo "Hands OFF keyboard and mouse until the animation is gone / lock appears."
echo "Then mash keys, unlock with your password, and press Esc here."
echo

stty -echo -icanon min 1
buf=""
while IFS= read -rsn1 c; do
  [[ "$c" == $'\e' ]] && break
  buf+="$c"
done
stty "$saved_tty"

echo
if [ -z "$buf" ]; then
  echo "PASS: nothing leaked into this terminal."
else
  echo "LEAK: this terminal received ${#buf} chars: [$buf]"
fi
