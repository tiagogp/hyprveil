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

### Fixed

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

### Added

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
