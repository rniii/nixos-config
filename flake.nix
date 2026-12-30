{
    inputs = {
        nixpkgs.url = "nixpkgs/nixos-unstable";
        nixpkgs-stable.url = "nixpkgs/nixos-26.05";
        nixpkgs-ow-the-edge.url = "github:nixos/nixpkgs/master";
        nixos-hardware = {
            url = "nixos-hardware";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        cachyos.url = "github:xddxdd/nix-cachyos-kernel";
    };

    outputs = { self, nixpkgs, ... }@inputs: let
        inherit (nixpkgs) lib;

        forAllHosts = lib.genAttrs [
            "aaya"
            "atri"
            "berry"
            "compute2"
            "installer"
            "testvm"
            "tulip"
        ];

        forAllSystems = lib.genAttrs [
            "x86_64-linux"
            "aarch64-linux"
        ];

        # forAllSystems = with lib; genAttrs (pipe self.nixosConfigurations [
        #     attrValues
        #     (map (c: c.config.nixpkgs.hostPlatform.system))
        #     uniqueStrings
        # ]);
    in {
        packages = forAllSystems (system: let
            pkgs = nixpkgs.legacyPackages.${system};
            pkgs-unfree = import nixpkgs {
                inherit system;
                config.allowUnfree = true;
            };
        in {
            codex-heartbeat = pkgs.callPackage
                ./pkgs/codex-heartbeat/package.nix {};
            discord-rich-presence-nvim = pkgs.callPackage
                ./pkgs/discord-rich-presence.nvim/package.nix {};
            neov-ime-nvim = pkgs.callPackage
                ./pkgs/neov-ime-nvim/package.nix {};
            twoslash-queries-nvim = pkgs.callPackage
                ./pkgs/twoslash-queries-nvim/package.nix {};
            egl-umu = pkgs-unfree.callPackage ./pkgs/egl-umu/package.nix {};
            kotlin-lsp = pkgs-unfree.callPackage ./pkgs/kotlin-lsp/package.nix {};
            sunbird = pkgs.callPackage ./pkgs/sunbird/package.nix {};
        });

        nixosConfigurations = forAllHosts (host: lib.nixosSystem {
            specialArgs = { inherit inputs; };
            modules = [ ./hosts/${host}.nix ];
        });
    };
}
