# Ateliê boot before login

Hyprveil includes an optional Plymouth theme for conventional Fedora 43/44 with
GRUB, BLS entries and a separate initramfs. This is the explicit system-level
exception to the desktop template's normal user-config scope. It starts after
the kernel enters the initramfs, before the login screen. It does not replace the
firmware/vendor screen, the GRUB menu or the login greeter.

The Hyprveil mark stands behind a veil of light: it enters once, then two soft waves
cross it in a seamless four-second loop for as long as the boot takes. It also plays
on shutdown and restart. The pictures come from three videos, converted by
`assets/plymouth/import-animation.py`; `generate-assets.py` draws the password field
and icons. The boot carries 147 pictures of 452×440: about 4.8 MB in the initramfs
and up to 95 MB of memory, released when the desktop starts. Each one is read when it
is first needed, so the boot does not wait for them. The mark always takes a
fifth of the screen height.

Plymouth can only start once the graphics driver is up, and it ends before the login
screen exists. The optional [login screen](LOGIN.md) therefore keeps its last picture
up and ends the animation itself, once per boot: the mark comes apart over the
wallpaper.

## Install and preview

The Full install flow offers **Hyprveil boot animation** as a separate opt-in.
It defaults to no and is not enabled by the general automatic-yes mode. The
selected component installs Fedora packages and invokes the privileged helper.
The ordinary desktop installation, updates and rollback do not alter the boot.

For an existing installation:

```bash
sudo dnf install plymouth plymouth-plugin-script dracut grubby fontconfig dejavu-sans-fonts dejavu-sans-mono-fonts
sudo ./hyprveil boot --preview
sudo ./hyprveil boot --install
sudo ./hyprveil boot --status
```

The default `./hyprveil boot` action is a read-only preflight. Apply requires an
explicit `--install` and root. The helper does not install packages, run sudo,
restart services or reboot. It clears the privileged environment and accepts no
alternate filesystem/root or command override. Tests source the transaction
library separately, with paths and fake commands in temporary directories.

The preflight requires the running kernel to be the GRUB default, a matching
conventional BLS entry, readable kernel modules/config/image, writable `/boot`,
space for the temporary image and recovery copies, and Fedora's existing `rhgb`
argument. A machine with no graphical boot needs that enabled separately; the
helper never changes kernel arguments. Atomic/OSTree/bootc, UKI and systemd-boot
are rejected. It also refuses symlinked managed paths and a conflicting pending
or active transaction.

## How the transaction works

Only `/boot/initramfs-<running-kernel>.img` is replaced. Other kernel images,
rescue entries, GRUB configuration, Secure Boot settings, encryption configuration
and PAM are preserved. The helper:

1. Takes an exclusive lock and copies the original initramfs, Plymouth config
   and any prior Hyprveil theme into a root-owned private snapshot. It verifies
   the copies with checksums before changing the theme selection.
2. Installs the theme and selects it using `plymouth-set-default-theme`, without
   that tool's implicit `-R` rebuild.
3. Builds a temporary image on the same `/boot` filesystem with an explicit
   output/kernel, `--no-uefi`, `--gzip` and `--add plymouth`. It also disables
   ukify when that dracut version provides the option. Machine dracut config
   continues to supply its existing drivers and encryption modules.
4. Checks the archive can be read, preserves every original dracut module and
   kernel-driver archive path, checks native plugin/theme assets, prompt fonts/label plugin and the init
   entry, then syncs and atomically renames the image with preserved permissions
   and SELinux context when SELinux is active.
5. Retains the recovery snapshot and marks the transaction active. A repeated
   install with the same kernel/assets does not rebuild it.

A failing setter, generator, validation or handled signal triggers restoration
from the verified snapshot. A full disk, I/O failure, abrupt power loss or
SIGKILL can prevent automatic cleanup; a persistent `pending` marker makes the
next install refuse to proceed. The restore command can recover that pending
transaction. Backups and staging reduce risk; archive checks cannot prove a
machine will boot.

## Restore and recovery

```bash
sudo ./hyprveil boot --restore
```

This restores the exact saved image/config/theme without running dracut. It
verifies backup checksums before writing and retains the snapshot afterwards.
It requires the GRUB default to still refer to the snapshot kernel. Do not delete
`/var/lib/hyprveil/boot` until the restored boot has been checked.

Kernel updates normally incorporate the selected theme in newly generated
initramfs images. A snapshot only covers the kernel named in it. If the default
kernel changed, automatic exact restore refuses rather than overwriting an
unrelated image. Return the saved kernel to the GRUB default using Fedora's
kernel management tools before using exact restore, or use the recovery path
below. It is not necessary to restore the theme before ordinary kernel updates.

If a graphical boot hides useful output, press Esc to switch to Plymouth's
normal text view. If the selected kernel does not start, use an unchanged older
kernel/rescue entry from GRUB. From that environment, inspect:

```bash
sudo cat /var/lib/hyprveil/boot/pending
sudo cat /var/lib/hyprveil/boot/active
sudo ls /var/lib/hyprveil/boot/snapshots
```

A snapshot contains `kernel`, `previous-theme`, `initramfs.img`, an optional
`plymouthd.conf`, optional previous `theme/`, and `checksums.sha256`.
`previous-theme` is descriptive; restore uses the saved configuration bytes.
If no installed kernel boots, use Fedora live/rescue media, unlock and mount the
original root and `/boot`, and verify the snapshot checksums before recovery.
Copy the saved image back to the **snapshot kernel's** initramfs path using a
temporary file in `/boot` followed by rename; restore the saved Plymouth config
(or remove it only if that snapshot had no original config). Restore any prior
theme directory as well. Preserve ownership, permissions and SELinux labels.
The mount layout and encrypted-device names are machine-specific; do not paste a
live-media mount command from a different machine.

User-config `hyprveil rollback` and uninstall deliberately do not modify system
boot. Restore the boot theme separately when removing the customization.

## Native prompts and validation boundary

The theme uses Plymouth's packaged `script` plugin, because the stock `two-step` one
cannot loop for longer than two seconds. `hyprveil-atelie.script` therefore draws the
password and question field, the Caps Lock hint, messages and the progress of offline
updates. Plymouth still reads the keys and hands the passphrase to the system; the
script only learns how many characters were typed. Esc shows the text console.

The non-session gate runs `tests/boot-theme-smoke.sh` and
`tests/plymouth-theme-smoke.py`: isolated failure injection, successful
install/restore, idempotence, competing transactions, corrupt backups, kernel
mismatch, missing modules/drivers/assets, and deterministic PNG/config checks.
These are mocked filesystem/generator tests, not a booted Fedora VM.

The `plymouth-native` CI matrix prepares disposable Fedora 43/44 containers,
loads the actual native plugin under Xvfb and exercises a message/password
prompt/quit. It requires the X11 renderer and rejects text fallback as a pass.
This job does not invoke dracut or write a real host boot image. It must be run on
Linux; adding the job does not mean it has already passed in a macOS checkout.

Before enabling the theme on a daily-use machine, validate in a Fedora VM with a
snapshot and console access: plain boot, a LUKS-encrypted root (wrong/correct
passphrase, keyboard layout and Esc), low-resolution/HiDPI display, kernel
update, install interruption and restore/reboot. Then validate the target GPU's
DRM handoff and measure boot time. macOS mock tests cannot establish these.

## Upstream references

- [Fedora Plymouth packages](https://packages.fedoraproject.org/pkgs/plymouth/):
  script plugin, its native label dependencies and Fedora package files.
- [Plymouth 24.004.60 release source](https://www.freedesktop.org/software/plymouth/releases/plymouth-24.004.60.tar.xz):
  `src/plugins/splash/script/`,
  `src/main.c` and `docs/development.txt` define the configuration and test API.
- [dracut command reference](https://dracut-ng.github.io/dracut/man/dracut.8.html):
  explicit output/kernel, disabled UEFI generation and compression options.
