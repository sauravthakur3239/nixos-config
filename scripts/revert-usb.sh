#!/usr/bin/env bash
# Reverts /dev/sda back to its exact original 2-partition layout:
#   sda1: 93.1 GiB exFAT (SanDiskPub)
#   sda2: 21.4 GiB LUKS  (WorkspaceVault) — NEVER modified or formatted
set -euo pipefail

DISK="/dev/sda"
EXPECTED_S2_START="195313664"
EXPECTED_S2_SIZE="44939776"

say() { printf '\n\033[1;34m==>\033[0m \033[1m%s\033[0m\n' "$*"; }
die() { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

if [ "$(id -u)" -ne 0 ]; then
  die "Please run as root: sudo bash $0"
fi

[ -b "$DISK" ] || die "${DISK} not found."
[ -b /dev/sda2 ] || die "/dev/sda2 (WorkspaceVault) not found."

s2_start="$(cat /sys/block/sda/sda2/start)"
s2_size="$(cat /sys/block/sda/sda2/size)"
s2_fstype="$(lsblk -dno FSTYPE /dev/sda2 | tr -d '[:space:]')"

[ "$s2_start" = "$EXPECTED_S2_START" ] || die "sda2 start mismatch (${s2_start} != ${EXPECTED_S2_START}). Aborting."
[ "$s2_size" = "$EXPECTED_S2_SIZE" ] || die "sda2 size mismatch (${s2_size} != ${EXPECTED_S2_SIZE}). Aborting."
[ "$s2_fstype" = "crypto_LUKS" ] || die "sda2 fstype mismatch ('${s2_fstype}' != crypto_LUKS). Aborting."

echo "Current layout of ${DISK}:"
lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINT "$DISK"
cat <<'EOF'

------------------------------------------------------------
REVERT SUMMARY (/dev/sda)
  RESTORE : sda1 -> full 93.1 GiB exFAT (SanDiskPub) [reformatted]
  DELETE  : sda3 (NixOS ISO) & sda4 (NIXOS_EFI)
  KEEP    : sda2 -> exact WorkspaceVault LUKS (start=195313664, size=44939776)
------------------------------------------------------------
EOF
read -r -p "Type YES (all caps) to revert ${DISK}: " confirm
[ "$confirm" = "YES" ] || { echo "Aborted. No changes were made."; exit 0; }

say "Unmounting sda1, sda3, sda4 and cleanly closing WorkspaceVault mapper (if open)"
for p in /dev/sda1 /dev/sda3 /dev/sda4; do
  if [ -b "$p" ]; then
    umount "$p" 2>/dev/null || true
  fi
done

if lsblk -nlo NAME,TYPE /dev/sda2 | awk '$2=="crypt"{found=1} END{exit !found}'; then
  while IFS= read -r mname; do
    [ -n "$mname" ] || continue
    echo "  Unmounting & closing /dev/mapper/${mname}..."
    umount "/dev/mapper/${mname}" 2>/dev/null || die "Could not unmount /dev/mapper/${mname}. Close open files/terminals inside WorkspaceVault and retry."
    cryptsetup close "$mname" || die "Could not close /dev/mapper/${mname}."
  done < <(lsblk -nlo NAME,TYPE /dev/sda2 | awk '$2=="crypt"{print $1}')
fi

say "Restoring exact original MBR partition table (sda2 untouched)"
sfdisk --no-reread "$DISK" <<'EOF'
label: dos
label-id: 0x2019e8e4
unit: sectors

/dev/sda1 : start=        2048, size=   195311616, type=7
/dev/sda2 : start=   195313664, size=    44939776, type=83
EOF

if command -v partprobe >/dev/null 2>&1; then
  partprobe "$DISK" || true
fi
udevadm settle || true
sleep 2

say "Formatting /dev/sda1 as exFAT (LABEL=SanDiskPub)"
mkfs.exfat -F -L SanDiskPub /dev/sda1
sync

say "Final verification"
lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINT "$DISK"

new_s2_fstype="$(lsblk -dno FSTYPE /dev/sda2 | tr -d '[:space:]')"
[ "$new_s2_fstype" = "crypto_LUKS" ] || die "Unexpected sda2 fstype after revert: '${new_s2_fstype}'"

echo ""
echo "Done! /dev/sda is back to its original layout and WorkspaceVault (sda2) is untouched."
