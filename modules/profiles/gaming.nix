# Gaming QoL for x86_64 Linux (Steam, GameMode, Gamescope WSI, MangoHud, GPU tools).
{
  config,
  lib,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.my.gaming.enable {
    programs.steam = {
      enable = true;
      localNetworkGameTransfers.openFirewall = lib.mkDefault true;
      remotePlay.openFirewall = lib.mkDefault true;
    };

    # Add all declared users to `gamemode` so gamemoded can apply thread priority/renice limits.
    programs.gamemode.enable = true;
    users.users = lib.genAttrs config.my.users (_: {
      extraGroups = [ "gamemode" ];
    });

    # Gamescope micro-compositor (CAP_SYS_NICE for stutter-free frame pacing + WSI layer).
    programs.gamescope = {
      enable = true;
      capSysNice = true;
      enableWsi = true;
    };

    environment.systemPackages = with pkgs; [
      mangohud
      libva-utils
      vulkan-tools
    ];
  };
}
