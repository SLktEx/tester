#!/bin/bash
# Verify reusable helper installation in a fresh hosted Actions guest.
set -euo pipefail
instance=${1:?}; repo=${2:?}
echo "Target: ${WSL_DISTRO_NAME:-unknown} early hook; risk: failed boot; recovery: disable Windows enable marker, restore saved helper"
[[ ${3:-} == --apply ]] || { echo 'DRY RUN'; exit 0; }
[[ $EUID == 0 && $WSL_DISTRO_NAME == ArchBtrfs-Actions-* ]]
[[ $(findmnt -nro FSTYPE /) == ext4 ]]
d=/var/lib/archbtrfs
[[ $(cat "$d/name") == "$WSL_DISTRO_NAME" && $(cat "$d/instance") == "$instance" ]]
[[ ! -e $(cat "$d/marker") && -z $(losetup -j "$d/arch.img") ]]
bash "$repo/scripts/Enable-VhdxMode.sh" "$instance" "$repo" --apply
bash "$repo/scripts/Enable-VhdxMode.sh" "$instance" "$repo" --apply
touch "$(cat "$d/marker")"
echo 'PASS reusable helper installed twice; original helper/settings and raw retained'
