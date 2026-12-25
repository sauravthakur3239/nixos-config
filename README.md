# NixOS Configuration — ASUS TUF Gaming A16 (`tuf-a16`)

A modular, multi-host, multi-user, pure `x86_64-linux` NixOS flake tailored for the **ASUS TUF Gaming A16 (`FA607NUG`)** — built around a **zero-Qt, pure-Wayland desktop** (**Niri** + **Noctalia v5** + **COSMIC Rust apps**), unified **Obsidian** dynamic theming, native **ASUS TUF Hardware & Connect Hub** (`system/controls`), **GRUB UEFI dual-boot** alongside Windows, and Bazzite-style **`ujust`** ergonomics — without Home Manager or extra flake bloat.

---

## Hardware Stack (`FA607NUG`)

| Component | Configuration |
| :--- | :--- |
| **Kernel & Firmware** | `linuxPackages_latest`, AMD microcode, `enableRedistributableFirmware` (`rtw89_8852be` Wi-Fi 6, `r8169` GbE, Bluetooth, `asus_armoury`) |
| **CPU & Sensors** | AMD Ryzen 7 7445HS (`k10temp` symlinked to boot-stable `/run/tuf-sensors/temp1_input` for Noctalia CPU temp widget) |
| **Hybrid Graphics** | AMD Radeon 740M (`PCI:101:0:0`) + NVIDIA GeForce RTX 4050 (`PCI:1:0:0`) with `nvidia-open`, PRIME Offload (`nvidia-offload`), fine-grained D3cold power-off on battery, `nvidia-powerd` Dynamic Boost, `nvidia-vaapi-driver`, and `nvidia-container-toolkit` for Podman |
| **Display** | `eDP-1` AUO `B160UAN08.1` — `1920x1200@144.004`, `scale 1`, on-demand VRR (`144 Hz` / `Adaptive VRR` / `60 Hz` switcher via `display-refresh`) |
| **ASUS TUF Controls** | `asusd` (`asusctl`: 80% Battery Care limit applied on boot, single-zone RGB keyboard backlight, Quiet/Balanced/Performance profiles, Panel Overdrive), `supergfxd` (Hybrid / Integrated GPU mode switching), `bolt` (USB4/Thunderbolt) |
| **Bootloader** | GRUB UEFI + `os-prober` on `/boot/efi` (`nvme0n1p1` 100 MB Windows ESP; kernels live on the Linux partition so ESP never fills up) |

---

## Repository Structure

```text
nixos-config/
├── flake.nix                      # Single nixos-unstable input + mkLinuxHost helper
├── hosts/
│   ├── tuf-a16/                   # ASUS TUF Gaming A16 (FA607NUG)
│   │   ├── default.nix            # GRUB dual-boot & my.* feature toggles
│   │   ├── hardware-configuration.nix # Replaced by nixos-generate-config during install
│   │   └── niri.kdl               # eDP-1 1920x1200@144.004 + on-demand VRR
│   └── examples/                  # Ready-to-copy host templates
│       ├── linux-laptop/
│       └── linux-desktop/
├── users/
│   ├── gorilla.nix                # User `gorilla` (Saurav), groups, Git identity
│   └── example.nix
├── modules/
│   ├── options.nix                # Central `my.*` option declarations
│   ├── core/
│   │   ├── common.nix             # Base CLI, fonts, journald, timezone, logind, nh, ujust
│   │   ├── workstation.nix        # PipeWire, NetworkManager, BT, Firefox policies, zram, fwupd
│   │   ├── asus-tuf.nix           # Kernel, NVIDIA Open PRIME + D3cold, asusd, supergfxd, bolt, tuf-control
│   │   └── flatpak.nix            # Declarative Flathub remote + Flatpak app sync
│   ├── desktop/
│   │   ├── niri-noctalia.nix      # Niri + Noctalia v5 + Greeter + COSMIC apps/portal + Kooha + display-refresh + lid guard
│   │   └── noctalia-config.nix    # Single-source composable Noctalia TOML generator
│   └── profiles/
│       ├── chrome.nix             # Google Chrome (Wayland HiDPI, VA-API, 2-finger swipe, caBLE)
│       ├── passkeys.nix           # FIDO2/YubiKey udev + Bitwarden Desktop/CLI + SSH agent + extensions
│       ├── continuity.nix         # LocalSend, Valent, Tailscale, Syncthing, lan-mouse, UxPlay, scrcpy, iOS USB, rclone
│       ├── shell.nix              # starship, atuin synced history, zoxide, fzf, rg, fd, eza, bat, mosh
│       ├── dev.nix                # Zed (live Noctalia theme), mise + nix-ld, direnv, gh, lazygit, delta, gnupg, userGit
│       ├── antigravity.nix        # Google Antigravity desktop app + Wayland HiDPI
│       ├── gaming.nix             # Steam (LAN/Remote Play) + GameMode + Gamescope WSI + MangoHud
│       └── containers.nix         # Rootless Podman (Docker compat) + Distrobox + podman-tui
└── dotfiles/
    ├── niri/config.kdl            # Shared Niri config (includes host.kdl, noctalia.kdl, local.kdl)
    ├── noctalia/
    │   ├── palettes/Obsidian.json # Neutral Obsidian dark + light Material 3 palette
    │   ├── wallpapers/            # obsidian.jpg, sapphire-silk.jpg, midnight-titanium.jpg
    │   ├── plugins/controls/      # Native Luau `system/controls` System & Connect Hub
    │   └── templates/             # Live Noctalia templates for COSMIC UI/Term & Zed
    ├── cosmic/                    # Fonts, compact headerbars, borderless COSMIC Term defaults
    ├── fastfetch/config.jsonc     # Obsidian/Sapphire fastfetch layout (`neofetch` alias)
    ├── helix/config.toml          # Writable seed config (Noctalia live theme)
    ├── btop/btop.conf             # Writable seed config (Noctalia live theme)
    └── xdg/                       # Declarative default apps & launcher cleanup
```

---

## Modular Host Options (`my.*`)

| Option | Default | Purpose |
| :--- | :--- | :--- |
| `my.hardware.laptop` | `false` | Enables laptop lid `logind` rules, battery bar widget, and 3-mode **Lid Close** guard |
| `my.hardware.asusTuf.enable` | `false` | Latest kernel, NVIDIA Open PRIME Offload + D3cold, `asusd`, `supergfxd`, `bolt`, `tuf-control`, `k10temp` |
| `my.hardware.asusTuf.batteryChargeLimit` | `80` | Default battery charge end threshold applied on boot (`40–100`) |
| `my.hardware.asusTuf.amdgpuBusId` / `nvidiaBusId` | `PCI:101:0:0` / `PCI:1:0:0` | PRIME offload PCI bus IDs |
| `my.desktop.niriNoctalia.enable` | `false` | Niri + Noctalia v5 + Greeter + COSMIC apps + workstation plumbing |
| `my.desktop.niriNoctalia.barMode` / `dockMode` | `"smart"` | `"smart"` / `"always"` / `"hidden"` |
| `my.desktop.niriNoctalia.wallpaper` | `obsidian.jpg` | Default wallpaper synced to desktop & greeter |
| `my.browsers.chrome.enable` | `false` | Official Google Chrome (Wayland HiDPI, VA-API, 2-finger swipe, caBLE) |
| `my.passkeys.enable` / `.bitwarden.*` | `false` | FIDO2 udev + Bitwarden Desktop (autostart, dark/SSH-agent defaults), `rbw`, auto extensions |
| `my.continuity.enable` *(+ 9 sub-toggles)* | `false` | LocalSend, Valent, Tailscale, Syncthing, `lan-mouse`, UxPlay, `scrcpy`, iPhone USB-C, `rclone` |
| `my.shell.modern.enable` | `false` | `starship`, `atuin`, `zoxide`, `fzf`, `rg`, `fd`, `eza`, `bat`, `mosh`, `onefetch`, `dysk`, `dust` |
| `my.dev.enable` *(+ `.zed`, `.mise`, `.tools`, `.gpg`)* | `false` | Zed, `mise` + `nix-ld` + `nix-direnv`, `gh`, `lazygit`, `delta`, `nixd`, `nixfmt`, `gnupg` |
| `my.userGit.<user>.*` | `{}` | Per-user declarative `~/.config/git/config` + optional SSH commit signing |
| `my.flatpak.enable` / `.apps` | `false` / `[Flatseal]` | Flathub remote + automatic system Flatpak installation |
| `my.antigravity.enable` | `false` | Google Antigravity desktop app + Wayland HiDPI |
| `my.gaming.enable` | `false` | Steam + GameMode + Gamescope WSI + MangoHud + Vulkan/VA-API tools |
| `my.containers.enable` | `false` | Rootless Podman (Docker compat), Distrobox, `podman-tui`, NVIDIA Container Toolkit |

---

## Step-by-Step Migration Guide: Fedora/Bazzite → NixOS Dual-Boot

> **Partition Map (Current `nvme0n1` — 476.9 GB):**
> - `nvme0n1p1` (100 MB `vfat`) — **Windows EFI (`/boot/efi`)** → **KEEP, DO NOT FORMAT**
> - `nvme0n1p2` (16 MB MSR) — **Windows** → **KEEP UNTOUCHED**
> - `nvme0n1p3` (129.1 GB BitLocker) — **Windows C:** → **KEEP UNTOUCHED**
> - `nvme0n1p4` (917 MB NTFS) — **Windows Recovery** → **KEEP UNTOUCHED**
> - `nvme0n1p5` (2 GB `ext4` `/boot`) — **Fedora/Bazzite** → **DELETE**
> - `nvme0n1p6` (294.8 GB `btrfs`) — **Fedora/Bazzite** → **DELETE**
> - `nvme0n1p7` (50 GB `btrfs`) — **Fedora/Bazzite** → **DELETE**

### 1. Pre-Flight Checklist (Before Rebooting)
1. **Have your BitLocker recovery key handy** (disabling Secure Boot will prompt for it once the next time you boot Windows).
2. **Verify your pendrive backup (`WorkspaceVault`):**
   - Your `~/workspace` backup at `WorkspaceVault/workspace-backup/current` is synced regularly, **but copy this `nixos-config` folder directly to `WorkspaceVault/nixos-config`** (or push it to GitHub).
   - Also back up any files outside `~/workspace` that changed recently: `~/.ssh`, `~/.gnupg`, `~/.gitconfig`, `~/college`, `~/Documents`, `~/Pictures`, `~/linux-rice-backup.tar.gz`.
3. **Disable Secure Boot** in ASUS BIOS (`F2` at power-on → `Security` → `Secure Boot` → `Disabled`, save & exit).
4. **Flash the latest NixOS Minimal or Graphical ISO (`x86_64`)** onto a USB stick and boot from it.

### Quick Automated Install (`install.sh`)

Once booted into the NixOS live USB and connected to Wi-Fi, you can run the interactive, resumable installer script instead of typing Steps 2–4 manually. It keeps Windows (`p1`–`p4`) completely untouched, replaces only `p5`–`p7` with Btrfs `@`/`@home`/`@nix`, verifies `EFI/Microsoft`, clones this repo, runs `nixos-install`, and sets your `gorilla` password:

```bash
curl -fsSL https://raw.githubusercontent.com/sauravthakur3239/nixos-config/main/install.sh -o /tmp/install.sh && sudo bash /tmp/install.sh
```

*(The manual steps below are kept for reference.)*

### 2. Partition Only the Old Linux Space (`nvme0n1p5`–`p7`)
Double-check partition numbers with `lsblk -f`, then delete **only** `p5`, `p6`, and `p7`, and create one new Linux partition (`p5`, ~346.8 GB) filling the freed space:

```bash
# If using the NixOS Minimal ISO, install gdisk & git temporarily first:
nix-shell -p git gptfdisk

lsblk -f
sudo gdisk /dev/nvme0n1
# Inside gdisk:
#   p          (verify p1-p4 are Windows/EFI and p5-p7 are Fedora/Bazzite!)
#   d -> 7     (delete p7)
#   d -> 6     (delete p6)
#   d -> 5     (delete p5)
#   n -> 5 -> Enter -> Enter -> 8300   (create single Linux partition)
#   w -> Y     (write changes)
```

### 3. Format Btrfs Subvolumes & Mount Windows EFI (Do NOT Format `p1`!)
```bash
sudo mkfs.btrfs -L nixos /dev/nvme0n1p5

sudo mount /dev/nvme0n1p5 /mnt
sudo btrfs subvolume create /mnt/@
sudo btrfs subvolume create /mnt/@home
sudo btrfs subvolume create /mnt/@nix
sudo umount /mnt

sudo mount -o compress=zstd,noatime,subvol=@ /dev/nvme0n1p5 /mnt
sudo mkdir -p /mnt/{home,nix,boot/efi}
sudo mount -o compress=zstd,noatime,subvol=@home /dev/nvme0n1p5 /mnt/home
sudo mount -o compress=zstd,noatime,subvol=@nix /dev/nvme0n1p5 /mnt/nix

# Mount existing 100 MB Windows EFI partition WITHOUT formatting it!
sudo mount /dev/nvme0n1p1 /mnt/boot/efi
```

### 4. Generate `hardware-configuration.nix` & Install
Connect to Wi-Fi (`nmtui` or `wpa_cli`), clone your repo from GitHub (or copy your backed-up `nixos-config` from `WorkspaceVault/Backups/nixos-config`), and run:

```bash
sudo mkdir -p /mnt/home/gorilla
sudo git clone https://github.com/sauravthakur3239/nixos-config.git /mnt/home/gorilla/nixos-config
sudo nixos-generate-config --root /mnt

# Replace the placeholder with your real generated UUIDs/subvolumes:
sudo cp /mnt/etc/nixos/hardware-configuration.nix /mnt/home/gorilla/nixos-config/hosts/tuf-a16/hardware-configuration.nix

cd /mnt/home/gorilla/nixos-config
sudo git config --global --add safe.directory /mnt/home/gorilla/nixos-config
sudo git add hosts/tuf-a16/hardware-configuration.nix

# Install NixOS from the flake (this also generates flake.lock):
sudo nixos-install --flake .#tuf-a16

# Set your user password (required for first login):
sudo nixos-enter --root /mnt -c 'passwd gorilla'

sudo reboot
```

> **Note:** On the first reboot, GRUB will automatically show both **NixOS** and **Windows Boot Manager**. After logging in as `gorilla`, ensure `~/nixos-config` is owned by you:
> ```bash
> sudo chown -R gorilla:users ~/nixos-config
> ```

### 5. First-Boot Onboarding
```bash
ujust onboard   # Tailscale, GitHub CLI (gh), Atuin shell history sync
ujust check-hw  # Verify RTX 4050 D3cold, 80% battery limit, panel overdrive, VA-API
ujust status    # One-screen health dashboard
```

---

## Day-to-Day Workflow (`ujust`)

| Command | What It Does |
| :--- | :--- |
| `ujust test` | Test local edits without touching GRUB |
| `ujust switch` | Build and permanently activate local edits |
| `ujust update` | Update `flake.lock`, rebuild NixOS, and update Flatpaks |
| `ujust rollback` | Roll back to the previous NixOS generation |
| `ujust onboard` | Interactive first-time setup (Tailscale, `gh`, Atuin) |
| `ujust status` | One-screen health check (generation, GPU mode, RTX D3cold, battery cap, services, Tailscale) |
| `ujust check-hw` | ASUS TUF hardware check (power profile, GPU D3cold, battery health, panel OD, keyboard RGB, VA-API) |
| `ujust sync-greeter` | Force-sync current Noctalia theme and wallpaper to login greeter |
| `ujust displays` | List connected monitors, resolutions, refresh rates, scales, and VRR status |
| `ujust clean` | Prune old Nix generations (keeps last 5 / 7 days) + unused Flatpaks |
| `ujust diff` | Show `git status` and `git diff` in `~/nixos-config` |

---

## Keybindings (Niri + Noctalia v5)

Press **`Mod+Shift+/`** anytime for the live cheat sheet.

| Shortcut | Action |
| :--- | :--- |
| `Mod+Space` / `Mod+D` | Noctalia App Launcher |
| `Mod+O` | Niri Overview *(type immediately to search & launch)* |
| `Mod+Tab` / `Alt+Tab` | MRU Visual Window Switcher (`Shift` for reverse) |
| `Mod+Return` / `Mod+T` | COSMIC Terminal |
| `Mod+E` / `Mod+B` / `Mod+G` / `Mod+Z` / `Mod+A` | COSMIC Files / Firefox / Google Chrome / Zed / Antigravity |
| `Mod+S` *(or left-click top bar)* | Control Center Home |
| `Mod+Shift+M` *(or right-click top bar)* | **System Controls** (Refresh Rate, Panel Overdrive, 80% Battery Limit, ASUS Profile, GPU Mode, Bar/Dock, Lid Close, Idle Sleep) |
| `Mod+Shift+K` *(or top-bar Connect icon)* | **Connect & Sync** (Tailscale, AirPlay, Syncthing, Universal Control, LocalSend, Valent, Android Mirror, Bitwarden) |
| `Mod+V` / `Mod+N` / `Mod+Shift+,` | Clipboard History / Notifications / Noctalia Settings |
| `Mod+Shift+3` / `4` / `5` / `6` | Fullscreen / Region (`Mod+Shift+S`, `Print`) / Annotate / Screen Recorder (Kooha) |
| `Mod+Shift+C` / `A` / `.` / `I` / `D` / `P` | Color Picker / Annotate / Emoji / Caffeine / DND / Cycle Power Profile |
| `Mod+Shift+B` | Toggle Top Bar Visibility |
| `Mod+Q` / `Mod+Shift+L` / `Mod+Shift+E` | Close Window / Lock Screen / Session Menu |

Create `~/.config/niri/local.kdl` for live-reloaded personal Niri tweaks without rebuilding.
