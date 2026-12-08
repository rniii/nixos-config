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
        packages = forAllSystems (system: with nixpkgs.legacyPackages.${system}; {
            discord-rich-presence-nvim = callPackage
                ./pkgs/discord-rich-presence.nvim/package.nix {};
            neov-ime-nvim = callPackage
                ./pkgs/neov-ime-nvim/package.nix {};
            twoslash-queries-nvim = callPackage
                ./pkgs/twoslash-queries-nvim/package.nix {};
        });

        nixosConfigurations = forAllHosts (host: lib.nixosSystem {
            specialArgs = { inherit inputs; };
            modules = [ ./hosts/${host}.nix ];
        });
    };
}
