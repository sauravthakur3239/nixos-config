# Shared workstation plumbing for graphical desktop hosts.
# Provisions PipeWire, NetworkManager, Bluetooth, graphics, power-profiles-daemon,
# Firefox, printing, udisks2, fwupd, Plymouth, and zramSwap cleanly with mkDefault.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  hasDesktop = config.my.desktop.niriNoctalia.enable;
  mkWorkstationDefault = lib.mkOverride 900;
in
{
  config = lib.mkIf hasDesktop {
    # --- Desktop conveniences ---
    programs.firefox = {
      enable = mkWorkstationDefault true;
      policies = {
        DisableTelemetry = lib.mkDefault true;
        DisableFirefoxStudies = lib.mkDefault true;
        DisablePocket = lib.mkDefault true;
        DisableFirefoxAccounts = lib.mkDefault false;
        DontCheckDefaultBrowser = lib.mkDefault true;
        NoDefaultBookmarks = lib.mkDefault true;
        FirefoxHome = {
          Pocket = lib.mkDefault false;
          SponsoredTopSites = lib.mkDefault false;
          SponsoredPocket = lib.mkDefault false;
        };
        Preferences = {
          "ui.systemUsesDarkTheme" = {
            Value = 1;
            Status = "default";
          };
          "widget.use-xdg-desktop-portal.file-picker" = {
            Value = 1;
            Status = "default";
          };
          "media.ffmpeg.vaapi.enabled" = {
            Value = true;
            Status = "default";
          };
          "browser.tabs.warnOnClose" = {
            Value = false;
            Status = "default";
          };
        };
      };
    };

    services.power-profiles-daemon.enable = mkWorkstationDefault true;
    services.printing.enable = mkWorkstationDefault true;
    services.udisks2.enable = mkWorkstationDefault true;
    services.fwupd.enable = mkWorkstationDefault true;
    boot.plymouth.enable = mkWorkstationDefault true;

    zramSwap = lib.mkIf (config.swapDevices == [ ]) {
      enable = mkWorkstationDefault true;
      memoryPercent = mkWorkstationDefault 100;
      memoryMax = mkWorkstationDefault (8 * 1024 * 1024 * 1024);
    };

    systemd.user.slices.app.sliceConfig = {
      ManagedOOMMemoryPressure = mkWorkstationDefault "kill";
      ManagedOOMSwap = mkWorkstationDefault "kill";
    };

    # --- Standard Linux hardware plumbing ---
    networking.networkmanager.enable = lib.mkDefault true;
    hardware.graphics.enable = lib.mkDefault true;
    hardware.bluetooth.enable = lib.mkDefault true;

    security.rtkit.enable = lib.mkDefault true;
    services.pulseaudio.enable = lib.mkDefault false;
    services.pipewire = {
      enable = lib.mkDefault true;
      alsa.enable = lib.mkDefault true;
      alsa.support32Bit = lib.mkDefault pkgs.stdenv.hostPlatform.isx86_64;
      pulse.enable = lib.mkDefault true;
    };

    # Allow normal users in `my.users` to manage Wi-Fi via NetworkManager.
    users.users = lib.genAttrs config.my.users (_: {
      extraGroups = [ "networkmanager" ];
    });
  };
}
