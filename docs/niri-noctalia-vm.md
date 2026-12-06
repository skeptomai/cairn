# Niri + Noctalia test VM (CachyOS, plain QEMU)

Written 2026-12-06. **Status: working.** The VM boots to the SDDM login screen,
logs into a Niri session, and shows the Noctalia desktop. The same install done
by hand on a laptop needed none of the fixes below (real GPU).

Source runbook: `~/Downloads/niri-test-runbook.md` (kept outside the repo).
This doc records what actually had to change to make it work, and what to
expect when you do it again.

## Setup as built

| Item | Value |
|---|---|
| Directory | `~/niri-test/` |
| Disk | `niri-test.qcow2`, 20 GiB, btrfs root (installer default) |
| ISO | `cachyos-desktop-linux-261122.iso` (sha256 verified against the mirror) |
| Launch scripts | `run-installer.sh` (ISO attached, `-boot d`), `run-vm.sh` (disk only) |
| Firmware | legacy BIOS (no OVMF). Installer created a 1 MB BIOS-boot partition, a 4 GB FAT `/boot`, and btrfs `/` with `@ @home @root @srv @cache @tmp @log` |
| Installer choice | the installer's own **Niri** desktop option |

What that option installs (checked in the VM's pacman db): `cachyos-niri-noctalia`
1.4.0, `noctalia` 5.6.0, `niri` 26.04, `sddm` 0.21.0. Noctalia comes with it; no
manual `yay`/`pacman` step is needed, contrary to the runbook's steps 6-7.

## Setting changes vs the runbook

### 1. Display device: `-device virtio-vga-gl -display gtk,gl=on` (not `-vga virtio`)

Runbook has `-vga virtio`. That is a 2D-only framebuffer, so Mesa in the guest
falls back to software GL (llvmpipe) and **Niri refuses software EGL**. Symptom:
login succeeds, SDDM starts `niri-session`, then a black screen with an X
cursor (the X cursor is SDDM's own X server left behind). Niri's journal says:

```
failed to initialize renderer, falling back to primary gpu: software EGL renderers are skipped
error adding primary node device ... no allocator available for device
no output for new layer surface, closing
```

Fix: virgl, via `virtio-vga-gl` with the GTK display's GL enabled. Needs
`qemu-full` (or `qemu-hw-display-virtio-gpu-gl`, `qemu-ui-gtk`, `qemu-ui-opengl`).
Verified working with a Wayland (sway) host.

### 2. Masked `drm-module-awaiter-generator` inside the VM disk

Symptom: first boot of the installed system lands in **emergency mode**, never
reaching the UI. Journal: `drm-module-load.target ... timed out`,
`Timed out waiting for device /sys/module/virtio_pci`, then
"Failed to load your GPU driver(s)".

Cause: CachyOS's `/usr/lib/systemd/system-generators/drm-module-awaiter-generator`
(2026) makes `display-manager.service` and `getty@tty1` wait for the GPU's kernel
module to appear as `sys-module-<module>.device`. For a non-Intel/AMD/NVIDIA GPU
it uses the last `modprobe -R` result, which for virtio-vga is `virtio_pci`.
That module is **built into** the CachyOS kernel (listed in `modules.builtin`),
and its udev rule only tags modules with `initstate == live`, which built-ins
never report, so the device unit never exists and the target times out after 60 s.
The GPU itself initialises fine (`virtio_gpu` is up in the log).

Fix (applied offline, then boot works):

```bash
# in the guest, as root (or with the disk mounted at $MNT):
mkdir -p /etc/systemd/system-generators
ln -sfn /dev/null /etc/systemd/system-generators/drm-module-awaiter-generator
```

Remove that symlink if a later `pacman -Syu` fixes the generator upstream
(not yet checked). Not needed on real hardware: the generator works there.

How the fix was applied when the VM could not boot (also the general method for
reading a dead VM's logs): stop the VM, then

```bash
sudo modprobe nbd max_part=8
sudo qemu-nbd --read-only --connect=/dev/nbd0 niri-test.qcow2   # drop --read-only to write
sudo mount -o ro,subvol=/@     /dev/nbd0p3 "$MNT"
sudo mount -o ro,subvol=/@log  /dev/nbd0p3 "$MNT/var/log"
sudo journalctl --directory="$MNT/var/log/journal" --list-boots
# when done, umount in reverse, then: sudo qemu-nbd --disconnect /dev/nbd0
```

Note the journal is in the separate `@log` subvolume; mounting only `@` shows
no journal. Never attach the disk while QEMU is running.

### 3. Rebooting at the end of the installer

The installer is run with `-cdrom ... -boot d`; a reboot inside that same QEMU
process boots the ISO again. **Power off** at the end of the install, then start
the installed system with `run-vm.sh` (no ISO).

## What to expect in the VM

- Installer: GUI (Calamares), default partitioning on the 20 GB virtio disk
  (`/dev/vda`). About 10 minutes with working network. Install target is
  virtual; the host is not touched.
- First boot of the installed system: with fix 2 in place, ~30-60 s to the SDDM
  greeter. The greeter itself runs on X11 (SDDM default) even though the session
  is Wayland; `/usr/share/xsessions` doesn't exist and only `niri.desktop` is
  listed under wayland-sessions.
- After login: Niri 26.04 with Noctalia (bar, launcher). Startup also launches
  CachyOS Hello, NetworkManager agent `org.noctalia.SecretAgent`, a print-queue
  applet, and polkit/portal services.
- Harmless messages in the journal: `TDX not supported by the host platform`,
  `Model not found in latest microcode list`, `limine-snapper-restore: You are
  not in a snapshot`, `Bluetooth service skipped`, `Could not setup default cursor`
  (SDDM), `gkr-pam: unable to locate daemon control file`.
- Performance is virgl-accelerated, not native; judge feel (scrolling,
  animation smoothness) with that in mind. Host GPU load goes up under `gl=on`.
- Window size: QEMU's GTK window is ~1434x797; the guest output is `Virtual-1`.

## Not verified yet

- Runbook step 9's checklist (keybinds, live config reload of
  `~/.config/niri/config.kdl`, Noctalia behaviour, whether scrollable tiling
  feels natural) has not been recorded; the user is to do this by hand.
- Whether `pacman -Syu` in the guest changes the generator behaviour.
- The libvirt path in `VM-TESTING.md` (`virt-install --graphics spice --video
  virtio`) will very likely hit both problems for a CachyOS guest with a Niri
  session. The libvirt equivalents (3D-accelerated virtio video, SPICE GL
  or SDL) are untested here.
- UEFI boot (OVMF) of this VM is untested; this install is legacy BIOS.
- The laptop install used the same ISO and installer option, plus added
  printing/HP printer packages; its package set and post-install state are not
  recorded here.
