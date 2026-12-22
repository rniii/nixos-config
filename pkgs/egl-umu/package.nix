{
    lib,
    stdenv,
    fetchFromGitHub,
    makeWrapper,
    bash,
    coreutils,
    curl,
    findutils,
    gawk,
    gnugrep,
    gnused,
    gnutar,
    gzip,
    inotify-tools,
    libnotify,
    python3,
    util-linux,
    umu-launcher,
    epic-games-launcher,
    proton-ge-bin,
    writeScript,
}:

let
    proton = proton-ge-bin.steamcompattool;

    # As a Wine service, rpc-bridge falls back to looking for XDG_RUNTIME_DIR
    # in the first 8191 bytes of /proc/self/environ. Put it first after umu
    # and the Steam runtime have finished rearranging the environment.
    launchProton = writeScript "egl-umu-proton" ''
        #!${lib.getExe python3}
        import os
        import sys

        proton = "${proton}/proton"
        runtime = os.environ.pop("XDG_RUNTIME_DIR", None) or f"/run/user/{os.getuid()}"
        env = {"XDG_RUNTIME_DIR": runtime, **os.environ}
        os.execve(proton, [proton, *sys.argv[1:]], env)
    '';
in
stdenv.mkDerivation (finalAttrs: {
    pname = "egl-umu";
    version = "0-unstable-2026-12-03";

    src = fetchFromGitHub {
        owner = "Open-Wine-Components";
        repo = "egl-umu";
        rev = "98a8fba298911915b7e98cb45018c41d1836603e";
        hash = "sha256-B/ychBf7JQfCv9pcCG1rg9kU17IOKPH7TpaREGF6gO0=";
    };

    nativeBuildInputs = [ makeWrapper ];

    runtimeDeps = [
        bash
        coreutils
        curl
        findutils
        gawk
        gnugrep
        gnused
        gnutar
        gzip
        inotify-tools
        libnotify
        python3
        umu-launcher
        util-linux
    ];

    dontBuild = true;

    installPhase = ''
        runHook preInstall

        install -Dm755 egl-umu $out/libexec/egl-umu/egl-umu

        mkdir -p $out/libexec/proton
        ln -s ${proton}/* $out/libexec/proton/
        ln -sfn ${launchProton} $out/libexec/proton/proton

        makeWrapper $out/libexec/egl-umu/egl-umu $out/bin/egl-umu \
            --inherit-argv0 \
            --prefix PATH : ${lib.makeBinPath finalAttrs.runtimeDeps} \
            --set-default EGL_LAUNCHER $out/bin/egl-bin \
            --set-default PROTONPATH $out/libexec/proton

        ln -s ${lib.getExe epic-games-launcher} $out/bin/egl-bin

        install -Dm644 ${epic-games-launcher}/share/applications/epic-games-launcher.desktop \
            $out/share/applications/epic-games-launcher.desktop
        substituteInPlace $out/share/applications/epic-games-launcher.desktop \
            --replace-fail "Exec=epic-games-launcher %u" "Exec=egl-umu %u"

        mkdir -p $out/share/icons
        ln -s ${epic-games-launcher}/share/icons/hicolor $out/share/icons/hicolor

        runHook postInstall
    '';

    meta = {
        description = "Run Epic Games Launcher games through umu-launcher with GE-Proton";
        homepage = "https://github.com/Open-Wine-Components/egl-umu";
        license = lib.licenses.gpl3Plus;
        platforms = [ "x86_64-linux" ];
        mainProgram = "egl-umu";
    };
})
