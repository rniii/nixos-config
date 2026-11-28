{ lib, inputs, ... }:

{
    imports = with inputs; [
        ../common/minimal.nix

        nixos-hardware.nixosModules.raspberry-pi-4
    ];

    boot.loader.systemd-boot.enable = lib.mkForce false;

    networking.hostName = "berry";
    i18n.defaultLocale = lib.mkForce "ja_JP.UTF-8";

    services.openssh.enable = true;
    users.users.root.openssh.authorizedKeys.keys = import ../pubkeys.nix;

    nixpkgs.hostPlatform = "aarch64-linux";

    fileSystems = let
        mkSubvol = name: options: {
            device  = "/dev/disk/by-label/berry-nixos";
            fsType  = "btrfs";
            options = [ "subvol=${name}" ] ++ options;
        };
    in {
        "/"     = mkSubvol "root" [ "noatime" "compress" ];
        "/nix"  = mkSubvol "nix"  [ "noatime" "compress" ];
        "/home" = mkSubvol "home" [ "noatime" ];
    };
}
