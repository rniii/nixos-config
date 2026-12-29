{ config, lib, pkgs, inputs, ... }:

let
    cfg = config.programs.neovim;

    inherit (pkgs.callPackage ./utils.nix {})
        mkServer;

    inherit (inputs.nixpkgs-ow-the-edge.legacyPackages.${pkgs.stdenv.system})
        ccls;

    inherit (inputs.self.packages.${pkgs.stdenv.system})
        kotlin-lsp;
in (
    lib.mkIf cfg.enableLspPlugins {
        programs.neovim.languageServers = with pkgs; [
            (mkServer ccls)
            (mkServer emmet-language-server "emmet_language_server")
            (mkServer (haskell-language-server.override {
                supportedGhcVersions = [ "910" ];
            }) "hls" {
                hls.filetypes = [ "haskell" "lhaskell" "cabal" ];
                hls.settings.haskell.formattingProvider = "fourmolu";
                hls.settings.haskell.plugin.semanticTokens.globalOn = true;
            })
            (mkServer (jdt-language-server.overrideAttrs (old: {
                # Keep Eclipse metadata in the language server's workspace.
                postPatch = old.postPatch + ''
                    substituteInPlace bin/jdtls.py \
                        --replace-fail '+ known_args.jvm_arg' \
                            '+ ["-Djava.import.generatesMetadataFilesAtProjectRoot=false"] + known_args.jvm_arg'
                '';
            })) "jdtls")
            (mkServer kotlin-lsp "kotlin_lsp" {
                # Prefer the whole Gradle build over a submodule's build script.
                kotlin_lsp.root_markers = [
                    [ "settings.gradle" "settings.gradle.kts" "mvnw" ".mvn" ]
                    [ "build.gradle" "build.gradle.kts" "pom.xml" "workspace.json" ]
                ];
            })
            (mkServer nixd)
            (mkServer typescript-language-server "ts_ls")
            (mkServer vscode-langservers-extracted [ "cssls" "eslint" "html" "jsonls" ] {
                eslint.settings.rulesCustomizations = [
                    { rule = "@stylistic/*"; severity = "off"; fixable = true; }
                ];
            })
            # on timeout until it stops using pnpm 11.27
            # (mkServer vue-language-server "vue_ls" {
            #     ts_ls.init_options = [ {
            #         plugins = [ {
            #             name = "@vue/typescript-plugin";
            #             location = "${vue-language-server}/lib/language-tools/packages/language-server";
            #             languages = [ "vue" ];
            #             configNamespace = "typescript";
            #         } ];
            #     } ];
            # })
            (mkServer yaml-language-server "yamlls")
        ];
    }
)
