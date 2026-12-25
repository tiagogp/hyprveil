#!/usr/bin/env bash
# Plymouth transaction functions. The entrypoint fixes ROOT=/; tests source this
# file and configure a temporary fixture instead of exposing a production bypass.
# Both sides of each chained guard must succeed; failure paths intentionally
# handle a false result from either command.
# shellcheck disable=SC2015

boot_configure() {
    BOOT_ROOT=${1%/}
    BOOT_REPO=$2
    BOOT_NAME=hyprveil-atelie
    BOOT_SOURCE="$BOOT_REPO/assets/plymouth/$BOOT_NAME"
    BOOT_THEME="$BOOT_ROOT/usr/share/plymouth/themes/$BOOT_NAME"
    BOOT_CONF="$BOOT_ROOT/etc/plymouth/plymouthd.conf"
    BOOT_STATE="$BOOT_ROOT/var/lib/hyprveil/boot"
    BOOT_SNAPSHOT=
    BOOT_STAGED=
    BOOT_CHILD=
    BOOT_MUTATING=0
    BOOT_IMAGE_COMMITTED=0
    BOOT_FONT_FILES=()
}
boot_fail() { printf 'Boot: %s\n' "$*" >&2; return 1; }
boot_have() { command -v "$1" >/dev/null 2>&1; }
boot_regular() { [ -f "$1" ] && [ ! -L "$1" ]; }
boot_safe_path() {
    local path=$1
    while [ -n "$path" ] && [ "$path" != / ] && [ "$path" != "$BOOT_ROOT" ]; do
        [ ! -L "$path" ] || { boot_fail "Refusing symlink: $path"; return 1; }
        path=${path%/*}
    done
}
boot_kernel() { [[ "$1" =~ ^[a-zA-Z0-9][a-zA-Z0-9._+-]*$ ]]; }
boot_read_os() {
    awk -F= -v key="$1" '$1 == key { gsub(/^"|"$/, "", $2); print $2; exit }' "$BOOT_ROOT/etc/os-release"
}
boot_current_theme() {
    plymouth-set-default-theme
}
boot_modules() {
    lsinitrd -m "$1" | awk '/^[a-zA-Z0-9_-]+$/ {print}' | LC_ALL=C sort -u
}
boot_source_digest() {
    (cd "$BOOT_SOURCE" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum) | sha256sum | awk '{print $1}'
}
boot_preflight() {
    local command version default_kernel entry found=0 opts plugin help font font_path
    [ "$(uname -s)" = Linux ] || { boot_fail 'Only a conventional Fedora Linux installation is supported.'; return 1; }
    [ -r "$BOOT_ROOT/etc/os-release" ] && [ "$(boot_read_os ID)" = fedora ] \
        || { boot_fail 'Only Fedora is supported.'; return 1; }
    version=$(boot_read_os VERSION_ID)
    case "$version" in 43|44) ;; *) boot_fail "Fedora $version is outside the project-tested 43/44 releases."; return 1 ;; esac
    for marker in /run/ostree-booted /ostree /run/bootc /usr/lib/bootc /sysroot/ostree; do
        [ ! -e "$BOOT_ROOT$marker" ] || { boot_fail 'Atomic/OSTree/bootc systems are not supported by this installer.'; return 1; }
    done
    for command in plymouth-set-default-theme dracut lsinitrd grubby rpm flock sha256sum stat df findmnt cp mv sync timeout fc-match; do
        boot_have "$command" || { boot_fail "Missing $command. Install: sudo dnf install plymouth plymouth-plugin-script dracut grubby util-linux coreutils fontconfig dejavu-sans-fonts dejavu-sans-mono-fonts"; return 1; }
    done
    rpm -q plymouth plymouth-plugin-script plymouth-plugin-label dracut grubby >/dev/null 2>&1 \
        || { boot_fail 'Missing packages. Run: sudo dnf install plymouth plymouth-plugin-script dracut grubby fontconfig dejavu-sans-fonts dejavu-sans-mono-fonts'; return 1; }
    if boot_have bootctl && bootctl is-installed >/dev/null 2>&1; then
        boot_fail 'systemd-boot is not supported; this installer requires the Fedora GRUB/BLS layout.'; return 1
    fi
    for entry in "$BOOT_ROOT"/boot/EFI/Linux/*.efi "$BOOT_ROOT"/boot/efi/EFI/Linux/*.efi; do
        [ ! -e "$entry" ] || { boot_fail 'UKI images detected; refusing to change a unified-kernel boot layout.'; return 1; }
    done
    if [ -r "$BOOT_ROOT/etc/kernel/install.conf" ] && grep -Eq '^[[:space:]]*layout[[:space:]]*=[[:space:]]*uki' "$BOOT_ROOT/etc/kernel/install.conf"; then
        boot_fail 'UKI kernel-install layout is not supported.'; return 1
    fi
    [ -f "$BOOT_ROOT/boot/grub2/grub.cfg" ] || { boot_fail 'Fedora GRUB configuration was not found.'; return 1; }
    grep -Eq '(^|[[:space:]])rhgb([[:space:]]|$)' "$BOOT_ROOT/proc/cmdline" \
        || { boot_fail 'The current kernel has no rhgb argument. Enable Fedora graphical boot separately; no kernel arguments were changed.'; return 1; }
    if grep -Eq '(^|[[:space:]])(plymouth\.enable=0|rd\.plymouth=0|plymouth\.splash=[^[:space:]]+)([[:space:]]|$)' "$BOOT_ROOT/proc/cmdline"; then
        boot_fail 'Kernel arguments disable Plymouth or override its theme. Resolve that separately; no arguments were changed.'; return 1
    fi
    # Fedora keeps the entries private, and grubby answers nonsense without them.
    [ -r "$BOOT_ROOT/boot/loader/entries" ] \
        || { boot_fail 'Reading the boot entries needs root. Run: sudo ./hyprveil boot --preview'; return 1; }
    BOOT_KERNEL=$(uname -r)
    boot_kernel "$BOOT_KERNEL" || { boot_fail 'Unrecognized running kernel version.'; return 1; }
    default_kernel=$(grubby --default-kernel) || return 1
    [ "$default_kernel" = "/boot/vmlinuz-$BOOT_KERNEL" ] \
        || { boot_fail 'The running kernel is not the GRUB default. Reboot into the default kernel before installing the theme.'; return 1; }
    BOOT_IMAGE="$BOOT_ROOT/boot/initramfs-$BOOT_KERNEL.img"
    for entry in "$BOOT_IMAGE" "$BOOT_ROOT/boot/vmlinuz-$BOOT_KERNEL" "$BOOT_ROOT/boot/config-$BOOT_KERNEL"; do
        boot_safe_path "$entry" && boot_regular "$entry" && [ -s "$entry" ] \
            || { boot_fail "Required regular boot file is absent: $entry"; return 1; }
    done
    [ -d "$BOOT_ROOT/usr/lib/modules/$BOOT_KERNEL" ] || { boot_fail 'The running kernel modules are absent.'; return 1; }
    grep -Fx 'CONFIG_RD_GZIP=y' "$BOOT_ROOT/boot/config-$BOOT_KERNEL" >/dev/null \
        || { boot_fail 'Kernel gzip initramfs support could not be confirmed.'; return 1; }
    # Fedora Workstation ends the initrd line with the variable tuned fills in.
    for entry in "$BOOT_ROOT"/boot/loader/entries/*.conf; do
        [ -f "$entry" ] || continue
        if grep -Eq '^[[:space:]]*efi[[:space:]]' "$entry"; then
            boot_fail 'An EFI/UKI BLS entry was found; refusing this layout.'; return 1
        fi
        if grep -Fx "linux /vmlinuz-$BOOT_KERNEL" "$entry" >/dev/null \
            && grep -Fx -e "initrd /initramfs-$BOOT_KERNEL.img" \
                -e "initrd /initramfs-$BOOT_KERNEL.img \$tuned_initrd" "$entry" >/dev/null; then found=1; fi
    done
    [ "$found" = 1 ] || { boot_fail 'No conventional BLS entry matches the running kernel and initramfs.'; return 1; }
    opts=$(findmnt -n -o OPTIONS --target "$BOOT_ROOT/boot") || return 1
    [[ ",$opts," != *,ro,* ]] || { boot_fail '/boot is read-only.'; return 1; }
    plugin=$(rpm -ql plymouth-plugin-script | awk '/\/script\.so$/ {print; exit}')
    [ -n "$plugin" ] && [ -r "$BOOT_ROOT$plugin" ] \
        || { boot_fail 'The packaged Plymouth script plugin is absent.'; return 1; }
    plugin=$(rpm -ql plymouth-plugin-label | awk '/\/label-(pango|freetype)\.so$/ {print; exit}')
    [ -n "$plugin" ] && [ -r "$BOOT_ROOT$plugin" ] \
        || { boot_fail 'The native Plymouth text label plugin is absent.'; return 1; }
    BOOT_FONT_FILES=()
    for font in 'Sans 11' 'Sans 14' 'Monospace 10'; do
        font_path=$(fc-match -f '%{file}' "$font") || return 1
        [[ "$font_path" = /* ]] && [[ "$font_path" != *$'\n'* ]] \
            && [ -s "$BOOT_ROOT$font_path" ] \
            || { boot_fail "No readable system font for $font. Install fontconfig dejavu-sans-fonts dejavu-sans-mono-fonts."; return 1; }
        BOOT_FONT_FILES+=("$font_path")
    done
    [ -d "$BOOT_SOURCE" ] && boot_regular "$BOOT_SOURCE/$BOOT_NAME.plymouth" \
        || { boot_fail "Theme assets are missing: $BOOT_SOURCE"; return 1; }
    [ -z "$(find "$BOOT_SOURCE" -type l -print -quit)" ] \
        || { boot_fail 'Theme assets contain a symlink.'; return 1; }
    grep -Fx 'ModuleName=script' "$BOOT_SOURCE/$BOOT_NAME.plymouth" >/dev/null \
        && grep -Fx "ImageDir=/usr/share/plymouth/themes/$BOOT_NAME" "$BOOT_SOURCE/$BOOT_NAME.plymouth" >/dev/null \
        && boot_regular "$BOOT_SOURCE/$BOOT_NAME.script" \
        || { boot_fail 'Theme plugin or image directory does not match the expected native theme.'; return 1; }
    [ ! -e "$BOOT_THEME" ] || [ -d "$BOOT_THEME" ] \
        || { boot_fail 'The existing Hyprveil theme path is not a directory.'; return 1; }
    boot_safe_path "$BOOT_THEME" && boot_safe_path "$BOOT_CONF" && boot_safe_path "$BOOT_STATE" || return 1
    [ ! -e "$BOOT_CONF" ] || boot_regular "$BOOT_CONF" \
        || { boot_fail 'The Plymouth configuration is not a regular file.'; return 1; }
    help=$(dracut --help) || return 1
    [[ "$help" == *--no-uefi* ]] || { boot_fail 'dracut cannot explicitly disable UEFI image generation.'; return 1; }
    BOOT_NO_UKIFY=0
    [[ "$help" != *--no-ukify* ]] || BOOT_NO_UKIFY=1
    BOOT_PREVIOUS=$(boot_current_theme) || return 1
    [[ "$BOOT_PREVIOUS" =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]*$ ]] \
        && [ -f "$BOOT_ROOT/usr/share/plymouth/themes/$BOOT_PREVIOUS/$BOOT_PREVIOUS.plymouth" ] \
        || { boot_fail 'The current Plymouth theme cannot be identified and restored safely.'; return 1; }
}
boot_space() {
    local path=$1 needed=$2 available
    available=$(df -Pk "$path" | awk 'NR == 2 {print $4}')
    [[ "$available" =~ ^[0-9]+$ ]] && [ "$available" -gt "$needed" ] \
        || { boot_fail "Insufficient free space at $path (need more than $needed KiB)."; return 1; }
}
boot_preview() {
    boot_preflight || return 1
    printf 'Read-only plan: Plymouth %s -> %s\nKernel: %s\nImage: %s\n' "$BOOT_PREVIOUS" "$BOOT_NAME" "$BOOT_KERNEL" "$BOOT_IMAGE"
    printf 'Only this default/running kernel is rebuilt. Other kernels and rescue images stay untouched.\n'
    printf 'A verified snapshot and restore instructions will be stored under %s.\n' "$BOOT_STATE"
    printf 'No packages, kernel arguments, bootloader, disk encryption or login authentication are changed.\n'
    printf 'Apply: sudo ./hyprveil boot --install\nRestore: sudo ./hyprveil boot --restore\n'
}
boot_secure_dir() {
    local dir=$1 owner mode
    boot_safe_path "$dir" || return 1
    if [ -e "$dir" ]; then
        [ -d "$dir" ] || return 1
        owner=$(stat -c %u "$dir") || return 1
        mode=$(stat -c %a "$dir") || return 1
        [ "$owner" -eq "$EUID" ] && (( (8#$mode & 0022) == 0 )) \
            || { boot_fail "Unsafe owner or writable permissions: $dir"; return 1; }
    else
        mkdir -m 700 "$dir" || return 1
    fi
}
boot_lock() {
    local path="$BOOT_ROOT/run/hyprveil-boot/operation.lock"
    boot_secure_dir "$BOOT_ROOT/run/hyprveil-boot" || return 1
    boot_safe_path "$path" || return 1
    [ ! -e "$path" ] || { boot_regular "$path" && [ "$(stat -c %u "$path")" -eq "$EUID" ]; } || return 1
    exec 13>"$path" || return 1
    flock -n 13 || { boot_fail 'Another Hyprveil boot operation is running.'; return 1; }
}
boot_marker() {
    local name=$1 value=$2
    printf '%s\n' "$value" > "$BOOT_STATE/.$name.new" \
        && mv -f "$BOOT_STATE/.$name.new" "$BOOT_STATE/$name" \
        && sync -f "$BOOT_STATE"
}
boot_snapshot() {
    local name
    name="$(date -u +%Y%m%dT%H%M%SZ)-$$"
    BOOT_SNAPSHOT="$BOOT_STATE/snapshots/$name"
    mkdir -m 700 "$BOOT_SNAPSHOT" || return 1
    BOOT_STAGED="$BOOT_ROOT/boot/.hyprveil-initramfs.$name"
    printf '%s\n' "${BOOT_STAGED##*/}" > "$BOOT_SNAPSHOT/staged-name"
    printf '%s\n' "$BOOT_KERNEL" > "$BOOT_SNAPSHOT/kernel"
    printf '%s\n' "$BOOT_PREVIOUS" > "$BOOT_SNAPSHOT/previous-theme"
    cp -a --reflink=never "$BOOT_IMAGE" "$BOOT_SNAPSHOT/initramfs.img" || return 1
    cmp -s "$BOOT_IMAGE" "$BOOT_SNAPSHOT/initramfs.img" || return 1
    if [ -f "$BOOT_CONF" ]; then cp -a --reflink=never "$BOOT_CONF" "$BOOT_SNAPSHOT/plymouthd.conf" || return 1; fi
    if [ -e "$BOOT_THEME" ]; then
        cp -a --reflink=never "$BOOT_THEME" "$BOOT_SNAPSHOT/theme" || return 1
    fi
    boot_modules "$BOOT_IMAGE" > "$BOOT_SNAPSHOT/modules.before" || return 1
    lsinitrd "$BOOT_IMAGE" > "$BOOT_SNAPSHOT/image.before" || return 1
    [ -s "$BOOT_SNAPSHOT/modules.before" ] || { boot_fail 'The previous initramfs module list is empty.'; return 1; }
    boot_source_digest > "$BOOT_SNAPSHOT/source.sha256" || return 1
    # The output file is expressly excluded from its own input list.
    # shellcheck disable=SC2094
    (cd "$BOOT_SNAPSHOT" && find . -type f ! -name checksums.sha256 -print0 | LC_ALL=C sort -z | xargs -0 sha256sum > checksums.sha256) || return 1
    (cd "$BOOT_SNAPSHOT" && sha256sum -c checksums.sha256 >/dev/null) || return 1
    sync -f "$BOOT_SNAPSHOT" || return 1
    boot_marker pending "$name"
}
boot_check_snapshot() {
    local snapshot=$1 kernel
    [ -d "$snapshot" ] && boot_secure_dir "$snapshot" \
        || { boot_fail 'Snapshot permissions are unsafe.'; return 1; }
    boot_regular "$snapshot/checksums.sha256" && boot_regular "$snapshot/initramfs.img" && boot_regular "$snapshot/kernel" || return 1
    (cd "$snapshot" && sha256sum -c checksums.sha256 >/dev/null) \
        || { boot_fail 'Snapshot checksum verification failed; nothing was restored.'; return 1; }
    kernel=$(cat "$snapshot/kernel")
    boot_kernel "$kernel" || return 1
}
boot_restore_snapshot() {
    local snapshot=$1 restore_image=${2:-1} kernel image temp staged_name
    boot_check_snapshot "$snapshot" || return 1
    kernel=$(cat "$snapshot/kernel")
    image="$BOOT_ROOT/boot/initramfs-$kernel.img"
    if [ -f "$snapshot/staged-name" ]; then
        staged_name=$(cat "$snapshot/staged-name")
        [[ "$staged_name" =~ ^\.hyprveil-initramfs\.[0-9TZ-]+$ ]] || return 1
        boot_safe_path "$BOOT_ROOT/boot/$staged_name" || return 1
        rm -f "$BOOT_ROOT/boot/$staged_name" || return 1
    fi
    boot_safe_path "$image" && boot_safe_path "$BOOT_CONF" && boot_safe_path "$BOOT_THEME" || return 1
    if [ "$restore_image" = 0 ]; then
        : # A failed staged build never changed the original image.
    elif cmp -s "$snapshot/initramfs.img" "$image"; then
        chmod --reference="$snapshot/initramfs.img" "$image" \
            && chown --reference="$snapshot/initramfs.img" "$image" || return 1
    else
        boot_space "$BOOT_ROOT/boot" "$(( $(stat -c %s "$snapshot/initramfs.img") / 1024 + 32768 ))" || return 1
    temp=$(mktemp "$BOOT_ROOT/boot/.hyprveil-restore.XXXXXX") || return 1
    if ! cp --preserve=all --reflink=never "$snapshot/initramfs.img" "$temp" \
        || ! cmp -s "$snapshot/initramfs.img" "$temp" \
        || ! sync -f "$temp" || ! mv -f "$temp" "$image"; then
        rm -f "$temp"; return 1
    fi
    fi
    if [ -f "$snapshot/plymouthd.conf" ]; then
        temp=$(mktemp "$BOOT_ROOT/etc/plymouth/.hyprveil-restore.XXXXXX") || return 1
        cp --preserve=all --reflink=never "$snapshot/plymouthd.conf" "$temp" \
            && mv -f "$temp" "$BOOT_CONF" || { rm -f "$temp"; return 1; }
    else
        rm -f "$BOOT_CONF" || return 1
    fi
    if [ -d "$snapshot/theme" ]; then
        temp=$(mktemp -d "$BOOT_ROOT/usr/share/plymouth/themes/.hyprveil-restore.XXXXXX") || return 1
        cp -a --reflink=never "$snapshot/theme/." "$temp/" || return 1
        rm -rf "$BOOT_THEME" && mv "$temp" "$BOOT_THEME" || return 1
    else
        rm -rf "$BOOT_THEME" || return 1
    fi
    sync -f "$BOOT_ROOT/boot" && sync -f "$BOOT_STATE" || return 1
    printf 'Restored exact configuration and initramfs snapshot for %s. No rebuild or reboot was performed.\n' "$kernel"
}
boot_rollback() {
    local status=$1
    trap - EXIT INT TERM HUP
    if [ -n "$BOOT_CHILD" ]; then kill -TERM "$BOOT_CHILD" 2>/dev/null || true; wait "$BOOT_CHILD" 2>/dev/null || true; fi
    # Release the temporary build before allocating space for restoration.
    [ -z "$BOOT_STAGED" ] || rm -f "$BOOT_STAGED"
    if [ "$BOOT_MUTATING" = 1 ]; then
        printf 'Boot operation failed; restoring the verified snapshot.\n' >&2
        if boot_restore_snapshot "$BOOT_SNAPSHOT" "$BOOT_IMAGE_COMMITTED"; then
            rm -f "$BOOT_STATE/pending"
            if [ "$(cat "$BOOT_STATE/active" 2>/dev/null)" = "${BOOT_SNAPSHOT##*/}" ]; then rm -f "$BOOT_STATE/active"; fi
        else
            printf 'Automatic restore failed. Preserve %s and run: sudo ./hyprveil boot --restore\n' "$BOOT_SNAPSHOT" >&2
        fi
    fi
    [ -z "$BOOT_STAGED" ] || rm -f "$BOOT_STAGED"
    exit "$status"
}
boot_validate_image() {
    local image=$1 snapshot=$2 module asset path
    [ -s "$image" ] || return 1
    boot_modules "$image" > "$snapshot/modules.after" || return 1
    grep -Fx plymouth "$snapshot/modules.after" >/dev/null || { boot_fail 'New initramfs has no Plymouth module.'; return 1; }
    while IFS= read -r module; do
        grep -Fx "$module" "$snapshot/modules.after" >/dev/null \
            || { boot_fail "New initramfs lost module $module."; return 1; }
    done < "$snapshot/modules.before"
    lsinitrd "$image" > "$snapshot/image.list" || return 1
    # Retain installed kernel drivers and crypto tools from the original
    # archive; module metadata alone cannot establish that they are present.
    while IFS= read -r path; do
        grep -F "$path" "$snapshot/image.list" >/dev/null \
            || { boot_fail "New initramfs lost required archive entry $path."; return 1; }
    done < <(awk '{print $NF}' "$snapshot/image.before" | sed 's|^/||' \
        | awk '/(^|\/)lib\/modules\/.*\.ko(\.(xz|zst|gz))?$/ || /(^|\/)(sbin|bin)\/(cryptsetup|systemd-cryptsetup)$/')
    for path in "$BOOT_SOURCE/$BOOT_NAME."{plymouth,script} "$BOOT_SOURCE/"*.png; do
        asset=${path##*/}
        grep -F "usr/share/plymouth/themes/$BOOT_NAME/$asset" "$snapshot/image.list" >/dev/null \
            || { boot_fail "New initramfs lacks Plymouth asset $asset."; return 1; }
    done
    grep -E '(^|[[:space:]])[^[:space:]]*/plymouth/script\.so([[:space:]]|$)' "$snapshot/image.list" >/dev/null \
        || { boot_fail 'New initramfs lacks the native script plugin.'; return 1; }
    grep -E '/plymouth/label-(pango|freetype)\.so([[:space:]]|$)' "$snapshot/image.list" >/dev/null \
        || { boot_fail 'New initramfs cannot render native prompt labels.'; return 1; }
    for path in "${BOOT_FONT_FILES[@]}"; do
        grep -F "${path#/}" "$snapshot/image.list" >/dev/null \
            || { boot_fail "New initramfs lacks prompt font $path."; return 1; }
    done
    grep -F "usr/share/plymouth/themes/$BOOT_NAME/$BOOT_NAME.plymouth" "$snapshot/image.list" >/dev/null \
        && grep -Eq '(^|[[:space:]/])init([[:space:]]|$)' "$snapshot/image.list" \
        || { boot_fail 'The new initramfs lacks its init entry or Hyprveil theme.'; return 1; }
}
boot_install() {
    local size name source_digest previous_active
    boot_preflight && boot_lock || return 1
    boot_secure_dir "$BOOT_ROOT/var/lib/hyprveil" \
        && boot_secure_dir "$BOOT_STATE" && boot_secure_dir "$BOOT_STATE/snapshots" || return 1
    [ ! -e "$BOOT_STATE/pending" ] || { boot_fail 'An interrupted transaction exists. Run --restore before trying again.'; return 1; }
    source_digest=$(boot_source_digest) || return 1
    if [ -f "$BOOT_STATE/active" ]; then
        previous_active=$(cat "$BOOT_STATE/active")
        if [[ "$previous_active" =~ ^[0-9TZ-]+$ ]] \
            && [ "$BOOT_PREVIOUS" = "$BOOT_NAME" ] \
            && [ "$(cat "$BOOT_STATE/snapshots/$previous_active/kernel" 2>/dev/null)" = "$BOOT_KERNEL" ] \
            && [ "$(cat "$BOOT_STATE/snapshots/$previous_active/source.sha256" 2>/dev/null)" = "$source_digest" ] \
            && diff -qr "$BOOT_SOURCE" "$BOOT_THEME" >/dev/null 2>&1; then
            printf 'Hyprveil boot theme is already installed for %s; no rebuild.\n' "$BOOT_KERNEL"; return 0
        fi
        boot_fail 'A Hyprveil boot snapshot is already active. Restore it before changing/reinstalling, including after a kernel update.'; return 1
    fi
    size=$(stat -c %s "$BOOT_IMAGE") || return 1
    boot_space "$BOOT_ROOT/boot" "$((size * 2 / 1024 + 131072))" \
        && boot_space "$BOOT_STATE" "$((size / 1024 + 65536))" || return 1
    boot_snapshot || return 1
    BOOT_MUTATING=1
    trap 'boot_rollback $?' EXIT
    trap 'boot_rollback 130' INT
    trap 'boot_rollback 143' TERM
    trap 'boot_rollback 129' HUP
    # Snapshot precedes every mutation, including a setter that writes then fails.
    mkdir -p "$BOOT_ROOT/usr/share/plymouth/themes" || return 1
    if [ -e "$BOOT_THEME" ]; then rm -rf "$BOOT_THEME" || return 1; fi
    cp -R "$BOOT_SOURCE" "$BOOT_THEME" || return 1
    find "$BOOT_THEME" -type d -exec chmod 755 {} + || return 1
    find "$BOOT_THEME" -type f -exec chmod 644 {} + || return 1
    chown -R "$(id -u):$(id -g)" "$BOOT_THEME" || return 1
    plymouth-set-default-theme "$BOOT_NAME" || return 1
    # The reserved name is recorded and checksummed before creation, so even
    # a hard interruption can reclaim its staging file during explicit restore.
    (umask 077; set -o noclobber; : > "$BOOT_STAGED") || return 1
    local -a dracut_args=(--force --no-uefi --gzip --add plymouth)
    [ "$BOOT_NO_UKIFY" = 0 ] || dracut_args+=(--no-ukify)
    # The image made by Fedora's installer carries drivers that a plain rebuild
    # leaves out. Ask for every one it had, so the new image loses none.
    local drivers
    drivers=$(awk '{print $NF}' "$BOOT_SNAPSHOT/image.before" \
        | sed -nE 's#^/?(usr/)?lib/modules/.*/([^/]+)\.ko(\.(xz|zst|gz))?$#\2#p' | sort -u | tr '\n' ' ') || return 1
    [ -z "$drivers" ] || dracut_args+=(--add-drivers "$drivers")
    # The entrypoint clears environment; preserve trusted machine dracut config
    # and drivers, but forbid UKI output and choose supported gzip explicitly.
    timeout --signal=TERM --kill-after=10 600 dracut "${dracut_args[@]}" "$BOOT_STAGED" "$BOOT_KERNEL" &
    BOOT_CHILD=$!
    wait "$BOOT_CHILD" || return 1
    BOOT_CHILD=
    boot_validate_image "$BOOT_STAGED" "$BOOT_SNAPSHOT" || return 1
    chmod --reference="$BOOT_IMAGE" "$BOOT_STAGED" && chown --reference="$BOOT_IMAGE" "$BOOT_STAGED" || return 1
    if [ -e "$BOOT_ROOT/sys/fs/selinux/enforce" ]; then chcon --reference="$BOOT_IMAGE" "$BOOT_STAGED" || return 1; fi
    [ "$(grubby --default-kernel)" = "/boot/vmlinuz-$BOOT_KERNEL" ] \
        && cmp -s "$BOOT_IMAGE" "$BOOT_SNAPSHOT/initramfs.img" \
        && [ "$(boot_current_theme)" = "$BOOT_NAME" ] \
        || { boot_fail 'Boot state changed during the build; refusing to overwrite another operation.'; return 1; }
    sync -f "$BOOT_STAGED" || return 1
    BOOT_IMAGE_COMMITTED=1
    mv -f "$BOOT_STAGED" "$BOOT_IMAGE" && sync -f "$BOOT_ROOT/boot" || return 1
    BOOT_STAGED=
    name=${BOOT_SNAPSHOT##*/}
    boot_marker active "$name" || return 1
    rm -f "$BOOT_STATE/pending" || return 1
    BOOT_MUTATING=0
    trap - EXIT INT TERM HUP
    printf 'Installed Hyprveil boot theme for %s. No reboot was performed.\nSnapshot: %s\n' "$BOOT_KERNEL" "$BOOT_SNAPSHOT"
    printf 'Snapshot covers this kernel. New kernel updates use the selected theme; see docs/BOOT.md for restore after a default-kernel change.\n'
}
boot_restore() {
    local name snapshot kernel default_kernel
    [ "$(uname -s)" = Linux ] && [ -r "$BOOT_ROOT/etc/os-release" ] && [ "$(boot_read_os ID)" = fedora ] \
        || { boot_fail 'Restore requires Fedora Linux.'; return 1; }
    boot_lock || return 1
    boot_secure_dir "$BOOT_ROOT/var/lib/hyprveil" && boot_secure_dir "$BOOT_STATE" || return 1
    if [ -f "$BOOT_STATE/pending" ]; then name=$(cat "$BOOT_STATE/pending")
    elif [ -f "$BOOT_STATE/active" ]; then name=$(cat "$BOOT_STATE/active")
    else boot_fail 'No active or interrupted snapshot to restore.'; return 1; fi
    [[ "$name" =~ ^[0-9TZ-]+$ ]] || return 1
    snapshot="$BOOT_STATE/snapshots/$name"
    boot_check_snapshot "$snapshot" || return 1
    kernel=$(cat "$snapshot/kernel")
    default_kernel=$(grubby --default-kernel) || return 1
    [ "$default_kernel" = "/boot/vmlinuz-$kernel" ] && [ -f "$BOOT_ROOT/boot/vmlinuz-$kernel" ] \
        || { boot_fail "Default/kernel layout changed after install. Snapshot is for $kernel; automatic restore refused. See docs/BOOT.md for recovery."; return 1; }
    boot_restore_snapshot "$snapshot" || return 1
    rm -f "$BOOT_STATE/pending" "$BOOT_STATE/active" || return 1
    boot_marker restored "$name"
}
boot_status() {
    local marker
    printf 'System boot theme: '
    if boot_have plymouth-set-default-theme; then boot_current_theme || true; else printf 'Plymouth unavailable\n'; fi
    for marker in active pending restored; do
        [ ! -f "$BOOT_STATE/$marker" ] || printf '%s snapshot: %s\n' "$marker" "$(cat "$BOOT_STATE/$marker")"
    done
    printf 'Snapshot directory: %s\n' "$BOOT_STATE"
}
