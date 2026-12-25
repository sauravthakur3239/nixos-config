{
  description = "Modular multi-host, multi-user NixOS configuration (ASUS TUF Gaming A16 + standard Linux)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { nixpkgs, ... }:
    let
      inherit (nixpkgs) lib;

      # Helper for standard x86_64/aarch64 Linux NixOS hosts.
      mkLinuxHost =
        {
          hostName,
          system ? "x86_64-linux",
          hostDir ? hostName,
          users,
          primaryUser ? builtins.head users,
          flakeDir ? "/home/${primaryUser}/nixos-config",
        }:
        lib.nixosSystem {
          inherit system;
          modules = [
            {
              nix.registry.nixpkgs.flake = lib.mkDefault nixpkgs;
            }
            ./modules
            ./hosts/${hostDir}/hardware-configuration.nix
            ./hosts/${hostDir}
            {
              my = {
                inherit
                  hostName
                  users
                  primaryUser
                  flakeDir
                  ;
              };
            }
          ]
          ++ map (u: ./users/${u}.nix) users;
        };

      tuf-a16 = mkLinuxHost {
        hostName = "tuf-a16";
        system = "x86_64-linux";
        users = [ "gorilla" ];
      };
    in
    {
      nixosConfigurations = {
        # Primary host (ASUS TUF Gaming A16 FA607NUG)
        inherit tuf-a16;

        # Example additional x86_64 Linux PC (uncomment after adding hosts/desktop/):
        # desktop = mkLinuxHost {
        #   hostName = "desktop";
        #   system = "x86_64-linux";
        #   users = [ "gorilla" ];
        # };
      };
    };
}
