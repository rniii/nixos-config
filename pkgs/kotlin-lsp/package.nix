{ lib, stdenv, fetchurl, autoPatchelfHook, jdk25 }:

let
    hashes = {
        x86_64-linux = "sha256-4EB7WL2UYi2tbOuHUssUa5cP2qEu5uqNNNNqGx+f0I0=";
        aarch64-linux = "sha256-J1dT8WnEbFltCcquRIWAd7YlpX4WTd6lJzRBt/14M1M=";
    };
    suffix = lib.optionalString stdenv.hostPlatform.isAarch64 "-aarch64";
in
stdenv.mkDerivation (finalAttrs: {
    pname = "kotlin-lsp";
    version = "271.6135.0";

    src = fetchurl {
        url = "https://download.jetbrains.com/language-server/kotlin-server/${finalAttrs.version}/kotlin-server-${finalAttrs.version}${suffix}.tar.gz";
        hash = hashes.${stdenv.hostPlatform.system};
    };

    nativeBuildInputs = [ autoPatchelfHook ];
    buildInputs = [ stdenv.cc.cc.lib ];

    installPhase = ''
        runHook preInstall

        mkdir -p $out/bin $out/libexec/kotlin-lsp
        mv bin lib modules plugins license build.txt product-info.json $out/libexec/kotlin-lsp/
        # The native launcher looks for its Java runtime beside bin/.
        ln -s ${jdk25.home} $out/libexec/kotlin-lsp/jbr
        ln -s $out/libexec/kotlin-lsp/bin/intellij-server $out/bin/intellij-server

        runHook postInstall
    '';

    meta = {
        description = "JetBrains Kotlin Language Server";
        homepage = "https://github.com/Kotlin/kotlin-lsp";
        license = lib.licenses.unfree;
        sourceProvenance = with lib.sourceTypes; [ binaryNativeCode binaryBytecode ];
        platforms = builtins.attrNames hashes;
        mainProgram = "intellij-server";
    };
})
