{ pkgs, inputs, ... }:

{
    documentation.dev.enable = true;

    environment.systemPackages = with pkgs; [
        # Haskell
        haskell.compiler.ghc910
        stack

        # JavaScript
        esbuild
        nodejs
        pnpm
        typescript

        # C
        clang
        clang-tools
        meson
        ninja
        pkg-config

        gdb
        lldb

        nasm

        # Other
        luajit
        inputs.nixpkgs-ow-the-edge.legacyPackages.${pkgs.stdenv.system}.python3
        ruby

        # Utils
        hyperfine
        watchexec
    ];
}
