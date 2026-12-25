#!/usr/bin/env bash
# Safe, interactive, resumable NixOS live-ISO installer for ASUS TUF Gaming A16 (tuf-a16).
# Replaces ONLY the old Fedora/Bazzite partitions (nvme0n1p5-p7) with Btrfs NixOS (@, @home, @nix)
# while keeping Windows and the 100 MB EFI partition (nvme0n1p1-p4) completely untouched.
set -euo pipefail

DISK="/dev/nvme0n1"
EFI_PART="/dev/nvme0n1p1"
WIN_PART="/dev/nvme0n1p3"
NIX_PART="/dev/nvme0n1p5"
REPO_URL="https://github.com/sauravthakur3239/nixos-config.git"
FLAKE_HOST="tuf-a16"
TARGET_USER="gorilla"
TARGET_REPO="/mnt/home/${TARGET_USER}/nixos-config"

say() { printf '\n\033[1;34m==>\033[0m \033[1m%s\033[0m\n' "$*"; }
warn() { printf '\033[1;33mWARN:\033[0m %s\n' "$*"; }
die() { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

# 1. Require root
if [ "$(id -u)" -ne 0 ]; then
  die "Please run as root: sudo bash $0"
fi

# 2. Auto-bootstrap git & sgdisk (gptfdisk) on Minimal NixOS ISOs
if ! command -v git >/dev/null 2>&1 || ! command -v sgdisk >/dev/null 2>&1; then
  if command -v nix-shell >/dev/null 2>&1; then
    say "Installing temporary tools (git, gptfdisk) via nix-shell..."
    exec nix-shell -p git gptfdisk --run "exec bash $(printf '%q' "$0")"
  else
    die "Missing git or sgdisk, and nix-shell is not available."
  fi
fi

# 3. Verify target disk & Windows dual-boot layout before touching anything
say "Checking disk layout on ${DISK}"
[ -b "$DISK" ] || die "${DISK} not found."
[ -b "$EFI_PART" ] || die "${EFI_PART} (Windows EFI) not found."
[ -b "$WIN_PART" ] || die "${WIN_PART} (Windows C:) not found."

efi_fstype="$(lsblk -dno FSTYPE "$EFI_PART" | tr -d '[:space:]')"
win_fstype="$(lsblk -dno FSTYPE "$WIN_PART" | tr -d '[:space:]')"

[ "$efi_fstype" = "vfat" ] || die "Expected ${EFI_PART} to be vfat (Windows EFI), found '${efi_fstype:-empty}'."
case "$win_fstype" in
  ext4|btrfs|xfs|f2fs)
    die "Expected ${WIN_PART} to be Windows/BitLocker, found Linux filesystem '${win_fstype}'. Aborting."
    ;;
esac

root_src="$(findmnt -n -o SOURCE / 2>/dev/null || true)"
if [ "$root_src" = "$NIX_PART" ] || [[ "$root_src" == "${NIX_PART}"* ]]; then
  die "${NIX_PART} is currently mounted as /. Run this script from a NixOS live USB."
fi

lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINT "$DISK"

# 4. Detect resume vs fresh install
p5_fstype="$(lsblk -dno FSTYPE "$NIX_PART" 2>/dev/null | tr -d '[:space:]' || true)"
p5_label="$(lsblk -dno LABEL "$NIX_PART" 2>/dev/null | tr -d '[:space:]' || true)"
mode="fresh"

if [ -b "$NIX_PART" ] && [ "$p5_fstype" = "btrfs" ] && [ "$p5_label" = "nixos" ] \
   && [ ! -b /dev/nvme0n1p6 ] && [ ! -b /dev/nvme0n1p7 ]; then
  printf '\n'
  say "Existing NixOS Btrfs partition detected on ${NIX_PART} (LABEL=nixos)"
  read -r -p "Choose: [R]esume mount & nixos-install, [F]resh format & install, or [Q]uit? [R/f/q] " choice
  case "${choice:-R}" in
    r|R) mode="resume" ;;
    f|F) mode="fresh" ;;
    *) echo "Aborted."; exit 0 ;;
  esac
fi

if [ "$mode" = "fresh" ]; then
  cat <<EOF

------------------------------------------------------------
SAFETY SUMMARY (${DISK})
  KEEP UNTOUCHED : nvme0n1p1 (100M vfat Windows EFI — NEVER formatted)
                   nvme0n1p2 (16M MSR)
                   nvme0n1p3 (Windows C: / BitLocker)
                   nvme0n1p4 (Windows Recovery)
  WILL BE DELETED: nvme0n1p5 (and p6, p7 if present — old Fedora/Bazzite)
  WILL BE CREATED: single nvme0n1p5 (Btrfs LABEL=nixos: @, @home, @nix)
------------------------------------------------------------
EOF
  read -r -p "Type YES (all caps) to proceed: " confirm
  [ "$confirm" = "YES" ] || { echo "Aborted. No changes were made."; exit 0; }
fi

# 5. Unmount anything currently under /mnt
if mountpoint -q /mnt 2>/dev/null || findmnt -R /mnt >/dev/null 2>&1; then
  say "Unmounting existing mounts under /mnt"
  umount -R /mnt
fi

# 6. Partition & format (fresh mode only)
if [ "$mode" = "fresh" ]; then
  say "Replacing old Linux partitions (p5-p7) on ${DISK}"
  for part_num in 7 6 5; do
    if [ -b "/dev/nvme0n1p${part_num}" ]; then
      echo "  Deleting partition ${part_num}..."
      sgdisk -d "$part_num" "$DISK"
    fi
  done

  echo "  Creating partition 5 (NixOS) filling freed space..."
  sgdisk -n 5:0:0 -t 5:8300 -c 5:"NixOS" "$DISK"
  if command -v partprobe >/dev/null 2>&1; then
    partprobe "$DISK" || true
  fi
  udevadm settle || true
  sleep 2

  [ -b "$NIX_PART" ] || die "${NIX_PART} did not appear after partitioning."

  say "Formatting ${NIX_PART} as Btrfs (LABEL=nixos) and creating subvolumes"
  mkfs.btrfs -f -L nixos "$NIX_PART"

  mount "$NIX_PART" /mnt
  btrfs subvolume create /mnt/@
  btrfs subvolume create /mnt/@home
  btrfs subvolume create /mnt/@nix
  umount /mnt
fi

# 7. Mount subvolumes and existing Windows EFI (NEVER format p1)
say "Mounting NixOS Btrfs subvolumes and existing Windows EFI (${EFI_PART})"
mount -o compress=zstd,noatime,subvol=@ "$NIX_PART" /mnt
mkdir -p /mnt/{home,nix,boot/efi}
mount -o compress=zstd,noatime,subvol=@home "$NIX_PART" /mnt/home
mount -o compress=zstd,noatime,subvol=@nix "$NIX_PART" /mnt/nix
mount "$EFI_PART" /mnt/boot/efi

if [ -d /mnt/boot/efi/EFI/Microsoft ]; then
  echo "  [OK] Windows Boot Manager intact at /mnt/boot/efi/EFI/Microsoft"
else
  warn "/mnt/boot/efi/EFI/Microsoft not found — double-check Windows EFI entry after install."
fi

# 8. Generate hardware-configuration.nix & prepare flake repo
say "Generating /mnt/etc/nixos/hardware-configuration.nix"
nixos-generate-config --root /mnt

git config --global --add safe.directory "$TARGET_REPO"
mkdir -p "/mnt/home/${TARGET_USER}"

if [ -d "${TARGET_REPO}/.git" ]; then
  say "Existing repo found at ${TARGET_REPO}; pulling latest changes"
  git -C "$TARGET_REPO" pull --ff-only || warn "Could not pull updates; continuing with local copy."
else
  say "Cloning ${REPO_URL} into ${TARGET_REPO}"
  git clone "$REPO_URL" "$TARGET_REPO"
fi

say "Copying real hardware-configuration.nix into flake"
cp /mnt/etc/nixos/hardware-configuration.nix "${TARGET_REPO}/hosts/${FLAKE_HOST}/hardware-configuration.nix"
git -C "$TARGET_REPO" add "hosts/${FLAKE_HOST}/hardware-configuration.nix"

# 9. Install NixOS from flake
say "Installing NixOS (.#${FLAKE_HOST}) — you will be prompted for the root password at the end"
nixos-install --flake "${TARGET_REPO}#${FLAKE_HOST}"

# 10. Set user password & fix home directory ownership
say "Set login password for user '${TARGET_USER}'"
nixos-enter --root /mnt -c "passwd ${TARGET_USER}"
nixos-enter --root /mnt -c "chown -R ${TARGET_USER}:users /home/${TARGET_USER}"

cat <<EOF

============================================================
  NixOS installation complete for ${FLAKE_HOST}!
============================================================
Next steps:
  1. Run: reboot   (unplug the NixOS USB when the screen turns off)
  2. Pick NixOS in GRUB and log in as '${TARGET_USER}'
  3. Open terminal (Super+Enter) and run:
       ujust onboard
       ujust check-hw
  4. Save your real hardware-configuration.nix & flake.lock:
       cd ~/nixos-config && git add -A && git commit -m "chore: add ${FLAKE_HOST} hardware-configuration & flake.lock" && git push
  5. Plug in WorkspaceVault (4-digit passphrase) and restore workspace-backup/current/ to ~/workspace
EOF
