# Optional login screen

Replaces the distribution's login (GDM on Fedora Workstation) with one that
looks like the Hyprveil lock: the wallpaper blurred, a clock, the user's photo and
one password field. It is opt-in, because it changes how the computer starts.

```bash
sudo dnf install greetd greetd-selinux
./hyprveil login                  # read-only preview
sudo ./hyprveil login --install   # takes effect at the next boot
sudo ./hyprveil login --restore   # the previous login comes back
```

## How it works

`greetd` authenticates through PAM and starts a bare Hyprland containing only
`greeter.qml`. Everything it runs is copied to root-owned paths
(`/usr/share/hyprveil-login`, `/usr/libexec/hyprveil-login`); no code is read from a
home folder.

The desktop shares only its looks: `login-sync.sh` copies the wallpaper, accent,
owner name and photo to `/var/lib/hyprveil-login`, which the installing user owns
and other users can read. Colors are validated before use.

The login offers the installed Wayland sessions, remembers the last user
and session, and asks twice before restarting or powering off.

## If it does not start

The wrapper tries the graphics card, then software rendering, then opens a text
login. From there, `sudo ./hyprveil login --restore` brings the old one back;
`Ctrl+Alt+F3` also opens a text console. Messages are in
`journalctl -b -t hyprveil-login`.

After `./hyprveil update`, run `--install` again to update the login too. Restore
before removing the `greetd` package or uninstalling Hyprveil.
