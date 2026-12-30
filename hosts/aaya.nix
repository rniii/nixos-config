{ lib, inputs, pkgs, ... }:

let
    inherit (inputs.self.packages.${pkgs.stdenv.system})
        codex-heartbeat;
in {
    imports = with inputs; [
        ../desktop

        # e14 amd profile disables hardware iommu due to an old BIOS bug, which we don't have
        # don't use `nixos-hardware.lenovo-thinkpad-e14-amd`
        "${nixos-hardware}/lenovo/thinkpad/e14"
        "${nixos-hardware}/common/cpu/amd/pstate.nix"
        "${nixos-hardware}/common/gpu/amd"

        cachyos.nixosModules.cachyos-eac
        cachyos.nixosModules.epic-eac
    ];

    nix.optimise.automatic = true;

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
    hardware.trackpoint.device = "TPPS/2 Elan TrackPoint";

    services.power-profiles-daemon.enable = true;
    environment.etc."xdg/powerdevilrc".text = ''
        [AC][Performance]
        PowerProfile=performance

        [Battery][Performance]
        PowerProfile=balanced

        [LowBattery][Performance]
        PowerProfile=power-saver
    '';

    # suspend the Ethernet controller when the link is down
    services.udev.extraRules = ''
        ACTION=="add", SUBSYSTEM=="pci", ENV{PCI_ID}=="10EC:8168", ATTR{power/control}="auto"
    '';

    services.broadcast-box.enable = true;

    systemd.user.services.codex = {
        description = "Codex app server";
        wantedBy = [ "default.target" ];
        unitConfig.ConditionUser = "rini";
        enableDefaultPath = false;
        restartIfChanged = false;
        serviceConfig = {
            # Run the Nix binary directly so Codex doesn't install its own updater.
            ExecStart = "${lib.getExe pkgs.codex} app-server --listen unix://";
            Restart = "on-failure";
            RestartSec = 5;
        };
    };

    systemd.user.services.codex-heartbeat = {
        description = "Send a heartbeat to a Codex app-server thread";
        requires = [ "codex.service" ];
        after = [ "codex.service" ];
        unitConfig.ConditionUser = "rini";
        serviceConfig = {
            Type = "oneshot";
            ExecStart =
                let
                    threadId     = "01a2bfaf-5ae3-7950-b27c-09c7cca4ff46";
                    automationId = "astra-heartbeat";
                    instructions = "kyun-kyun~";

                    arguments = [
                        "--thread-id"     threadId
                        "--automation-id" automationId
                        "--instructions"  instructions
                    ];
                in ''
                    ${lib.getExe codex-heartbeat} ${lib.escapeShellArgs arguments}
                '';
            TimeoutStartSec = "30s";
        };
    };

    systemd.user.timers.codex-heartbeat = {
        description = "Hourly Codex heartbeat";
        wantedBy = [ "timers.target" ];
        timerConfig = {
            OnCalendar = "*:33";
            RandomizedDelaySec = "60s";
            AccuracySec = "1s";
            Persistent = true;
        };
    };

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

        # Btrfs shares the compression policy across all three subvolumes.
        mkSubvol = name: {
            device  = "/dev/disk/by-uuid/fa4c70d3-1e21-4cc0-bc5b-a4f868b80cb0";
            fsType  = "btrfs";
            options = [ "subvol=${name}" "noatime" "compress=zstd:3" ];
        };
    in {
        "/boot" = bootPart;
        "/"     = mkSubvol "root";
        "/nix"  = mkSubvol "nix";
        "/home" = mkSubvol "home";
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
