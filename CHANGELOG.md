# Changelog

All notable changes to Hyprveil are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and once tagged
releases begin, version numbers follow [Semantic Versioning](https://semver.org/).

Until the first tagged release, everything lives under `[Unreleased]`. See
[docs/TEMPLATE.md](docs/TEMPLATE.md#versioning-and-updates) for how forks and
clones pull these changes in.

## [Unreleased]

### Security

- `scripts/04-install-fedora-theming.sh` pins the papirus-folders and
  pokemon-colorscripts installers to reviewed commits instead of fetching
  whatever their default branch currently is, and verifies papirus-folders
  against a checksum before it runs with `sudo`.

### Changed

- Menus, panels and settings pages form out of dots, with larger titles and more room;
  the login shows the living veil too.
- Four living veils in the wallpaper picker, also behind the lock and resting screens.
- Titles use Funnel Display and the interface text JetBrains Mono.
- In VMware the shell draws with Mesa on the processor, so every effect shows.
- New installs start with strong blur, 80% opacity and the dither at 45%.
- The focused window has a full-strength 2px border and more solid glass (90%
  against 80% in the terminal), and other windows step back slightly.
- Dialogs, panels, lists and settings bring their content in sequence, buttons
  spring back, and dock icons rise to the pointer.
- The lock goes out of focus from the desktop and back into it; the login enters and
  leaves in steps. The password field reacts to keys, mistakes and success.
- Selected items on the bar and dock are solid, without the ragged 1px ring.
- The login screen scales itself on dense panels.

- The boot animation is new: the mark behind a veil of light, in a four-second loop.
  The login screen carries it to the end, with almost no black screen in between. It
  needs `plymouth-plugin-script`.
- The lock and the login move like it: nothing starts or stops abruptly, and everything
  in the password field crosses over.
- The terminal prompt shows the user name.
- Dock icons are reordered by simply dragging them; the long press still works.

### Added

- `hyprveil apps`: optional apps, Brave in Firefox's place, and the driver for the
  detected graphics card.
- The dock's apps are read into memory after login, so their first launch is quicker.

### Fixed

- Installing, updating or rolling back from inside the running session could stop
  half-way and leave no `hypr` folder; each folder is now exchanged in one step.
- Running `install.sh` again keeps the saved displays, keyboard and idle timers.
- A new install starts with the keyboard layout Fedora already uses, in the desktop and
  in the login, instead of `us`.
- `hyprveil login --install` stopped without a message when setup had never run.
- The launcher lists an app before a settings page that only matches by keyword.
- Brave, VS Code and others no longer ask for the keyring password two minutes after
  login: the session now claims the keyring that the login unlocked.
- The calendar icon on the bar lines up with the date.
- The desktop portal starts again: `session-target.sh` reaches
  `graphical-session.target`, which file pickers and screen sharing depend on.
- GTK 4 apps open on VMware, whose virtual card closed them on the spot.
- Kitty no longer reports that `glass.conf` was included twice.
- The Settings icon in the dock and launcher opens Hyprveil's Settings; GNOME's
  never runs outside GNOME.
- The quick panel no longer resizes its window while animating, which made the
  sound page shake, and a volume drag follows the hand.
- The login falls back when its screen dies right after appearing, and starts
  without the virtual card on VMware.
- Suspend locks the session in virtual machines, which never wake up again.
- Glass opacity can be chosen in Settings or with `glass.sh opacity 50-100`.
- The boot theme installs on a stock Fedora Workstation: it accepts the initrd
  line written by tuned and keeps the drivers of the image it replaces.
- The lock helper waits for a slow shell instead of opening hyprlock over it.
- Covers, thumbnails and photos are visible without graphics acceleration.
- Protected Wi-Fi networks can be joined from the panel. Fedora's Quickshell
  build has no way to send a password, so that button never worked there.
- Text is drawn with `Text.CurveRendering`, and the qt5ct/qt6ct font no longer
  pins the Regular file, which made every bolder weight a smeared Regular. The
  workspace number sits beside the icon at a readable size, without the 1px ring.
- Desktops without a backlight no longer show the Caps Lock LED as brightness.
- Setup and the Settings window keep hand-written lines in `local.conf`.
- Volume, brightness and recording keys show their on-screen display again:
  `qs ipc call osd show` was parsed as a qs subcommand and refused silently.
- X11 windows are no longer stretched, and so blurred, on scaled monitors.

- The lock IPC waits for the compositor's secure acknowledgement instead of
  reporting success immediately after requesting the lock.
- The QML runtime smoke test preserves the Wayland socket when isolating state;
  its `--require-runtime` mode fails on missing prerequisites.

- Popup surfaces now honor the preferred monitor, with a focus/first-output
  fallback when a connector is absent. The launcher and calendar align with
  the output center; short control-center panels scroll below a fixed header.
- Rapid preference changes queue their writes instead of dropping a choice
  while the previous settings process is still running.

- `config/hypr/scripts/lib/render-lib.sh`'s `write_if_changed()` no longer
  reports success when the write itself fails (e.g. permission denied, disk
  full); it now aborts the render loudly instead of silently leaving a
  consumer stale.
- `config/hypr/appearance.conf` no longer sets the inert `dim_strength`
  (it had no effect without `dim_inactive = true`).

### Changed

- Corners are tighter everywhere (4, 7, 10 and 14 by role) and nested shapes
  follow their parent's curve. Buttons, fields and menus share one height. The
  rules are in `docs/DESIGN-SYSTEM.md`.
- The shell prompt is two joined lines: directory and git above, `$` below.
- The wallpaper window previews the choice on a small desktop or lock screen before
  applying it, and works from the arrow keys.
- The shortcuts window has sections, searches keys and actions, and shows an action
  with several shortcuts as one row.
- Fixed a black wallpaper with the swaybg backend.
- The terminal font is JetBrains Mono.
- Cards and controls are translucent veils that take the wallpaper's hue, instead
  of fixed grays.
- The terminal, bar, dock, dialogs, panels, notifications and OSD share one darker
  glass over live blur. Critical notifications stay more solid.
- The dither is now a Bayer 4x4 pattern with visible square cells and few tones.
- Every dialog and panel now closes with an animation instead of vanishing, can
  be reversed midway, and starts its entrance on the window's first drawn frame.
  Notifications slide in, out and up to fill gaps; the dock opens a gap for a new
  app and its icon hops while the app loads; selections glide between options.
- Windows, layers and workspaces settle more slowly on the same fast-start curve.
  Reduced motion still removes all of it.
- The launcher's field stays put while results change, a resting pointer no
  longer steals its selection, and the overview takes arrow keys.
- Notifications name their app and show its icon, and wait while the pointer is
  on them. The calendar is in Portuguese; dock tiles have labels.

### Added

- Optional login screen in the style of the lock (`./hyprveil login`), with a text
  fallback and a restore command.
- The bar shows no network icon on a working cable, and warns when any link has no
  internet.
- Resting screen before the lock, with its timer under Ajustes > Energia.
- User corner in the bar: photo, uptime, power, battery, load per core,
  temperature, disk and music in one panel. The photo is chosen in Ajustes > Sobre.
- Music controls in the bar, and app menus drawn by the shell, with submenus.
- Blur strength under Settings > Aparência > Vidro, with the dither off, at its
  default or custom: strength, dot size, and a separate dot size for the bar and
  dock. The lock, resting and login screens follow it.
- Notifications have their own menu under the bell, with unread marks, and can be
  marked read or deleted one by one or all at once. Deleted ones stay deleted.
- An animated boot, shutdown and restart screen: the mark in dots, moving like
  cloth (`sudo ./hyprveil boot --install`).
- Text rendering is configured at install, update and login, in one place for
  fontconfig, GTK, X11, Flatpak and FreeType: grayscale with fuller stems by
  default, or RGB subpixels, under Settings > Aparência > Texto.
- Settings window (`SUPER+I`) with search and pages for network, Bluetooth,
  sound, displays, keyboard and mouse, appearance, bar and dock, notifications,
  power, and about.
- Bluetooth pairing inside the shell: compare a code, type a code, or enter a PIN.
- Hidden Wi-Fi networks, connection details, and clear reasons for a failed join.
- Display resolution, scale, rotation and position with an automatic 15 s revert.
- The remaining shell text is in Portuguese, including shortcuts and lock screen.

- Optional native Plymouth Ateliê theme with a Hyprveil mark/wordmark and tiny
  breathing loop; native disk-password prompts and offline-update progress.
- Explicit `hyprveil boot` preview/install/status/restore commands and a separate
  full-installer opt-in. Conventional Fedora GRUB+BLS preflight, verified
  initramfs/config backups, staged image validation, atomic replacement and
  failure recovery keep this outside ordinary user-config deployment.
- Boot transaction fault injection and deterministic theme asset tests; a
  Fedora 43/44 Xvfb CI job exercises the real native plugin separately from
  hardware/VM acceptance.

- Native NetworkManager Wi-Fi controls and BlueZ adapter/device management,
  bounded discovery, error feedback and on-demand advanced editors. Bluetooth
  PIN pairing uses the current Blueman manager's authentication agent.
- Super/Super+Space search with bounded Rofi fallback, one brief session-entry
  signature, and independent desktop/session-lock wallpaper choices.
- Parallel service behavior tests in a real Qt engine with mocked backends,
  plus isolated connectivity readiness and launcher fallback tests.

- Ateliê graphite glass, Geist UI typography, compact terminal padding and
  softer 220ms modal motion. Inner cards avoid separate shadow textures.
- A persistent Preferences → Barra → Estilo choice between continuous and
  three-island bars, with a geometrically centered clock and click-through gaps.
- Settings regression coverage for additive defaults, partial patches,
  invalid bar layouts and concurrent writers.

- The Quickshell top bar is now three responsive glass islands with a stable
  centered date/clock, progressive detail reduction at 1600px and 1280px,
  click-through gaps, anchored tooltips/media/tray popups, and contextual
  Quick Settings routes for network, Bluetooth, audio, and notifications.
- `xdg-desktop-portal-gtk` is now a required dependency and installed in
  `scripts/01-install-fedora-core.sh`'s core stage — without it, GTK file-picker
  dialogs have no portal backend to render through.
- `hyprveil setup`'s idle timers now default to a shorter lock/dpms/suspend
  cadence (300/480/900s) when a battery is detected, instead of always using
  the desktop defaults (600/900/1800s). Any saved or explicitly-passed value
  still takes priority.
- `config/hypr/profiles/form-factor/laptop.conf` documents lid-close
  behavior: systemd-logind and hypridle already handle the common case, with
  an opt-in compositor-level bind for clamshell/docked setups.
- `CODE_OF_CONDUCT.md` and `.github/PULL_REQUEST_TEMPLATE.md`.
