#!/bin/bash
# Install the native-tested early helper while activation is disabled.
# Windows owns disk attachment and the activation marker.
set -euo pipefail
instance=${1:?}; repo=${2:?}
echo "Target: ${WSL_DISTRO_NAME:-unknown} early VHDX helper; risk: boot root change; rollback: disabled marker and retained helper/settings backup"
[[ ${3:-} == --apply ]] || { echo 'DRY RUN'; exit 0; }
[[ $EUID == 0 && ${WSL_DISTRO_NAME:-} =~ ^ArchBtrfs-[A-Za-z0-9-]+$ ]]
[[ $instance =~ ^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$ ]]
[[ $(findmnt -nro FSTYPE /) == ext4 ]]
d=/var/lib/archbtrfs
[[ -d $d && ! -L $d && $(cat "$d/name") == "$WSL_DISTRO_NAME" && $(cat "$d/instance") == "$instance" ]]
[[ ! -e $(cat "$d/marker") && -z $(losetup -j "$d/arch.img") ]]
exec 9>"$d/setup.lock"; flock -n 9
backup=$d/vhdx-support-backup
if [[ -e $d/vhdx-mode ]]; then
    [[ -d $backup && ! -L $backup && -f $backup/complete ]]
    (cd "$backup"; sha256sum -c SHA256SUMS)
    cmp "$repo/scripts/mount.archbtrfs" /usr/sbin/mount.archbtrfs
    cmp "$repo/scripts/mount.archbtrfs-vhdx" "$d/mount.archbtrfs-vhdx"
    cmp "$repo/scripts/Find-ArchVhdxDevice.sh" "$d/Find-ArchVhdxDevice.sh"
    echo 'PASS existing verified VHDX support; activation remains disabled'
    exit 0
fi
[[ ! -L $d/vhdx-mode ]]
if [[ ! -e $backup ]]; then
    [[ ! -L $backup && -f /usr/sbin/mount.archbtrfs && ! -L /usr/sbin/mount.archbtrfs ]]
    mkdir -m 700 "$backup"
    cp -a /usr/sbin/mount.archbtrfs "$backup/helper"
    cp -a /etc/fstab /etc/wsl.conf "$backup/"
    (cd "$backup"; sha256sum helper fstab wsl.conf > SHA256SUMS)
    sync
    touch "$backup/complete"
else
    # Resume only a fully captured backup; never overwrite partial evidence.
    [[ -d $backup && ! -L $backup && -f $backup/complete ]]
    (cd "$backup"; sha256sum -c SHA256SUMS)
    cmp -s /usr/sbin/mount.archbtrfs "$backup/helper" || cmp /usr/sbin/mount.archbtrfs "$repo/scripts/mount.archbtrfs"
fi
stage=$(mktemp -d "$d/vhdx-install.XXXXXX")
install -m 700 "$repo/scripts/Find-ArchVhdxDevice.sh" "$stage/Find-ArchVhdxDevice.sh"
install -m 700 "$repo/scripts/mount.archbtrfs-vhdx" "$stage/mount.archbtrfs-vhdx"
install -m 755 "$repo/scripts/mount.archbtrfs" "$stage/dispatcher"
mv -T "$stage/Find-ArchVhdxDevice.sh" "$d/Find-ArchVhdxDevice.sh"
mv -T "$stage/mount.archbtrfs-vhdx" "$d/mount.archbtrfs-vhdx"
mv -T "$stage/dispatcher" /usr/sbin/mount.archbtrfs
rmdir "$stage"
sync
(set -C; printf 'vhdx\n' > "$d/vhdx-mode")
sync
echo 'PASS VHDX support installed; original helper/settings retained; activation remains disabled'
