{ lib, haskellPackages }:

haskellPackages.mkDerivation {
    pname   = "codex-heartbeat";
    version = "3.3.3";

    src = lib.fileset.toSource {
        root = ./.;
        fileset = lib.fileset.unions [
            ./Main.hs
            ./codex-heartbeat.cabal
        ];
    };

    isExecutable = true;

    executableHaskellDepends = with haskellPackages; [
        aeson
        base
        directory
        filepath
        network
        scientific
        text
        time
        websockets
    ];

    mainProgram = "codex-heartbeat";
}
