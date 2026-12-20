# Full system upgrade for PrusaSlicer -- 2026-12-19

## Why this happened

Goal: install PrusaSlicer 2.9.8 (`extra/prusa-slicer`, same as upstream's
latest stable; upstream also has 3.0.0-beta1, deliberately not used).

`sudo pacman -S prusa-slicer` failed: omen's sync database was stale and the
mirrors had already dropped the older `wxwidgets-gtk3` and `webkit2gtk-4.1`
builds it listed (HTTP 404). Fixing that with `pacman -Sy` + a single install
is a partial upgrade (unsupported on Arch), so the decision was a full
`pacman -Syu`, which is **734 packages**, including the kernel, firmware, the
nvidia-open modules and the Limine boot stack.

## Baseline before the upgrade (for comparison afterwards)

| Item | Value |
|---|---|
| Running kernel | `7.3.6-3-cachyos` |
| Pending kernel | `linux-cachyos` 7.3.6-3 -> 7.3.9-1; `linux-cachyos-lts` 6.18.65-1 -> 6.18.68-1 |
| Other boot-critical updates | `limine` 12.11.1 -> 12.12.0, `limine-mkinitcpio-hook` 1.40.0 -> 1.41.1, `limine-snapper-sync` 1.32.1 -> 1.33.2, `linux-firmware` 20261019 -> 20261124, `nvidia-open` modules for both kernels |
| nvidia-utils | 620.73.04-1 |
| Last snapper snapshot | 171 (post), 2026-12-12 |
| Cmdline | `rw rootflags=subvol=/@ root=UUID=01bc3da7-... resume=UUID=01bc3da7-... resume_offset=27010304 efi_pstore.pstore_disable=0 systemd.log_level=debug rd.udev.log_priority=debug ignore_loglevel acpi.ec_no_wakeup=1 softlockup_panic=1 hardlockup_panic=1 panic=30` |
| mkinitcpio HOOKS | `base systemd autodetect microcode modconf block keyboard sd-vconsole plymouth resume filesystems` (+ `sd-btrfs-overlayfs` from the limine-snapper-sync drop-in; no `kms`) |
| mkinitcpio drop-ins | `10-chwd.conf`, `10-limine-snapper-sync.conf`, `99-no-nvidia-early-kms.conf` |
| nvidia services | `nvidia-hibernate`, `nvidia-suspend`, `nvidia-resume` all enabled |
| Resume device | `/sys/power/resume` = 259:2; swapfile `/swap/swapfile` 32G (prio -1) + zram |
| EFI BootOrder | `0002,0000,0001,0003,9999` (0002 and 0000 are both Limine; 0001 Windows) |
| ESP | `/boot` (4.0G, 2.7G free) holds `limine.conf`, `EFI/limine/limine_x64.efi`, `intel-ucode.img`, `initramfs-linux-cachyos-hibfix.img` (hand-built hibernate-fix test image) |

Backups taken before the upgrade, in `~/pre-upgrade-backup-20261219/`:
`limine.conf`, `/etc/default/limine`, `/etc/mkinitcpio.conf`,
`/etc/mkinitcpio.conf.d/`.

## Safety net

- `snap-pac` is installed with `05-snap-pac-pre.hook` / `zz-snap-pac-post.hook`:
  pacman takes a **pre** and **post** snapper snapshot of `/` (the `@` subvolume)
  around the transaction.
- `limine-snapper-sync` mirrors snapshots into the Limine "Snapshots" submenu,
  so a broken boot can be rolled back from the boot menu (see
  `docs/` / the 2026-12-19 snapshot notes: sync happens through the snapper
  plugin, not the watcher daemon).
- Snapshots cover `/` only. `/boot` (the ESP) is **not** snapshotted, hence the
  file backups above.

## Procedure

1. `sudo pacman -Syu` (everything), then `sudo pacman -S prusa-slicer`.
2. Confirm the pre/post snapshot pair exists and Limine lists it.
3. Confirm initramfs and `limine.conf` were regenerated for the new kernel.
4. Confirm the PrusaSlicer desktop entry shows up in Walker (elephant and
   walker must both be restarted after desktop-file changes).
5. Reboot (not done as part of the upgrade; user decides when).

## REQUIRED FOLLOW-UP: test and repair hibernate and boot config

The upgrade touches everything this machine's fragile boot/hibernate setup
depends on (CLAUDE.md, "Things to not re-litigate"). **After the reboot, test
all of the following and repair whatever the upgrade changed:**

- [ ] `limine.conf` still has the expected top entries (linux-cachyos, the
      `-watchdog-test`, `-hibfix-test` and `-lts` entries) and the Snapshots
      submenu; the custom cmdline above is intact (resume=, resume_offset=,
      `acpi.ec_no_wakeup=1`, the lockup-panic flags). `limine-mkinitcpio-hook`
      1.41 may regenerate `limine.conf`/`/etc/default/limine` -- diff against
      `~/pre-upgrade-backup-20261219/`.
- [ ] `/etc/mkinitcpio.conf` HOOKS unchanged, **`kms` still absent**, `resume`
      present; the three drop-ins present; `99-no-nvidia-early-kms.conf` still
      filters nvidia back out of early MODULES (chwd regenerates `10-chwd.conf`).
- [ ] The new initramfs contains no early nvidia modules
      (`lsinitcpio /boot/.../initramfs | grep nvidia`).
- [ ] EFI: `efibootmgr` BootOrder still `0002,0000,...`; the Limine EFI binary
      was redeployed (`80-limine-efi-deploy.hook`) and the system boots Limine.
- [ ] Kernel `7.3.9-1` boots; nvidia loads (`nvidia-smi`); `nvidia-hibernate`,
      `-suspend`, `-resume` still enabled; `NVreg_PreserveVideoMemoryAllocations=1`
      still set.
- [ ] **Hibernate round trip works** (`systemctl hibernate`, power on, session
      restored, wifi OK, display OK). A failure shows as a cold boot after
      the image is read -- see `docs/hibernate-swap-luks.md` and
      `docs/hibernate-resume-debug-plan.md`.
- [ ] **Suspend**: s2idle still reaches deep idle with `acpi.ec_no_wakeup=1`;
      suspend-then-hibernate (1 h) still configured (`docs/suspend-debug-plan.md`).
- [ ] Wifi (AX211) comes up after resume; `linux-firmware` changed.
- [ ] If anything is broken and not quickly fixable: boot the pre-upgrade
      snapshot from the Limine Snapshots menu, or the `-lts` entry, then
      restore the backed-up files.

## Log

- 19:48 `sudo pacman -Syu --noconfirm` ran clean (exit 0). snap-pac pre/post pair
  **173 / 174**; `limine-snapper-sync` added snapshot 174 to the Limine menu
  (54 snapshots). Log: `~/pre-upgrade-backup-20261219/pacman-syu.log`.
- Boot stack after upgrade: `linux-cachyos` 7.3.9-1, `-lts` 6.18.68-1,
  `limine` 12.12.0-1, `limine-mkinitcpio-hook` 1.41.1-1, `limine-snapper-sync`
  1.33.2-1, nvidia-utils 620.85.02-1, `/boot/EFI/limine/limine_x64.efi`
  redeployed by the hook. EFI BootOrder unchanged (`0002,0000,...`).
- Diffed against the backups: `/etc/default/limine`, `/etc/mkinitcpio.conf`
  and all three drop-ins are **identical**. `/boot/limine.conf` changed only in
  the kernel-version comments and image hashes of the linux-cachyos and -lts
  entries (cmdlines, resume=/resume_offset=, ec_no_wakeup, lockup-panic flags
  intact) plus the new snapshot 174 submenu entry.
- New `/etc/limine-snapper-sync.conf.pacnew` (comment rewording + an
  `EXCLUDE_SNAPSHOT_ENTRIES="Windows*, windows*"` example); left unapplied.
- 19:5x `sudo pacman -S prusa-slicer` -> 2.9.8-3 (snapshot pair 175/176).
  Launchers `PrusaSlicer.desktop` and `PrusaGcodeviewer.desktop` ship with the
  package; elephant + walker restarted, `elephant query` lists both.
- **Not yet done:** reboot into 7.3.9-1 and the checklist above (hibernate
  round trip, suspend, nvidia, initramfs contents). Running kernel is still
  7.3.6-3 until then. Initramfs contents were not inspected pre-reboot.
- 19:58 **Hibernate round trip on 7.3.9-1 (dGPU enabled): passed.** `systemctl hibernate`
  -> `PM: hibernation entry`, S4 snapshot, nvidia-hibernate/-resume services ran,
  resumed into the same session (same boot_id, `HibernateLocation` EFI var consumed,
  wifi reconnected, `nvidia-smi -L` sees the RTX 5070, dGPU runtime_status active,
  swayidle running). Boot checks before it: kernel 7.3.9-1, BootOrder `0002,0000`,
  `resume=`/`resume_offset=` intact, 3 nvidia sleep services enabled, no nvidia in
  initramfs. Not yet done: suspend test, `suspend-then-hibernate` lid cycle.
- 20:05 **Plain s2idle suspend on 7.3.9-1: passed.** ~7 min asleep (`PM: suspend entry
  (s2idle)` -> `suspend exit`), no wake loop in the journal, iwlwifi came back and
  reassociated in ~5 s, bluetooth controller powered, dGPU active, swayidle running.
  Still untested: lid-close `suspend-then-hibernate` cycle.
