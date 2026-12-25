#!/usr/bin/env bash
# Safely creates a bootable NixOS Graphical installer inside the empty `sda1` space
# on /dev/sda while keeping `sda2` (WorkspaceVault LUKS) completely untouched!
#
# Layout created on /dev/sda (exact 512-byte sectors):
#   sda1: start=2048,      size=184825856, type=7   (~88.1 GiB exFAT SanDiskPub)
#   sda3: start=184827904, size=10240000,  type=83  (5000 MiB raw NixOS ISO9660)
#   sda4: start=195067904, size=245760,    type=ef  (120 MiB FAT32 NIXOS_EFI: BOOTX64.EFI + grub.cfg)
#   sda2: start=195313664, size=44939776,  type=83  (EXACT original WorkspaceVault — UNTOUCHED)
#
# After NixOS is installed, revert /dev/sda cleanly with:
#   sudo bash scripts/revert-usb.sh
set -euo pipefail

DISK="/dev/sda"
ISO="/var/home/gorilla/Downloads/nixos-graphical.iso"
PT_BACKUP="/var/home/gorilla/Downloads/sda-original-pt.sfdisk"
EXPECTED_S1_START="2048"
EXPECTED_S1_SIZE="195311616"
SPLIT_S1_SIZE="184825856"
EXPECTED_S2_START="195313664"
EXPECTED_S2_SIZE="44939776"
MAX_ISO_BYTES="$((5000 * 1024 * 1024))"

say() { printf '\n\033[1;34m==>\033[0m \033[1m%s\033[0m\n' "$*"; }
die() { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

if [ "$(id -u)" -ne 0 ]; then
  die "Please run as root: sudo bash $0"
fi

for tool in sfdisk dd mkfs.exfat mkfs.vfat 7z lsblk sync; do
  command -v "$tool" >/dev/null 2>&1 || die "Required tool missing: ${tool}"
done

[ -b "$DISK" ] || die "${DISK} not found."
[ -b /dev/sda1 ] || die "/dev/sda1 not found."
[ -b /dev/sda2 ] || die "/dev/sda2 (WorkspaceVault) not found."
[ -f "$ISO" ] || die "ISO not found at ${ISO}"

iso_bytes="$(stat -c '%s' "$ISO")"
[ "$iso_bytes" -gt 1000000000 ] || die "ISO looks too small (${iso_bytes} bytes)."
[ "$iso_bytes" -lt "$MAX_ISO_BYTES" ] || die "ISO (${iso_bytes} bytes) does not fit in 5000 MiB sda3."

s1_start="$(cat /sys/block/sda/sda1/start)"
s1_size="$(cat /sys/block/sda/sda1/size)"
s2_start="$(cat /sys/block/sda/sda2/start)"
s2_size="$(cat /sys/block/sda/sda2/size)"
s2_fstype="$(lsblk -dno FSTYPE /dev/sda2 | tr -d '[:space:]')"

[ "$s1_start" = "$EXPECTED_S1_START" ] || die "sda1 start mismatch (${s1_start} != ${EXPECTED_S1_START}). Aborting."
if [ "$s1_size" != "$EXPECTED_S1_SIZE" ] && [ "$s1_size" != "$SPLIT_S1_SIZE" ]; then
  die "sda1 size mismatch (${s1_size}; expected ${EXPECTED_S1_SIZE} or ${SPLIT_S1_SIZE}). Aborting."
fi
[ "$s2_start" = "$EXPECTED_S2_START" ] || die "sda2 start mismatch (${s2_start} != ${EXPECTED_S2_START}). Aborting."
[ "$s2_size" = "$EXPECTED_S2_SIZE" ] || die "sda2 size mismatch (${s2_size} != ${EXPECTED_S2_SIZE}). Aborting."
[ "$s2_fstype" = "crypto_LUKS" ] || die "sda2 fstype mismatch ('${s2_fstype}' != crypto_LUKS). Aborting."

echo "Current layout of ${DISK}:"
lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINT "$DISK"
cat <<EOF

------------------------------------------------------------
USB INSTALLER SUMMARY (${DISK})
  REFORMAT : sda1 -> 88.1 GiB exFAT (SanDiskPub) [currently empty]
  CREATE   : sda3 -> 5000 MiB raw NixOS Graphical ISO
  CREATE   : sda4 -> 120 MiB FAT32 NIXOS_EFI (BOOTX64.EFI + grub.cfg)
  KEEP     : sda2 -> EXACT WorkspaceVault LUKS (start=${EXPECTED_S2_START}, size=${EXPECTED_S2_SIZE})
             Data on sda2 is NOT touched or formatted.
------------------------------------------------------------
EOF
read -r -p "Type YES (all caps) to proceed: " confirm
[ "$confirm" = "YES" ] || { echo "Aborted. No changes were made."; exit 0; }

# Save original partition table backup (only when still unsplit so retries never clobber it)
if [ "$s1_size" = "$EXPECTED_S1_SIZE" ]; then
  say "Saving original partition table backup to ${PT_BACKUP}"
  sfdisk -d "$DISK" > "$PT_BACKUP"
fi

# Cleanly unmount sda1 and close WorkspaceVault mapper (if open) so the kernel
# can re-read the updated MBR table cleanly without leaving sda2 busy.
say "Unmounting /dev/sda1 and cleanly closing WorkspaceVault mapper (if open)"
umount /dev/sda1 2>/dev/null || true

if lsblk -nlo NAME,TYPE /dev/sda2 | awk '$2=="crypt"{found=1} END{exit !found}'; then
  while IFS= read -r mname; do
    [ -n "$mname" ] || continue
    echo "  Unmounting & closing /dev/mapper/${mname}..."
    umount "/dev/mapper/${mname}" 2>/dev/null || die "Could not unmount /dev/mapper/${mname}. Close open files/terminals inside WorkspaceVault and retry."
    cryptsetup close "$mname" || die "Could not close /dev/mapper/${mname}."
  done < <(lsblk -nlo NAME,TYPE /dev/sda2 | awk '$2=="crypt"{print $1}')
fi

# Extract BOOTX64.EFI and grub.cfg from the ISO's embedded EFI image BEFORE touching disk
tmpdir="$(mktemp -d)"
efi_mnt="$(mktemp -d)"
cleanup() {
  umount "$efi_mnt" 2>/dev/null || true
  rm -rf "$tmpdir" "$efi_mnt"
}
trap cleanup EXIT

say "Extracting EFI/BOOT/{BOOTX64.EFI,grub.cfg} from NixOS ISO"
7z x -y -o"$tmpdir" "$ISO" "[BOOT]/2-Boot-NoEmul.img" >/dev/null
7z x -y -o"$tmpdir/efi" "$tmpdir/[BOOT]/2-Boot-NoEmul.img" "EFI/BOOT" >/dev/null
[ -f "$tmpdir/efi/EFI/BOOT/BOOTX64.EFI" ] || die "BOOTX64.EFI missing in ISO EFI image."
[ -f "$tmpdir/efi/EFI/BOOT/grub.cfg" ] || die "grub.cfg missing in ISO EFI image."

# Rewrite MBR keeping sda2 at exact original sectors
say "Updating MBR partition table on ${DISK} (sda2 untouched)"
sfdisk --no-reread "$DISK" <<EOF
label: dos
unit: sectors

/dev/sda1 : start=        2048, size=   184825856, type=7
/dev/sda2 : start=   ${EXPECTED_S2_START}, size=    ${EXPECTED_S2_SIZE}, type=83
/dev/sda3 : start=   184827904, size=    10240000, type=83
/dev/sda4 : start=   195067904, size=      245760, type=ef
EOF

if command -v partprobe >/dev/null 2>&1; then
  partprobe "$DISK" || true
fi
udevadm settle || true
sleep 2

for p in /dev/sda1 /dev/sda2 /dev/sda3 /dev/sda4; do
  [ -b "$p" ] || die "Partition ${p} did not appear after table reload. Unplug/replug USB or check dmesg."
done

say "Formatting /dev/sda1 as exFAT (LABEL=SanDiskPub)"
mkfs.exfat -F -L SanDiskPub /dev/sda1

say "Writing NixOS Graphical ISO to /dev/sda3 (this takes ~1-2 min)"
dd if="$ISO" of=/dev/sda3 bs=4M status=progress conv=fsync

say "Formatting /dev/sda4 as FAT32 (LABEL=NIXOS_EFI) and copying EFI bootloader"
mkfs.vfat -F 32 -n NIXOS_EFI /dev/sda4
mount /dev/sda4 "$efi_mnt"
mkdir -p "$efi_mnt/EFI/BOOT"
cp "$tmpdir/efi/EFI/BOOT/BOOTX64.EFI" "$efi_mnt/EFI/BOOT/BOOTX64.EFI"
cp "$tmpdir/efi/EFI/BOOT/grub.cfg" "$efi_mnt/EFI/BOOT/grub.cfg"

# Verify EFI/nixos-installer-image is NOT on sda4 so GRUB's search selects sda3 unambiguously
[ -f "$efi_mnt/EFI/BOOT/BOOTX64.EFI" ] || die "Failed to copy BOOTX64.EFI to sda4."
[ -f "$efi_mnt/EFI/BOOT/grub.cfg" ] || die "Failed to copy grub.cfg to sda4."
[ ! -e "$efi_mnt/EFI/nixos-installer-image" ] || die "Unexpected marker file on sda4."
sync
umount "$efi_mnt"

say "Final verification"
if command -v partprobe >/dev/null 2>&1; then
  partprobe "$DISK" || true
fi
udevadm settle || true
sleep 1
lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINT "$DISK"

probe_fstype() {
  local dev="$1"
  local ft=""
  if command -v blkid >/dev/null 2>&1; then
    ft="$(blkid -o value -s TYPE "$dev" 2>/dev/null | tr -d '[:space:]' || true)"
  fi
  if [ -z "$ft" ]; then
    ft="$(lsblk -dno FSTYPE "$dev" 2>/dev/null | tr -d '[:space:]' || true)"
  fi
  printf '%s' "$ft"
}

new_s2_fstype="$(probe_fstype /dev/sda2)"
new_s3_fstype="$(probe_fstype /dev/sda3)"
new_s4_fstype="$(probe_fstype /dev/sda4)"

[ "$new_s2_fstype" = "crypto_LUKS" ] || die "sda2 fstype check failed: '${new_s2_fstype}'"
[ "$new_s3_fstype" = "iso9660" ] || die "sda3 fstype check failed: '${new_s3_fstype}'"
[ "$new_s4_fstype" = "vfat" ] || die "sda4 fstype check failed: '${new_s4_fstype}'"

cat <<'EOF'

============================================================
  SUCCESS! Your SanDisk USB is now bootable AND WorkspaceVault is intact!
============================================================
Next steps:
  1. Reboot and spam Esc (ASUS Boot Menu).
  2. Pick the UEFI SanDisk / Partition 4 entry.
  3. At the NixOS graphical installer desktop, close the installer popup,
     connect to Wi-Fi (top-right), open Terminal, and run:
       curl -fsSL https://raw.githubusercontent.com/sauravthakur3239/nixos-config/main/install.sh -o /tmp/install.sh && sudo bash /tmp/install.sh
  4. After NixOS is installed, revert this pendrive anytime with:
       sudo bash ~/nixos-config/scripts/revert-usb.sh
EOF
