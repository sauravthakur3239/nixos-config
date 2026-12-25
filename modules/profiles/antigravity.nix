# Google Antigravity desktop application (x86_64-linux).
{
  config,
  lib,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.my.antigravity.enable {
    environment.systemPackages = [
      pkgs.antigravity-hub
    ];

    # Enable native Wayland HiDPI rendering for Electron / Chromium apps.
    environment.sessionVariables.NIXOS_OZONE_WL = "1";
  };
}
