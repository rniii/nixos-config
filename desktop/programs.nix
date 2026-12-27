{ config, pkgs, inputs, ... }:

let
    pkgs-stable = import inputs.nixpkgs-stable {
        inherit (config.nixpkgs.hostPlatform) system;
        config.allowUnfree = true;
    };
in {
    programs.appimage.enable = true;  # osu-lazer

    services.flatpak.enable = true;

    programs.steam = {
        enable = true;
        extraCompatPackages = with pkgs; [
            proton-ge-bin
        ];
    };

    programs.obs-studio = {
        enable = true;
        enableVirtualCamera = true;
        plugins = with pkgs.obs-studio-plugins; [
            input-overlay
            # obs-multi-rtmp
        ];
    };

    programs.neovim = {
        enableLspPlugins = true;
        vimOptions = {
            guifont = "Sarasa Term J";
        };
        vimGlobals = {
            neovide_cursor_hack = false;
            neovide_floating_blur_amount_x = 0;
            neovide_floating_blur_amount_y = 0;
            neovide_scroll_animation_length = 0;
            neovide_experimental_layer_grouping = true;
        };
    };

    environment.variables = rec {
        EDITOR = "nvim";
        VISUAL = EDITOR;
    };

    environment.systemPackages = with pkgs; [
        kdePackages.filelight

        # gui applications
        pkgs-stable.aseprite # slow
        blockbench
        darktable
        inputs.self.packages.${pkgs.stdenv.system}.egl-umu
        gimp
        keepassxc
        krita
        mesa-demos
        mpv
        neovide
        obs-cmd
        osu-lazer-bin
        prismlauncher
        signal-desktop
        strawberry
        inputs.self.packages.${pkgs.stdenv.system}.sunbird
        supersonic
        syncplay
        vesktop

        # tuis
        lazygit
        (taskwarrior3.overrideAttrs (old: lib.optionalAttrs (old.version == "3.6.0") {
            # Cargo 1.100 reads cxxbridge-cmd's lockfile, which pins clap 4.6.7.
            # Let the tool resolve against Taskwarrior's vendored clap 4.6.6.
            postPatch = (old.postPatch or "") + ''
                rm "$cargoDepsCopy"/source-registry-*/cxxbridge-cmd-1.0.205/Cargo.lock
            '';
        }))
        timewarrior

        # other
        aria2
        dragon-drop
        ffmpeg
        pkgs-stable.jiten
        # pi-coding-agent
        playerctl
        qpwgraph
        rsgain
        # (rsgain.overrideAttrs {
        #     version = "3.7-20260322";
        #     src = pkgs.fetchFromGitHub {
        #         owner = "complexlogic";
        #         repo  = "rsgain";
        #         rev   = "bf7aa405de39bcf419b81f064902d5235834cb3a";
        #         hash  = "sha256-d9wEe5QQX0Kq7+FhG2vp5ICvpyX8E/zd6mgLk/tbCxE=";
        #     };
        # })
        wl-clipboard
        yt-dlp
    ];
}
