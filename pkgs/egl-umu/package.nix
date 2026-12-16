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
}:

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

        makeWrapper $out/libexec/egl-umu/egl-umu $out/bin/egl-umu \
            --inherit-argv0 \
            --prefix PATH : ${lib.makeBinPath finalAttrs.runtimeDeps} \
            --set-default EGL_LAUNCHER $out/bin/egl-bin \
            --set-default PROTONPATH ${proton-ge-bin.steamcompattool} \
            --run 'export BRIDGE_RPC_PATH="''${BRIDGE_RPC_PATH:-''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}}"'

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
