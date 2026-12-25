# ASUS TUF Gaming A16 (FA607NUG) hardware support module.
# Provisions latest kernel, AMD Radeon 740M + NVIDIA RTX 4050 Open PRIME offload with
# fine-grained D3cold power management, Dynamic Boost, NVIDIA Container Toolkit,
# asusd (80% battery charge limit, RGB keyboard backlight, profiles, panel overdrive),
# supergfxd (Hybrid/Integrated GPU mode switching), USB4/Thunderbolt (bolt),
# boot-stable k10temp CPU temperature sensor path, and the `tuf-control` CLI helper.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.my.hardware.asusTuf;

  tufControlScript = pkgs.writeShellApplication {
    name = "tuf-control";
    runtimeInputs = with pkgs; [
      coreutils
      gnugrep
      asusctl
      supergfxctl
      power-profiles-daemon
    ];
    text = ''
      cmd="''${1:-status}"
      arg="''${2:-}"

      read_file_or() {
        local path="$1"
        local fallback="$2"
        if [ -r "$path" ]; then
          tr -d '[:space:]' < "$path"
        else
          printf '%s' "$fallback"
        fi
      }

      read_panel_od() {
        if [ -r /sys/devices/platform/asus-nb-wmi/panel_od ]; then
          tr -d '[:space:]' < /sys/devices/platform/asus-nb-wmi/panel_od
        elif [ -r /sys/class/firmware-attributes/asus-armoury/attributes/panel_overdrive/current_value ]; then
          tr -d '[:space:]' < /sys/class/firmware-attributes/asus-armoury/attributes/panel_overdrive/current_value
        else
          printf '%s' "-1"
        fi
      }

      case "$cmd" in
        status)
          charge_limit="$(read_file_or /sys/class/power_supply/BAT1/charge_control_end_threshold 80)"
          profile="$(read_file_or /sys/firmware/acpi/platform_profile balanced)"
          panel_od="$(read_panel_od)"
          gpu_mode="$(supergfxctl -g 2>/dev/null | tr -d '[:space:]' || true)"
          [ -n "$gpu_mode" ] || gpu_mode="Hybrid"
          dgpu_status="$(read_file_or /sys/bus/pci/devices/0000:01:00.0/power/runtime_status unknown)"
          printf '%s\t%s\t%s\t%s\t%s\n' "$charge_limit" "$profile" "$panel_od" "$gpu_mode" "$dgpu_status"
          ;;

        battery)
          case "$arg" in
            80|100) ;;
            *)
              echo "Usage: tuf-control battery <80|100>" >&2
              exit 2
              ;;
          esac
          if asusctl -c "$arg" >/dev/null 2>&1; then
            exit 0
          fi
          exec asusctl battery limit "$arg"
          ;;

        profile)
          case "$arg" in
            quiet) ppd="power-saver" ;;
            balanced) ppd="balanced" ;;
            performance) ppd="performance" ;;
            *)
              echo "Usage: tuf-control profile <quiet|balanced|performance>" >&2
              exit 2
              ;;
          esac
          exec powerprofilesctl set "$ppd"
          ;;

        panel-od)
          case "$arg" in
            0|1) ;;
            *)
              echo "Usage: tuf-control panel-od <0|1>" >&2
              exit 2
              ;;
          esac
          if asusctl armoury set panel_overdrive "$arg" >/dev/null 2>&1; then
            exit 0
          fi
          if [ "$arg" = "1" ]; then
            exec asusctl bios -o true
          else
            exec asusctl bios -o false
          fi
          ;;

        gpu-mode)
          case "$arg" in
            Hybrid|Integrated) ;;
            *)
              echo "Usage: tuf-control gpu-mode <Hybrid|Integrated>" >&2
              exit 2
              ;;
          esac
          exec supergfxctl -m "$arg"
          ;;

        *)
          echo "Usage: tuf-control <status|battery <80|100>|profile <quiet|balanced|performance>|panel-od <0|1>|gpu-mode <Hybrid|Integrated>>" >&2
          exit 2
          ;;
      esac
    '';
  };
in
{
  config = lib.mkIf cfg.enable {
    # Latest kernel supports asus_armoury, Realtek rtw89_8852be Wi-Fi 6,
    # AMD HawkPoint2 amdgpu, and current NVIDIA Open kernel modules cleanly.
    boot.kernelPackages = lib.mkDefault pkgs.linuxPackages_latest;

    hardware.enableRedistributableFirmware = lib.mkDefault true;
    hardware.cpu.amd.updateMicrocode = lib.mkDefault true;

    # Hybrid AMD Radeon 740M + NVIDIA GeForce RTX 4050 (PRIME Offload + D3cold).
    services.xserver.videoDrivers = [
      "amdgpu"
      "nvidia"
    ];

    hardware.graphics = {
      enable = lib.mkDefault true;
      enable32Bit = lib.mkDefault true;
      extraPackages = with pkgs; [
        nvidia-vaapi-driver
      ];
    };

    hardware.nvidia = {
      modesetting.enable = true;
      open = cfg.nvidiaOpen;
      nvidiaSettings = false;
      package = config.boot.kernelPackages.nvidiaPackages.stable;
      powerManagement = {
        enable = true;
        finegrained = true;
      };
      dynamicBoost.enable = true;
      prime = {
        offload = {
          enable = true;
          enableOffloadCmd = true;
        };
        inherit (cfg) amdgpuBusId nvidiaBusId;
      };
    };

    # Expose RTX 4050 to Podman containers via CDI when containers profile is enabled.
    hardware.nvidia-container-toolkit.enable = lib.mkIf config.my.containers.enable (
      lib.mkDefault true
    );

    # ASUS TUF platform control daemon (battery limit, RGB keyboard backlight, profiles, panel OD),
    # GPU mode switcher (Hybrid / Integrated / MUX), and USB4/Thunderbolt authorization daemon.
    services.asusd.enable = true;
    services.supergfxd.enable = true;
    services.hardware.bolt.enable = true;

    environment.systemPackages = [
      tufControlScript
    ];

    # Apply default battery charge threshold on boot (safe no-op if BAT1 sysfs path is absent).
    systemd.services.tuf-battery-limit = {
      description = "Set default ASUS TUF battery charge limit (${toString cfg.batteryChargeLimit}%)";
      wantedBy = [ "multi-user.target" ];
      after = [ "asusd.service" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        path="/sys/class/power_supply/BAT1/charge_control_end_threshold"
        if [ -w "$path" ]; then
          echo "${toString cfg.batteryChargeLimit}" > "$path" || true
        fi
      '';
    };

    # Provide a boot-stable `temp1_input` path for AMD Ryzen k10temp so Noctalia's
    # top-bar CPU temp widget never breaks if hwmonN renumbers across boots.
    services.udev.extraRules = ''
      ACTION=="add|change", SUBSYSTEM=="hwmon", ATTR{name}=="k10temp", RUN+="${pkgs.coreutils}/bin/mkdir -p /run/tuf-sensors", RUN+="${pkgs.coreutils}/bin/ln -sfn /sys%p/temp1_input /run/tuf-sensors/temp1_input"
    '';

    system.activationScripts.tufCpuTemp = ''
      for d in /sys/class/hwmon/hwmon*; do
        if [ -r "$d/name" ] && [ "$(cat "$d/name")" = "k10temp" ] && [ -r "$d/temp1_input" ]; then
          ${pkgs.coreutils}/bin/mkdir -p /run/tuf-sensors
          ${pkgs.coreutils}/bin/ln -sfn "$(${pkgs.coreutils}/bin/readlink -f "$d/temp1_input")" /run/tuf-sensors/temp1_input
          break
        fi
      done
    '';
  };
}
