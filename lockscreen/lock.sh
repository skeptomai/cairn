#!/usr/bin/env bash
# The actual lock invocation -- rustlock (built from source, see
# bootstrap.sh) instead of plain swaylock. Kept as its own script so
# sway/config's several call sites (idle lock, before-sleep, lid close,
# $mod+l) share one tuned configuration instead of repeating these flags.
#
# rustlock logs its own [INFO] lines to stdout unconditionally -- silenced
# here so they don't flash on whatever terminal happens to still be
# visible during handoff (e.g. the screensaver's ghostty window, when
# reached via screensaver/run-screensaver.sh's --lock-on-exit chain).
#
# Single-instance via flock: several paths can race to lock at once (the
# screensaver's fail-closed chain, swayidle's own lock stage, lid close). fd 9
# survives the exec, so the lock is held for rustlock's lifetime.
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/rustlock.flock"
flock -n 9 || exit 0
rustlock \
  --screenshots \
  --clock \
  --effect-blur 7x5 \
  --effect-vignette 0.5:0.5 \
  --ring-shape hexagon \
  --indicator-radius 100 \
  --indicator-thickness 7 \
  --ring-color 6fd6c2 \
  --key-hl-color 6fd6c2 \
  --verifying-color 0072FF \
  --line-color 00000000 \
  --inside-color 1b1e2688 \
  --separator-color 00000000 \
  --fade-in 0.3 \
  --wrong-password-duration 800 \
  --pam-service rustlock \
  >/dev/null 2>&1 &
lock_pid=$!

# Only tear down the screensaver once the session lock has had time to engage.
# The saver window keeps focus until then, so keystrokes typed during rustlock's
# startup (screenshot, blur) go to a dying terminal, not the app underneath.
# If rustlock died on startup, leave the saver up rather than reveal the desktop.
sleep 1
if kill -0 "$lock_pid" 2>/dev/null; then
  pkill -f '[r]un-screensaver.sh' 2>/dev/null
  pkill -x ttfx 2>/dev/null
fi
wait "$lock_pid"
