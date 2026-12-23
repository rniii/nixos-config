{ lib, inputs, pkgs, ... }:

{
    imports = with inputs; [
        ../desktop

        "${nixos-hardware}/lenovo/thinkpad/e14"
        "${nixos-hardware}/common/cpu/amd"
        "${nixos-hardware}/common/gpu/amd"
        "${nixos-hardware}/common/cpu/amd/pstate.nix"

        cachyos.nixosModules.cachyos-eac
        cachyos.nixosModules.epic-eac
    ];

    nixpkgs.overlays = [ inputs.cachyos.overlays.pinned ];

    cachyos-eac.enableBootloader = true;

    specialisation.fortnite.configuration = {
        cachyos-eac.enable = true;
        services.epic-eac.enable = true;
        boot.extraModulePackages = lib.mkForce [ ];
    };

    environment.systemPackages = [ pkgs.sbctl pkgs.sbsigntool ];

    systemd.tmpfiles.rules = [
        "d /var/lib/sbctl/keys/custom/db 0700 root root -"
        "C /var/lib/sbctl/keys/custom/db/cachyos-eac-ca.crt 0644 root root - ${pkgs.cachyosKernels.cachyos-eac-signing-key}/cachyos-eac-ca.crt"
    ];

    boot.loader.systemd-boot.configurationLimit = 4;
    boot.loader.systemd-boot.extraInstallCommands = ''
        if [ -f /var/lib/sbctl/keys/db/db.key ]; then
            for k in /boot/EFI/nixos/*-bzImage.efi; do
                [ -e "$k" ] || continue
                case "$k" in
                    *cachyos-eac*) continue ;;
                esac
                ${pkgs.sbctl}/bin/sbctl sign -s "$k" || true
            done
        fi
    '';

    networking.hostName = "aaya";

    i18n.defaultLocale = lib.mkForce "ja_JP.UTF-8";
    programs.firefox.languagePacks = [ "ja" ];

    boot.extraModprobeConfig = ''
        options ttm pages_limit=1953125
        # mitigation for audio driver not restoring device after sleep correctly
        options snd_hda_intel power_save=0 power_save_controller=N
    '';

    hardware.bluetooth.enable = true;

    services.broadcast-box.enable = true;

    services.sunshine = {
        enable = true;
        autoStart = false;
        openFirewall = true;
        capSysAdmin  = true;
    };

    services.navidrome = {
        enable = true;
        openFirewall = true;
        settings = {
            Address = "0.0.0.0";
            MusicFolder = "/home/rini/Music";
            Jukebox.Enabled = true;
        };
    };

    systemd.services.navidrome.serviceConfig = {
        ProtectHome = lib.mkForce "tmpfs";
    };

    services.tailscale.extraSetFlags = [
        "--accept-dns=false"
        "--accept-routes=false"
        "--netfilter-mode=off"
    ];

    networking.interfaces.tailscale0.ipv4.routes = [
        { address = "100.64.0.0"; prefixLength = 10; }
    ];

    services.mullvad-vpn.enable = true;

    networking.firewall.checkReversePath = "loose";

    networking.nftables.tables.mullvad-tailscale = {
        family = "inet";
        content = ''
            chain prerouting {
                type filter hook prerouting priority -100; policy accept;

                ip saddr 100.64.0.0/10 ct mark set 0x00000f41 meta mark set 0x6d6f6c65
                ip daddr 100.64.0.0/10 ct mark set 0x00000f41 meta mark set 0x6d6f6c65
            }

            chain outgoing {
                type route hook output priority -100; policy accept;
                ip daddr 100.64.0.0/10 ct mark set 0x00000f41 meta mark set 0x6d6f6c65
            }
      '';
    };

    # nixos-generate-config

    hardware.enableRedistributableFirmware = true;

    boot.initrd.availableKernelModules = [ "nvme" "xhci_pci" "usbhid" "usb_storage" "sd_mod" ];
    boot.kernelModules = [ "kvm-amd" ];

    fileSystems = let
        bootPart = {
            device  = "/dev/disk/by-uuid/CAED-F7C3";
            fsType  = "vfat";
            options = [ "umask=0077" ];
        };

        mkSubvol = name: options: {
            device  = "/dev/disk/by-uuid/fa4c70d3-1e21-4cc0-bc5b-a4f868b80cb0";
            fsType  = "btrfs";
            options = [ "subvol=${name}" ] ++ options;
        };
    in {
        "/boot" = bootPart;
        "/"     = mkSubvol "root" [ "noatime" "compress" ];
        "/nix"  = mkSubvol "nix"  [ "noatime" "compress" ];
        "/home" = mkSubvol "home" [ "noatime" ];
    };

    swapDevices = [
        { device = "/dev/disk/by-uuid/57bda0f8-3329-4653-9656-a116b79fcbcd"; }
    ];

    zramSwap = {
        enable = true;
        memoryPercent = 50;
        priority = 100;
    };

    boot.kernel.sysctl = {
        "vm.swappiness" = 100;
        "vm.watermark_scale_factor" = 100;
        "vm.min_free_kbytes" = 196608;
    };

    nixpkgs.hostPlatform = "x86_64-linux";
    hardware.cpu.amd.updateMicrocode = true;
}
