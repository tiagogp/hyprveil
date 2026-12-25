# Hyprveil

[![quality](https://github.com/tiagogp/hyprveil/actions/workflows/quality.yml/badge.svg)](https://github.com/tiagogp/hyprveil/actions/workflows/quality.yml)

A Fedora + Hyprland desktop that behaves like one system: the bar, dock, menus,
settings, notifications, lock, login and even the boot screen share the same dark
glass and take their accent color from your wallpaper.

![Desktop with the bar, the dock and a terminal](docs/images/desktop.webp)

The interface is in Brazilian Portuguese; the documentation is in English.

## Screenshots

| | |
|---|---|
| ![Launcher](docs/images/launcher.webp) **Launcher**: apps, open windows and actions | ![Panel](docs/images/panel.webp) **Panel**: connections, sound, system load and music |
| ![Notifications](docs/images/notifications.webp) **Notifications**: history, read marks, delete one or all | ![Settings](docs/images/settings.webp) **Settings**: ten pages, with search |
| ![Wallpapers](docs/images/wallpaper-picker.webp) **Wallpapers**: preview before applying | ![Shortcuts](docs/images/cheatsheet.webp) **Shortcuts**: searchable by key or action |
| ![Lock screen](docs/images/lock.webp) **Lock**: the login screen looks the same | ![Power](docs/images/power.webp) **Power**: lock, suspend, log out, restart, shut down |

Change the wallpaper and the accent follows:

![The same desktop with the Terracota veil and its accent](docs/images/desktop-accent.webp)

The optional boot animation:

![The Hyprveil mark behind a veil of light](docs/images/boot.gif)

## What you get

- **A shell in Quickshell**: top bar with workspaces, music and app icons (tray),
  dock, launcher, window overview, calendar, and volume and brightness feedback.
- **Real settings** (`SUPER+I`): Wi-Fi with password and hidden networks,
  Bluetooth pairing, sound, monitors with automatic undo, keyboard and mouse,
  appearance, bar and dock, notifications and power.
- **Adjustable glass**: blur in four levels and an optional dither with strength
  and dot size, set apart for the bar and dock.
- **Living wallpapers**: four veils of light in dither that move slowly, follow the
  pointer and carry on behind the lock screen.
- **Sharp text**: one choice of rendering for GTK, Qt, X11 and Flatpak apps.
- **Themes for the rest**: Kitty, Starship, Rofi, GTK 3/4 and Qt 5/6, with Funnel
  Display titles and JetBrains Mono text.
- **Care with your files**: backups before replacing anything, your own lines in
  `local.conf` kept, and `reduced` motion for those who prefer it.

The main shortcuts; the shortcuts window lists them all:

| Keys | Action |
|---|---|
| `SUPER+Enter` | Terminal |
| `SUPER+Space` | Launcher |
| `SUPER+Tab` | Window overview |
| `SUPER+I` | Settings |
| `SUPER+N` | Panel |

## Requirements

- Fedora 44 or Fedora 43. Other Fedora versions may work, but they are outside
  the release-tested support window in `support/fedora-releases.conf`.
  Hyprveil targets one distribution and one compositor on purpose: the
  installer probes real DNF/COPR package sources and the config assumes
  Hyprland, and supporting more of either would mean testing configurations
  no one commits to a smoke test. Porting the config by hand to another
  distro or compositor is reasonable; the installer will not attempt it for
  you.
- A Wayland-capable system that can run Hyprland.
- Hyprland 0.56.x for the managed Hyprlang configuration. The installer uses
  the Fedora repositories and offers the `mineiro/hyprland` COPR when needed.
- `dnf`, Bash, and a user account allowed to install packages with `sudo`.
- Network access during package installation, unless all required packages are
  already installed from enabled repositories.

## Install

```bash
git clone https://github.com/tiagogp/hyprveil.git
cd hyprveil
./install.sh
```

The installer looks in the enabled Fedora repositories first, offers COPR only when
needed, and backs up the configuration it replaces. It is safe to run again.

Important warnings:

- Run `./hyprveil setup` after installing to detect monitors and pick keyboard,
  apps, and idle timers. For common single-monitor hardware the shipped catch-all
  layout already works; `setup` is what handles multi-monitor and custom scale
  without hand-editing `~/.config/hypr/monitors.conf`.
- Desktop deployment replaces its managed configuration trees; the separate
  boot opt-in also changes Plymouth and one initramfs image. Read [docs/INSTALL.md](docs/INSTALL.md) and [docs/RECOVERY.md](docs/RECOVERY.md)
  before installing on a daily-driver machine.

## Optional: boot animation and login screen

Neither is installed unless you ask, because both change parts of the system
outside your home folder. Each keeps a copy of what it replaces.

```bash
sudo ./hyprveil boot --preview    # what would change
sudo ./hyprveil boot --install    # animation while Linux starts and shuts down
sudo ./hyprveil boot --restore    # back to the previous one

./hyprveil login                  # what would change
sudo ./hyprveil login --install   # login screen in the same style
sudo ./hyprveil login --restore
```

The boot theme supports Fedora 43 and 44 with GRUB and rebuilds one kernel image.
See [docs/BOOT.md](docs/BOOT.md) and [docs/LOGIN.md](docs/LOGIN.md).

## Optional: apps and graphics driver

Choose from Brave, VS Code, Spotify, Discord and OBS, make Brave the default
browser in Firefox's place, and install the driver for the detected NVIDIA, AMD or
Intel card. See [docs/APPS.md](docs/APPS.md).

```bash
./hyprveil apps --preview
./hyprveil apps
```

## Documentation

The docs are intentionally small:

- [docs/TEMPLATE.md](docs/TEMPLATE.md): what to edit after cloning, generated
  files, state, and safe customization flow.
- [docs/INSTALL.md](docs/INSTALL.md): installer behavior, reruns, and backups.
- [docs/DESIGN-SYSTEM.md](docs/DESIGN-SYSTEM.md): the rules for corners, sizes,
  layers, color and motion.
- [docs/CONFIGURATION.md](docs/CONFIGURATION.md): managed files, state, tokens,
  accents, keybindings, and optional dependencies.
- [docs/BOOT.md](docs/BOOT.md): optional Plymouth theme, guarded installation and boot recovery.
- [docs/LOGIN.md](docs/LOGIN.md): optional login screen, fallbacks and restore.
- [docs/APPS.md](docs/APPS.md): optional apps, default browser and graphics driver.
- [docs/HARDWARE.md](docs/HARDWARE.md): desktop/laptop and GPU profiles.
- [docs/QUICK-SETTINGS.md](docs/QUICK-SETTINGS.md): panel controls and cheatsheet.
- [docs/QUICKSHELL-COMPETITIVE-ANALYSIS.md](docs/QUICKSHELL-COMPETITIVE-ANALYSIS.md):
  competitive benchmark and roadmap against leading Hyprland + Quickshell shells.
- [docs/RECOVERY.md](docs/RECOVERY.md): rollback and component recovery.

Notable changes are tracked in [CHANGELOG.md](CHANGELOG.md); see
[docs/TEMPLATE.md](docs/TEMPLATE.md#versioning-and-updates) for how a
customized fork pulls those changes in. Licensing lives in [LICENSE](LICENSE).

## Test before use

Run the deterministic non-session gate from the repo root:

```bash
./tests/run.sh
```

It checks Bash syntax, ShellCheck when available, JSON/JSONC parsing, executable
bits, Markdown links, a few focused smoke tests, and benchmark metadata. Use
`./tests/run.sh --require-shellcheck` when ShellCheck should be enforced instead
of treated as optional.

For a deeper local validation, run:

```bash
./scripts/03-test-config.sh
```

That script adds config presence checks, optional Hyprland config parsing when
supported, and an isolated nested-session test when run from another Wayland
session.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for the test gate, the
edit-source-then-render rule generated files follow, and how to add an
accent preset, keybinding, or screenshot.
