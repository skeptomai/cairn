# CLAUDE.md - Cairn Context for AI Assistants

## What this repo is

A CachyOS + SwayFX desktop stack: packages, system-level setup, and every
tracked config, meant to take someone from a fresh CachyOS install to a
working desktop. See `README.md` for the human-facing walkthrough — this
file is for AI-assistant-specific notes.

**Strategy**: configs live in this repo, symlinked into `~/.config/` by
`setup.sh`. System-level changes that can't be symlinks (packages,
mkinitcpio, limine cmdline, root-owned `/etc/greetd/*`) live in
`bootstrap.sh` instead.

## Adding a new tracked config

1. Move the real file/dir from `~/.config/<app>` into `<app>` (don't
   pre-`mkdir` the destination first — `mv` will nest it one level too deep
   if the target directory already exists; this bit us once already).
2. Symlink it back: `ln -sfn "$(realpath <app>)" ~/.config/<app>`.
3. Add a `link <app> <app>` line to `setup.sh`.
4. If it needs a new package, add it to `packages.txt`.
5. Note anything non-obvious in `README.md`.

## Things to not re-litigate

- **Hibernation** is real (disk-backed via `@swap` subvolume + swapfile),
  not zram — zram can't hold a hibernation image across a power cycle. Fully
  verified via a live hibernate/resume cycle on 2026-09-05. Don't suggest
  simplifying this to zram-only.
- **Hibernate needs three things together, or it silently fails to resume**
  (reads the image fine, fails validation, falls through to a cold boot —
  looks like hibernate "killed all processes"): the `nvidia-hibernate`/
  `nvidia-suspend`/`nvidia-resume` services enabled, `NVreg_
  PreserveVideoMemoryAllocations=1`, AND nvidia excluded from early KMS. The
  last one is the easy one to get wrong here specifically: CachyOS's `chwd`
  tool auto-generates `/etc/mkinitcpio.conf.d/10-chwd.conf` which force-adds
  nvidia to `MODULES` regardless of the base `mkinitcpio.conf` — don't edit
  that file (chwd regenerates it), the actual fix is a later-sorted
  `99-no-nvidia-early-kms.conf` drop-in that filters it back out. Full
  writeup: `docs/hibernate-swap-luks.md`. All three pieces are in
  `bootstrap.sh`. Regressed 2026-09-06 after the 2026-09-05 verification,
  once the dGPU was actively bound — hadn't hit the chwd interaction before.
- **The mkinitcpio `kms` hook must NOT be in `HOOKS`** (fixed 2026-11-21). With
  the Intel iGPU, early KMS made cold hibernate resume fail: power-on, black
  display, dead input, no journal, and the image was consumed. Removing `kms`
  restored it on the first retest. `kms` was only the stock CachyOS default, never a
  deliberate choice. `bootstrap.sh` strips it. Don't re-add it. Diagnosis in
  `docs/hibernate-resume-debug-plan.md`. Untested with the dGPU enabled.
- **As of 2026-11-21 the NVIDIA dGPU on omen is disabled in BIOS** (battery
  savings), so `lspci` shows only the Intel Arrow Lake iGPU and
  `bootstrap.sh`'s NVIDIA block would skip itself on a fresh install. The
  NVIDIA hibernate pieces above are still installed on omen but inert there.
  The hibernate fix was verified *with* the dGPU bound; hibernate with it off
  is being re-tested. Also: the 2026-11-20/21 failures were **s2idle suspend**,
  not hibernate — the Intel AX211 wifi (iwlwifi) firmware died around then
  (`device is gone during suspend`, `Failed to start RT ucode: -110`) and only
  a reboot recovered it; the keyboard/display freeze on resume was never
  explained and has not recurred. See the next entry for the fix.
- **Suspend: stay on s2idle, with `acpi.ec_no_wakeup=1`** (fixed/verified
  2026-11-22, `docs/suspend-debug-plan.md`). The HP EC fires ACPI GPE 0x6E ~1/s
  during s2idle, so the machine re-woke every second and never reached deep idle
  (`slp_s0_residency` 0, high drain, pulsing power LED). The param
  fixes it (zero wake loops, ~93% S0ix, C10 residency) and is added to the limine
  cmdline by `bootstrap.sh`. **Don't switch to S3 (`mem_sleep=deep`):** the BIOS
  (HP F.03) hangs entering it, forced power-off needed (tested 2026-11-21).
  Don't mask GPE 0x6E; it is the EC's own event line (lid, battery, hotkeys). Five
  s2idle cycles up to 9 h 23 min worked cleanly. The original 14.5 h freeze is
  unexplained (cold storage was a theory, unproven); if it recurs, test 3 in the
  plan (unload/reload iwlwifi around sleep) is the next step.
  **It recurred 2026-11-23** after a clean 9 h 50 s2idle (AX211 dead on resume, survived
  a reboot and two poweroffs), so it is not the wake loop. Mitigation: lid close is
  `suspend-then-hibernate` after 1 h (`systemd/`, installed by `bootstrap.sh`). Don't revert
  to plain suspend without reading `docs/suspend-debug-plan.md` section 5.
  First cycle verified 2026-11-23 (1 h s2idle, 6 h hibernate, clean resume, wifi OK, dGPU off).
- **Silent awake-idle hard freeze, 2026-11-30** (dGPU re-enabled in BIOS): froze
  ~11 h after the last clean s2idle resume, rustlock showing, journal just stops
  at 04:33:18 with no oops/Xid/MCE and empty pstore. It was **not** a failed
  suspend/hibernate (don't re-investigate sleep first). Staged in `bootstrap.sh`,
  live after next reboot: `nowatchdog` removed (it disabled the lockup detectors, so
  panic-on-lockup couldn't fire) + `softlockup_panic=1 hardlockup_panic=1 panic=30`,
  `kernel.sysrq=1`, and `NVreg_DynamicPowerManagement=0x00` (turns off fine-grained
  runtime D3; the dGPU was in D3 ~96% of the time, prime unproven suspect). If it
  freezes again: check `/sys/fs/pstore` and `journalctl -b -1` first. Untried, in
  order: D3 wake/suspend stress loop (`nvidia-smi -L`, poll
  `power/runtime_status`), disable `nvidia-powerd`, `i915.enable_psr=0`. Backup of
  the old cmdline: `/etc/default/limine.bak-2026-11-30`.
- **Greetd's keyboard layout must match the real sway session's layout
  exactly** — a real, previously-confusing bug (correct passwords looking
  like failed logins because the greeter and the real session were reading
  different layouts), not an oversight. `bootstrap.sh` derives both from
  `localectl status` (whatever the CachyOS installer set) rather than a
  hardcoded default — don't reintroduce a hardcoded layout in
  `sway/config`/`greetd/config.toml.tmpl`; that's what caused this bug once
  already, just with a different fixed value ("us" instead of a personal
  Dvorak default). Also: `bootstrap.sh` writes the generated
  `10-keyboard.conf` into `sway/local.conf.d/` (the repo checkout itself),
  not `$HOME/.config/sway/local.conf.d/` — on `install.sh`'s actual run
  order (bootstrap before setup), `~/.config/sway` is still a plain real
  directory when this runs, and `setup.sh` later backs that whole directory
  up and replaces it with a symlink to this checkout, stranding anything
  written through the `$HOME/.config` path. Found on a genuine fresh-VM
  install 2026-09-09 — never caught before because prior VM cycles kept
  re-running `bootstrap.sh` on top of an already-`setup.sh`'d machine, where
  the symlink already existed.
- **Never put `;` in a sway `exec`/`exec_always` line.** Sway splits on `;` as its
  own command separator, so `exec_always pkill -x swayidle; swayidle ...` runs the
  pkill and then tries `swayidle` as a *sway* command (`Unknown/invalid command`),
  and swayidle never starts: no screensaver/lock/DPMS timers. This was the line from
  `6299e6b` (2026-09-10) until fixed 2026-12-05; the launch now lives in
  `lockscreen/start-swayidle.sh`. After any idle change, check `pgrep -x swayidle`
  and `journalctl --user -b | grep "Unknown/invalid"`. A 1 s probe
  (`swayidle -w timeout 1 'echo IDLE' resume 'echo ACTIVE'`) shows idle detection works.
- **`kdeglobals-file`** is named that way (not just `kdeglobals`) because it's
  a single file, not a directory, and the existing `link()` helper in
  `setup.sh` assumes directory-shaped sources elsewhere — check `setup.sh`
  before assuming a naming inconsistency is a mistake.
- **`swayosd` and `yazi`** are packages with no tracked config — that's
  correct, not missing. They run on packaged defaults here.
- **rustlock requires `/etc/pam.d/rustlock`** (`lockscreen/rustlock.pam`,
  installed by `bootstrap.sh`) — without it, PAM falls back to
  `/etc/pam.d/other` (`auth required pam_deny.so`), so rustlock rejects
  every password, including a correct one, with no error beyond a generic
  auth failure. Can only happen by rebuilding/installing the binary by hand
  outside `bootstrap.sh`'s rustlock block, which always installs both
  together — a full `bootstrap.sh` run can't reproduce it. Found the hard
  way 2026-09-09, and made worse by `pam_faillock`: enough failed attempts
  against the missing-PAM-config rustlock (or any lock screen) temporarily
  locks the account itself, so even a *subsequent, correct* password on a
  live, otherwise-working lock screen (swaylock included) then fails too,
  until `sudo faillock --user <you> --reset` clears it. Confirmed fixed via
  a live `$mod+l` test the same day: rustlock started, accepted the real
  password, exited cleanly.
- **`elephant.service` and `walker.service` get `restart`, not just
  `enable`, on every `setup.sh` run** — don't "simplify" this to
  `enable --now` (a no-op if already active). `elephant` (walker 2.x's
  search backend) only scans its providers, including
  `elephant/menus/*.lua`, once at startup and never hot-reloads, so a
  newly added preset/menu silently doesn't show up in the
  `Super+Ctrl+Shift+Space` theme picker without a restart. And `walker`
  holds its own connection to `elephant` from its own startup, so
  restarting `elephant` without also restarting `walker` leaves it talking
  to the dead process. Symptom in both cases looks identical: the
  theme-picker menu opens empty with no error. Both services previously
  ran as plain `exec`/manual-enable with no restart-on-crash, which is why
  this was hard to track down — found 2026-09-06/2026-09-07 on the VM.

## Metadata

- **Distro**: CachyOS
- **Compositor**: SwayFX
