# Default apps: audit and proposal

Written 2026-12-05. **Status: audit done, proposal drafted, nothing applied.**
`mimeapps.list` and every file named below are unchanged by this doc.

## Why this exists

Fixing `~/.local/share/applications/FreeCAD.desktop` (stale RC3 AppImage path,
old logo) showed that cairn tracks very little of "which app does what". The
FreeCAD launcher was a hand-edited file outside the repo, so nothing noticed
when the AppImage was replaced. Omarchy treats default apps as a first-class
concern, so this is the equivalent audit for cairn.

## Audit (2026-12-05)

### 1. Hardcoded apps

- `sway/config`: `$term ghostty` and `$menu walker` are variables. `thunar`,
  `chromium`, `vesktop`, `wlogout` and `waypaper` are written into their binds.
  `$mod+Shift+v` pipes to `rofi -dmenu`; rofi is not a tracked package (not
  verified whether it is installed).
- `waybar/config-sway.jsonc`: `ghostty -e nmtui`, `ghostty -e btop`.
- `screensaver/launch-screensaver.sh`: `ghostty`.
- `theming/apply-theme.py`: per-app reload hooks (ghostty, alacritty,
  chromium, vesktop, emacs).
- `applications/nvim-ghostty.desktop`: `ghostty -e nvim`.
- `EDITOR`, `VISUAL`, `BROWSER`, `TERMINAL` are all **unset**; `uwsm/env*` does
  not define them.
- `~/.local/bin/xdg-terminal-exec` is a hand-copied, untracked file. Nothing in
  the repo references it.

Only `$term` is a real indirection. Changing terminal means editing ~5 files.

### 2. Actual MIME defaults vs tracked

Tracked `mimeapps.list` covers only: directory (thunar), text/plain
(nvim-ghostty), http/https/html/about/unknown (chromium), discord (vesktop),
claude-cli. Everything else falls through to whichever package registered last:

| Type | Actual handler | Issue |
|---|---|---|
| mp4, mkv, mp3 | HandBrake (`fr.handbrake.ghb`) | A transcoder owns media. `vlc` and `mpv` are not installed (`vlc-plugins-all` is, without `vlc`). |
| flac, svg, json | Firefox | Firefox installed but not the chosen browser. |
| png, jpg, gif, webp, pdf | Chromium | `imv` is installed but unused. |
| AppImage | `cachyos-pi.desktop` | cachyos-pi is **not installed**; stale association. |
| zip, tar, gz | Ark | Fine, untracked. |
| markdown, shell scripts | none | Do not even open in the text default. |
| `.FCStd`, STL, magnet | none | No FreeCAD association. |
| mailto | `emacs-mail.desktop` | Probably intended, untracked. |

### 3. Installed but untracked

- ~295 explicitly installed packages, ~74 tracked in `packages.txt`
  (last regenerated 2026-09-06). Most of the gap is CachyOS base, firmware,
  printing and kernels. User-facing gaps: `firefox`, `kitty`, `discord`
  (alongside `vesktop`), `steam`, `signal-desktop`, `1password` + cli,
  `libreoffice-fresh`, `handbrake`, `makemkv`, `emacs-wayland`, `ark`, `imv`,
  `meld`, `pavucontrol`, `nwg-displays`; editors `micro`, `nano`, `vim`,
  `neovim` all coexist. (Check `bootstrap.sh` too: AUR packages such as
  `elephant-*`, `hypa-ttfx-bin`, `bibata-cursor-theme-bin` are installed there.)
- Outside pacman: `/opt/{1Password,claude-code,easyeda,vesktop}`; AppImages
  FreeCAD (`~/FreeCAD/`) and LycheeSlicer (`~/Downloads`); ~25 hand-installed
  binaries in `~/.local/bin` (`aicr`, `kubectl`, `clusterctl`, `sonobuoy`, `mc`,
  `hydectl`, AI CLIs, ...) with no manifest.
- Untracked `.desktop` files in `~/.local/share/applications`: `FreeCAD.desktop`,
  `claude-code-url-handler.desktop`, a Chromium PWA launcher. Only
  `nvim-ghostty.desktop` is tracked (symlinked by `setup.sh`).
- Autostart: `1Password` only, untracked.

## Proposal (not applied)

### A. Proposed `mimeapps.list`

Uses only apps that are installed today. Lines marked `?` need a decision.

```ini
[Default Applications]
# files / text
inode/directory=thunar.desktop
text/plain=nvim-ghostty.desktop
text/markdown=nvim-ghostty.desktop
text/x-shellscript=nvim-ghostty.desktop
application/json=nvim-ghostty.desktop
# web
x-scheme-handler/http=chromium.desktop
x-scheme-handler/https=chromium.desktop
x-scheme-handler/about=chromium.desktop
x-scheme-handler/unknown=chromium.desktop
text/html=chromium.desktop
application/pdf=chromium.desktop                 # ? or install zathura/okular
# images
image/png=imv.desktop                            # ? imv is installed, unused
image/jpeg=imv.desktop
image/gif=imv.desktop
image/webp=imv.desktop
image/svg+xml=imv.desktop                        # ? or keep in chromium
# audio/video: nothing sensible installed
video/mp4=?                                      # ? install mpv or vlc, then set
video/x-matroska=?
audio/mpeg=?
audio/flac=?
# archives
application/zip=org.kde.ark.desktop
application/x-tar=org.kde.ark.desktop
application/x-compressed-tar=org.kde.ark.desktop
application/gzip=org.kde.ark.desktop
# schemes
x-scheme-handler/mailto=emacs-mail.desktop       # ? confirm intended
x-scheme-handler/discord=vesktop.desktop
x-scheme-handler/claude-cli=claude-code-url-handler.desktop
# local apps
application/x-freecad=FreeCAD.desktop            # ? needs the FreeCAD.desktop MimeType= line
```

Notes:
- Removing the `application/vnd.appimage=cachyos-pi.desktop` association needs
  a `[Removed Associations]` entry or uninstalling whatever ships that mimeinfo.
- HandBrake keeps its `.desktop` file but should lose video/audio default.
  Setting explicit defaults above overrides it; no package removal needed.

### B. Roles layer (terminal / browser / editor / ...)

Goal: one place says "the terminal is X, the browser is Y, the editor is Z".

Option 1, env-only: export `TERMINAL`, `BROWSER`, `EDITOR`, `VISUAL` from
`uwsm/env`. Cheap, but sway's `set $term` cannot expand environment variables,
so binds would still name apps.

Option 2 (leaning): a tracked `defaults.conf` (`TERMINAL=ghostty`,
`BROWSER=chromium`, `EDITOR=nvim`, `FILEMANAGER=thunar`, ...) read by both
`uwsm/env` and a small `bin/cairn-launch <role>` wrapper. Sway binds, waybar
`on-click` and the screensaver call `cairn-launch terminal`, etc. Swapping the
terminal becomes one line. Cost: one more indirection to debug.

Open question: should `.desktop` generation (nvim-ghostty, FreeCAD) also be
templated from the same file?

### C. Recording hand-installed apps

Decide per category; do not invent a mechanism before the first two decisions:
- AppImages and `/opt` apps: a tracked `applications/` entry using a template or
  a documented path, with the AppImage location noted in `bootstrap.sh`.
- `~/.local/bin`: a short manifest (name, source, why), not tracked binaries.
- Regenerate `packages.txt` against `pacman -Qqen` / `-Qqem`, then prune
  unused apps (Firefox, kitty, Discord, extra editors) or consciously keep them.

## Decisions needed from the user

1. Media player: install `mpv` or `vlc`, or something else?
2. Image viewer: confirm `imv`; SVG in `imv` or Chromium?
3. PDF viewer: stay with Chromium, or install a dedicated viewer?
4. Roles layer: Option 1 or Option 2? Template `.desktop` files too?
5. Prune or keep: Firefox, kitty, Discord, `micro`/`nano`/`vim`.
6. `mailto` really `emacs-mail.desktop`?

## Already done on 2026-12-05 (context)

- `FreeCAD.desktop`: `Exec=` points at `FreeCAD_26.3-Linux-x86_64.AppImage`,
  `Icon=` is `~/FreeCAD/FreeCAD-logo-26.3.svg` (new logo, extracted from the
  AppImage). Old `FreeCAD-logo.png` left in place. Not tracked in the repo.
- Sway rule `for_window [app_id="freecad"] ... workspace $ws6` committed
  (`9717a7f`). The `app_id` match is unverified against the 26.3 AppImage.
