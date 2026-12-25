# Optional apps and graphics driver

```bash
./hyprveil apps --preview   # what would be offered on this machine
./hyprveil apps             # choose and install
```

Full install offers the same step, off unless you say yes. Every item can be
unticked, and one that fails does not stop the others.

| Item | Where it comes from |
| --- | --- |
| Brave | Brave's own RPM repository |
| VS Code | Microsoft's own RPM repository |
| Spotify, Discord, OBS Studio | Flathub |
| Graphics driver | RPM Fusion, picked from the detected card |

- **Brave as default** makes it open links and `SUPER+W`, and pins it to the dock.
- **Remove Firefox** only runs once Brave is installed, shows DNF's own list and asks
  again. It never auto-removes other packages. The profile stays in `~/.mozilla`.
- To change the set, edit `scripts/data/personal-apps.tsv`.

## Graphics driver

| Card | What is installed |
| --- | --- |
| NVIDIA GTX 16, RTX and newer | `akmod-nvidia` |
| NVIDIA GTX 750, 900 and 10 series | `akmod-nvidia-580xx` |
| NVIDIA GTX 600 and 700 series | `akmod-nvidia-470xx` |
| Older NVIDIA | nothing; Fedora's own driver stays |
| AMD | the driver is already in Fedora; adds the missing video formats |
| Intel | `intel-media-driver` |

With Secure Boot on, the NVIDIA driver loads only after its key is accepted; the
installer prints the two commands and what to expect at the next boot. To go back,
remove the packages in the table (`sudo dnf remove 'akmod-nvidia*' 'xorg-x11-drv-nvidia*'`).
