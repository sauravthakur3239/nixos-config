# Host configuration for ASUS TUF Gaming A16 (FA607NUG, x86_64-linux).
# Dual-boots alongside Windows using GRUB UEFI + os-prober on the existing
# 100 MB Windows EFI partition (/boot/efi, nvme0n1p1).
{ ... }:
{
  # Bootloader: GRUB UEFI + osProber (stores NixOS kernels on the Linux partition
  # so the 100 MB Windows EFI partition never fills up).
  boot.loader = {
    efi = {
      canTouchEfiVariables = true;
      efiSysMountPoint = "/boot/efi";
    };
    grub = {
      enable = true;
      device = "nodev";
      efiSupport = true;
      useOSProber = true;
      configurationLimit = 10;
    };
  };

  system.stateVersion = "25.11";

  my = {
    hardware = {
      laptop = true;
      powerKey = "lock";
      lidSwitch = "suspend";
      lidSwitchExternalPower = "suspend";
      lidSwitchDocked = "ignore";

      asusTuf = {
        enable = true;
        batteryChargeLimit = 80;
        amdgpuBusId = "PCI:101:0:0"; # AMD Radeon 740M (65:00.0)
        nvidiaBusId = "PCI:1:0:0"; # NVIDIA GeForce RTX 4050 (01:00.0)
        nvidiaOpen = true;
      };
    };

    desktop.niriNoctalia = {
      enable = true;
      barMode = "smart";
      dockMode = "smart";
      hostNiriConfig = ./niri.kdl;
    };

    browsers.chrome.enable = true;
    passkeys.enable = true;
    continuity.enable = true;
    shell.modern.enable = true;
    dev.enable = true;

    flatpak = {
      enable = true;
      apps = [
        "com.github.tchx84.Flatseal"
        # Optional apps carried over from Bazzite (uncomment any you want auto-installed):
        # "com.brave.Browser"
        # "dev.vencord.Vesktop"
        # "com.obsproject.Studio"
        # "org.videolan.VLC"
        # "com.stremio.Stremio"
        # "io.dbeaver.DBeaverCommunity"
        # "org.onlyoffice.desktopeditors"
        # "org.remmina.Remmina"
      ];
    };

    antigravity.enable = true;
    gaming.enable = true;
    containers.enable = true;
  };
}
