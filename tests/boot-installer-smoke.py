#!/usr/bin/env python3
"""Boot transaction failure injection. Not an emulated machine or real initramfs.

The production CLI never accepts a filesystem override. These tests source its
transaction library and configure paths under TemporaryDirectory explicitly.
External service commands are executable mocks; none can address the host boot.
"""
from pathlib import Path
import os
import subprocess
import tempfile
import textwrap
import json
import stat
import time
import signal
import shutil

REPO = Path(__file__).resolve().parent.parent
LIBRARY = REPO / "scripts/lib/boot-theme.sh"
KERNEL = "6.1.hyprveil-test"
CHECKS = []

MOCK = r'''#!/usr/bin/env python3
from pathlib import Path
import os, sys, json, signal, time
name = Path(sys.argv[0]).name
args = sys.argv[1:]
root = Path(os.environ["MOCK_BOOT_ROOT"])
with (root / "calls.jsonl").open("a") as log:
    log.write(json.dumps([name, args]) + "\n")
if name == "uname":
    print("Linux" if "-s" in args else os.environ["MOCK_KERNEL"])
elif name == "rpm":
    if "-ql" in args:
        print("/usr/lib64/plymouth/label-freetype.so" if "plymouth-plugin-label" in args else "/usr/lib64/plymouth/two-step.so")
        sys.exit(0)
    missing = os.environ.get("MOCK_MISSING_PACKAGE", "")
    sys.exit(1 if missing and missing in args else 0)
elif name == "fc-match":
    print("" if os.environ.get("MOCK_NO_FONT") else "/usr/share/fonts/Test.ttf", end="")
elif name == "bootctl":
    sys.exit(1)
elif name == "grubby":
    print("/boot/vmlinuz-" + ("other-kernel" if os.environ.get("MOCK_DIFFERENT_DEFAULT") else os.environ["MOCK_KERNEL"]))
elif name == "findmnt":
    print("ro" if os.environ.get("MOCK_READ_ONLY") else "rw,relatime")
elif name == "df":
    available = 0 if os.environ.get("MOCK_NO_SPACE") else 999999999
    if os.environ.get("MOCK_SPACE_DURING_BUILD") and (root / "dracut.started").exists():
        available = 0
    print("Filesystem 1024-blocks Used Available Capacity Mounted on")
    print("testfs 1999999999 1 %s 1%% /" % available)
elif name == "plymouth-set-default-theme":
    config = root / "etc/plymouth/plymouthd.conf"
    if not args:
        theme = next((line.partition("=")[2].strip() for line in config.read_text().splitlines() if line.startswith("Theme=")), "spinner")
        print(theme)
    elif args == ["--list"] or args == ["-l"]:
        print("spinner\nhyprveil-atelie")
    else:
        if "-R" in args or "--rebuild-initrd" in args:
            raise SystemExit("UNSAFE implicit rebuild requested")
        config.parent.mkdir(parents=True, exist_ok=True)
        config.write_text("[Daemon]\nTheme=" + args[-1] + "\n")
        if os.environ.get("MOCK_SETTER_FAIL"):
            sys.exit(1)
elif name == "dracut":
    if "--help" in args:
        print("--no-uefi --no-ukify --gzip --kver --force")
        sys.exit(0)
    if "--list-modules" in args:
        print("systemd\nplymouth\ncrypt\nkernel-modules\nrootfs-block\n")
        sys.exit(0)
    # The last two positional arguments are output and kernel in our contract.
    output = Path(args[-2])
    if not str(output).startswith(str(root) + "/"):
        raise SystemExit("UNSAFE host output: " + str(output))
    output.write_bytes(b"" if os.environ.get("MOCK_EMPTY_BUILD") else b"BUILT_INITRAMFS\n")
    (root / "dracut.started").write_text(str(os.getpid()))
    if os.environ.get("MOCK_DRACUT_WAIT"):
        for _ in range(100):
            if (root / "dracut.release").exists():
                break
            time.sleep(.05)
    if os.environ.get("MOCK_DRACUT_HANG"):
        # Terminate the controlling Bash while the foreground build is alive.
        os.kill(os.getppid(), signal.SIGTERM)
        time.sleep(.1)
    if os.environ.get("MOCK_EXTERNAL_IMAGE_CHANGE"):
        (root / ("boot/initramfs-" + os.environ["MOCK_KERNEL"] + ".img")).write_bytes(b"EXTERNAL_UPDATE\n")
    if os.environ.get("MOCK_DRACUT_FAIL") or os.environ.get("MOCK_SPACE_DURING_BUILD"):
        sys.exit(7)
elif name == "lsinitrd":
    if os.environ.get("MOCK_INVALID_IMAGE"):
        sys.exit(1)
    if "-m" in args:
        modules = "systemd\nplymouth\ncrypt\nkernel-modules\nrootfs-block\n"
        image = Path(args[-1])
        if os.environ.get("MOCK_DROP_CRYPT") and image.is_file() and image.read_bytes().startswith(b"BUILT_"):
            modules = modules.replace("crypt\n", "")
        print(modules)
    else:
        if os.environ.get("MOCK_INVALID_BUILT") and Path(args[-1]).read_bytes().startswith(b"BUILT_"):
            sys.exit(2)
        image_is_built = Path(args[-1]).read_bytes().startswith(b"BUILT_")
        if not (image_is_built and os.environ.get("MOCK_DROP_FONT")): print("usr/share/fonts/Test.ttf")
        if not (image_is_built and os.environ.get("MOCK_DROP_LABEL")): print("usr/lib64/plymouth/label-freetype.so")
        if not (image_is_built and os.environ.get("MOCK_DROP_DRIVER")):
            print("usr/lib/modules/%s/kernel/drivers/test.ko.xz" % os.environ["MOCK_KERNEL"])
        for asset in (Path(os.environ["MOCK_BOOT_REPO"]) / "assets/plymouth/hyprveil-atelie").glob("*.png"):
            if not (image_is_built and os.environ.get("MOCK_DROP_ASSET") and asset.name == "throbber-0059.png"):
                print("usr/share/plymouth/themes/hyprveil-atelie/" + asset.name)
        print("usr/lib/modules/%s/kernel\nusr/lib64/plymouth/two-step.so\nusr/share/plymouth/themes/hyprveil-atelie/hyprveil-atelie.plymouth\nusr/share/plymouth/themes/hyprveil-atelie/watermark.png\nusr/share/plymouth/themes/hyprveil-atelie/entry.png\nusr/share/plymouth/themes/hyprveil-atelie/lock.png\nusr/share/plymouth/themes/hyprveil-atelie/bullet.png\nusr/share/plymouth/themes/hyprveil-atelie/throbber-0000.png\netc/crypttab\nusr/lib/systemd/systemd\nusr/lib/systemd/system/initrd.target\ninit\n" % os.environ["MOCK_KERNEL"])
elif name in ("restorecon", "sync"):
    pass
else:
    raise SystemExit("Unexpected mock executable " + name)
'''


def need(value, message):
    if not value:
        raise AssertionError(message)


def snapshot(root):
    result = {}
    for location in ["boot", "etc/plymouth", "usr/share/plymouth/themes"]:
        path = root / location
        if not path.exists():
            continue
        for item in sorted(path.rglob("*")):
            if item.is_symlink():
                result[str(item.relative_to(root))] = ("link", os.readlink(item))
            elif item.is_file():
                result[str(item.relative_to(root))] = (stat.S_IMODE(item.stat().st_mode), item.read_bytes())
    return result


class Fixture:
    def __enter__(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="hyprveil-boot-test-")
        self.root = Path(self.tmp.name)
        for folder in ["etc/plymouth", "boot/grub2", "boot/loader/entries", "usr/lib/modules/" + KERNEL, "usr/share/plymouth/themes/spinner", "proc", "run/lock", "bin", "var/lib", "usr/lib64/plymouth", "usr/share/fonts"]:
            (self.root / folder).mkdir(parents=True, exist_ok=True)
        (self.root / "usr/lib64/plymouth/two-step.so").write_bytes(b"PLUGIN")
        (self.root / "usr/lib64/plymouth/label-freetype.so").write_bytes(b"LABEL")
        (self.root / "usr/share/fonts/Test.ttf").write_bytes(b"FONT")
        (self.root / "etc/os-release").write_text('ID=fedora\nVERSION_ID=44\nNAME="Fedora Linux"\n')
        (self.root / "proc/cmdline").write_text("root=UUID=untouched rhgb quiet\n")
        (self.root / "etc/plymouth/plymouthd.conf").write_text("# original comment\n[Daemon]\nTheme=spinner\nShowDelay=2\n")
        (self.root / "boot/grub2/grub.cfg").write_text("# untouched grub\n")
        (self.root / ("boot/config-" + KERNEL)).write_text("CONFIG_RD_GZIP=y\n")
        (self.root / ("boot/vmlinuz-" + KERNEL)).write_bytes(b"ORIGINAL_KERNEL\n")
        image = self.root / ("boot/initramfs-" + KERNEL + ".img")
        image.write_bytes(b"ORIGINAL_INITRAMFS\n")
        image.chmod(0o640)
        (self.root / "boot/loader/entries/test.conf").write_text("title Test\nversion " + KERNEL + "\nlinux /vmlinuz-" + KERNEL + "\ninitrd /initramfs-" + KERNEL + ".img $tuned_initrd\noptions root=UUID=untouched rhgb quiet\n")
        (self.root / "usr/share/plymouth/themes/spinner/spinner.plymouth").write_text("[Plymouth Theme]\nModuleName=two-step\n")
        for command in ["uname", "rpm", "fc-match", "bootctl", "grubby", "findmnt", "df", "plymouth-set-default-theme", "dracut", "lsinitrd", "restorecon", "sync"]:
            path = self.root / "bin" / command
            path.write_text(MOCK)
            path.chmod(0o755)
        self.env = dict(os.environ, PATH=str(self.root / "bin") + os.pathsep + os.environ["PATH"], MOCK_BOOT_ROOT=str(self.root), MOCK_KERNEL=KERNEL, MOCK_BOOT_REPO=str(REPO))
        self.before = snapshot(self.root)
        return self

    def __exit__(self, *exc):
        self.tmp.cleanup()

    def run(self, action="boot_install", extra=None):
        env = dict(self.env)
        env.update(extra or {})
        code = 'set -euo pipefail\nsource "$1"\nboot_configure "$2" "$3"\n' + action + '\n'
        return subprocess.run(["bash", "-c", code, "test", str(LIBRARY), str(self.root), str(REPO)], env=env, capture_output=True, text=True, timeout=15)

    def unchanged(self, label):
        need(snapshot(self.root) == self.before, label + ": boot/config/theme changed")

    def calls(self):
        path = self.root / "calls.jsonl"
        return [json.loads(line) for line in path.read_text().splitlines()] if path.exists() else []


def case(label, function):
    function()
    CHECKS.append(label)
    print("OK:", label)


def preview():
    with Fixture() as f:
        result = f.run("boot_preview")
        need(result.returncode == 0, result.stderr + result.stdout)
        f.unchanged("preview")
        need(not any(name in ("dracut", "plymouth-set-default-theme") and args and args != ["--help"] for name, args in f.calls()), "preview invoked a mutating command")


def reject(label, mutate=None, extra=None):
    with Fixture() as f:
        if mutate:
            mutate(f.root)
        baseline = snapshot(f.root)
        result = f.run(extra=extra)
        need(result.returncode != 0, label + ": unexpectedly accepted\n" + result.stdout)
        need(snapshot(f.root) == baseline, label + ": preflight wrote boot/config/theme")
        need(not any(name == "dracut" and "--list-modules" not in args and args != ["--help"] for name, args in f.calls()), label + ": reached dracut build")


def fail_rollback(label, variable):
    with Fixture() as f:
        result = f.run(extra={variable: "1"})
        need(result.returncode != 0, label + ": reported success")
        f.unchanged(label)


def installed_roundtrip():
    with Fixture() as f:
        result = f.run()
        need(result.returncode == 0, result.stderr + result.stdout)
        state = f.root / "var/lib/hyprveil/boot"
        need((state / "active").is_file() and not (state / "pending").exists(), "missing committed state")
        image = f.root / ("boot/initramfs-" + KERNEL + ".img")
        need(image.read_bytes() == b"BUILT_INITRAMFS\n" and stat.S_IMODE(image.stat().st_mode) == 0o640, "image or permissions incorrect")
        builds = [args for name,args in f.calls() if name == "dracut" and "--force" in args]
        need(len(builds) == 1 and "test " in builds[0] and builds[0][builds[0].index("test ") - 1] == "--add-drivers", "drivers of the previous image were not requested: %r" % builds)
        calls = len([1 for name,args in f.calls() if name == "dracut" and "--help" not in args])
        result = f.run()
        need(result.returncode == 0 and "no rebuild" in result.stdout, "rerun not idempotent: " + result.stderr)
        need(len([1 for name,args in f.calls() if name == "dracut" and "--help" not in args]) == calls, "rerun rebuilt")
        result = f.run("boot_restore")
        need(result.returncode == 0, result.stderr + result.stdout)
        f.unchanged("install/restore")
        need(not (state / "active").exists() and not (state / "pending").exists(), "restore left active state")


def corrupt_snapshot():
    with Fixture() as f:
        need(f.run().returncode == 0, "install failed")
        state = f.root / "var/lib/hyprveil/boot"
        name = (state / "active").read_text().strip()
        (state / "snapshots" / name / "initramfs.img").write_bytes(b"CORRUPTED")
        baseline = snapshot(f.root)
        result = f.run("boot_restore")
        need(result.returncode != 0 and snapshot(f.root) == baseline, "corrupt snapshot changed boot")


def changed_default_restore():
    with Fixture() as f:
        need(f.run().returncode == 0, "install failed")
        baseline = snapshot(f.root)
        result = f.run("boot_restore", {"MOCK_DIFFERENT_DEFAULT":"1"})
        need(result.returncode != 0 and snapshot(f.root) == baseline, "restore rewrote unexpected default kernel")


def concurrent():
    with Fixture() as f:
        code = 'set -euo pipefail; source "$1"; boot_configure "$2" "$3"; boot_install'
        env = dict(f.env, MOCK_DRACUT_WAIT="1")
        process = subprocess.Popen(["bash", "-c", code, "test", str(LIBRARY), str(f.root), str(REPO)], env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        try:
            for _ in range(100):
                if (f.root / "dracut.started").exists(): break
                time.sleep(.05)
            need((f.root / "dracut.started").exists(), "build did not start")
            result = f.run()
            need(result.returncode != 0 and "Another Hyprveil" in result.stderr, "concurrent install not refused")
            (f.root / "dracut.release").touch()
            out, err = process.communicate(timeout=10)
            need(process.returncode == 0, out + err)
        finally:
            if process.poll() is None:
                process.kill(); process.communicate()


def hard_interruption():
    with Fixture() as f:
        code = 'set -euo pipefail; source "$1"; boot_configure "$2" "$3"; boot_install'
        process = subprocess.Popen(["bash", "-c", code, "test", str(LIBRARY), str(f.root), str(REPO)], env=dict(f.env, MOCK_DRACUT_WAIT="1"), stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, start_new_session=True)
        try:
            for _ in range(100):
                if (f.root / "dracut.started").exists(): break
                time.sleep(.05)
            need((f.root / "dracut.started").exists(), "build did not start before hard interrupt")
            builder = int((f.root / "dracut.started").read_text())
            need(os.getsid(builder) == process.pid, "mock builder escaped test session")
            build_group = os.getpgid(builder)
            os.killpg(process.pid, signal.SIGKILL)
            # GNU timeout gives the builder its own process group. A hard
            # machine interruption terminates that group as well as the shell.
            if build_group != process.pid:
                try: os.killpg(build_group, signal.SIGKILL)
                except ProcessLookupError: pass
            process.communicate(timeout=5)
            need((f.root / "var/lib/hyprveil/boot/pending").is_file(), "hard interrupt lost recovery marker")
            result = f.run()
            need(result.returncode != 0 and "interrupted transaction" in result.stderr, "pending state allowed another install")
            result = f.run("boot_restore")
            need(result.returncode == 0, "hard-interrupt restore failed: " + result.stderr)
            f.unchanged("hard-interrupt restore")
        finally:
            if process.poll() is None:
                os.killpg(process.pid, signal.SIGKILL); process.communicate()


def external_change():
    with Fixture() as f:
        result = f.run(extra={"MOCK_EXTERNAL_IMAGE_CHANGE":"1"})
        need(result.returncode != 0 and "Boot state changed" in result.stderr, "external update was overwritten")
        need((f.root / ("boot/initramfs-" + KERNEL + ".img")).read_bytes() == b"EXTERNAL_UPDATE\n", "rollback overwrote external image")
        need((f.root / "etc/plymouth/plymouthd.conf").read_bytes() == f.before["etc/plymouth/plymouthd.conf"][1], "configuration not restored")


def main():
    need(LIBRARY.is_file(), "missing production boot transaction library")
    case("read-only preview", preview)
    case("successful install, idempotent rerun and exact restore", installed_roundtrip)
    case("corrupted backup refused", corrupt_snapshot)
    case("changed default kernel refused on restore", changed_default_restore)
    case("concurrent operation refused", concurrent)
    case("hard-interrupt marker and explicit recovery", hard_interruption)
    case("external image change is preserved", external_change)
    case("reject non-Fedora", lambda: reject("distribution", lambda r: (r / "etc/os-release").write_text("ID=ubuntu\nVERSION_ID=24\n")))
    case("reject Atomic OSTree", lambda: reject("ostree", lambda r: (r / "run/ostree-booted").touch()))
    case("reject UKI", lambda: reject("uki", lambda r: ((r / "boot/efi/EFI/Linux").mkdir(parents=True), (r / "boot/efi/EFI/Linux/test.efi").write_bytes(b"EFI"))))
    case("reject missing theme plugin", lambda: reject("plugin", extra={"MOCK_MISSING_PACKAGE": "plymouth-plugin-two-step"}))
    case("reject missing system prompt fonts", lambda: reject("font", extra={"MOCK_NO_FONT":"1"}))
    case("rollback missing prompt label plugin", lambda: fail_rollback("prompt label", "MOCK_DROP_LABEL"))
    case("rollback missing prompt font", lambda: fail_rollback("prompt font", "MOCK_DROP_FONT"))
    case("reject insufficient disk space", lambda: reject("capacity", extra={"MOCK_NO_SPACE": "1"}))
    case("reject read-only boot", lambda: reject("read-only", extra={"MOCK_READ_ONLY": "1"}))
    case("reject non-default running kernel", lambda: reject("kernel mismatch", extra={"MOCK_DIFFERENT_DEFAULT": "1"}))
    case("reject disabled Plymouth", lambda: reject("disabled splash", lambda r: (r / "proc/cmdline").write_text("rhgb quiet plymouth.enable=0\n")))
    case("reject command-line theme override", lambda: reject("theme override", lambda r: (r / "proc/cmdline").write_text("rhgb quiet plymouth.splash=other\n")))
    case("reject missing initramfs", lambda: reject("missing image", lambda r: (r / ("boot/initramfs-" + KERNEL + ".img")).unlink()))
    case("rollback partial dracut output", lambda: fail_rollback("partial build", "MOCK_DRACUT_FAIL"))
    case("rollback empty successful dracut output", lambda: fail_rollback("empty image", "MOCK_EMPTY_BUILD"))
    case("rollback missing crypt module", lambda: fail_rollback("crypt preservation", "MOCK_DROP_CRYPT"))
    case("reject unreadable original archive", lambda: fail_rollback("old archive", "MOCK_INVALID_IMAGE"))
    case("rollback rejected built archive", lambda: fail_rollback("new archive", "MOCK_INVALID_BUILT"))
    case("rollback lost kernel driver", lambda: fail_rollback("driver preservation", "MOCK_DROP_DRIVER"))
    case("rollback incomplete animation assets", lambda: fail_rollback("asset preservation", "MOCK_DROP_ASSET"))
    case("restore config if disk fills during failed build", lambda: fail_rollback("capacity during build", "MOCK_SPACE_DURING_BUILD"))
    case("rollback setter partial mutation", lambda: fail_rollback("setter", "MOCK_SETTER_FAIL"))
    case("rollback interrupted build", lambda: fail_rollback("signal", "MOCK_DRACUT_HANG"))
    print(json.dumps({"checks": len(CHECKS), "result": "passed", "scope": "mocked transaction library; no real VM, boot, LUKS or SELinux validation"}, indent=2))


if __name__ == "__main__":
    main()
