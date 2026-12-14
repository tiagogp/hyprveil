# Connectivity and session acceptance

The non-session gate (`tests/run.sh --require-shellcheck`) checks shell helpers,
settings, failure paths and mock-backed service behavior. Install
`PySide6-Essentials` to run the Qt tests; CI requires them through
`HYPRVEIL_REQUIRE_QT_TESTS=1`. These tests instantiate production service QML in
Qt with fake NetworkManager/BlueZ models. They do not validate radio hardware,
BlueZ authentication, PAM, compositor blur or GPU cost.

## Real Fedora session

Use a disposable account/session for the initial acceptance run. Keep a terminal
and a recovery session available while testing lock behavior.

1. Run `doctor.sh --json`; compare reported adapters and service availability
   with the actual machine. With no adapter, expect an explanatory empty state.
2. Run `tests/qml-load-smoke.sh --require-runtime` inside a disposable Wayland
   test session with the supported Quickshell modules. A skipped runtime test
   is not a pass. Inspect logs for binding errors as well as load failures.
3. On Wi-Fi, exercise saved, open and new personal networks; reject a wrong
   password and retry. Cancel an in-flight request, close/reopen the panel,
   switch adapters and remove a USB adapter. Check hidden and enterprise
   profiles through the editor. Ensure names containing quotes or markup are
   shown literally and no password appears in process arguments or logs.
4. On Bluetooth, exercise scan/start/stop/expiry, multi-adapter selection,
   paired reconnect/disconnect, unpaired authentication through Blueman,
   rejected PIN and forgetting. Keep another discovery client running and
   ensure closing Hyprveil does not stop its discovery. Check unavailable
   battery vs a valid 0% reading.
5. Verify Super and Super+Space open/close search; stop the shell and verify
   Rofi recovery. Test long app names and narrow/mixed-scale outputs.
6. Pick distinct desktop and lock images, including spaces, `#` and `?` in
   filenames. Test deleted-image fallback, following the desktop and persistence
   after a shell restart. Verify wrong-password feedback and successful PAM
   unlock. Confirm every display locks, hotplug while locked, idle lock and
   pre-suspend lock. A mock secure acknowledgement cannot establish this.
7. Start a new compositor session and verify the short introduction appears
   once, permits pointer input, stays silent on hot reload, and respects reduced
   motion. This tests session entry, not Plymouth or the login greeter.
8. Measure idle CPU and compositor frame times before/after on the same
   hardware, wallpaper and monitor setup. Keep the panel closed, then exercise
   it. Discovery/scanning must stop when owned by the closed panel; no recurring
   subprocesses should remain idle. GPU/blur performance needs the real driver.

Record Fedora, Hyprland, Quickshell, Qt, GPU/driver, scaling and adapter models
with the result. Do not mark hardware acceptance complete using mock results.
