{
    lib,
    stdenv,
    fetchurl,
    buildFHSEnv,
}:

let
    version = "0.8.2";

    scripts = stdenv.mkDerivation {
        pname = "sunbird-scripts";
        inherit version;

        installDiscord = fetchurl {
            url = "https://raw.githubusercontent.com/sunbird-tools/sunbird/v${version}/scripts/install-discord.sh";
            hash = "sha256-Jipllaby+FaLExbVX2uZXxHPzSRu06Y8WMw72ILbB4E=";
        };

        sunbirdLinux = fetchurl {
            url = "https://raw.githubusercontent.com/sunbird-tools/sunbird/v${version}/scripts/sunbird-linux.sh";
            hash = "sha256-jQzlAGnzvSts7SrwYjguOvS9DeCjTgqvgeVWmSREUGM=";
        };

        dontUnpack = true;
        strictDeps = true;

        installPhase = ''
            runHook preInstall

            install -d $out/libexec/sunbird $out/share/icons/hicolor/scalable/apps
            install -Dm755 $installDiscord $out/libexec/sunbird/install-discord.sh
            install -Dm755 $sunbirdLinux $out/libexec/sunbird/sunbird-linux.sh

            cat > $out/libexec/sunbird/run <<'LAUNCHER'
#!/bin/sh
set -eu

progress() {
    message=$1
    shift
    if [ ! -t 1 ] && [ -n "''${WAYLAND_DISPLAY:-}''${DISPLAY:-}" ] && command -v zenity >/dev/null 2>&1; then
        log=$(mktemp)
        status=$(mktemp)
        (
            if "$@" >"$log" 2>&1; then
                printf '0\n' >"$status"
            else
                printf '%s\n' "$?" >"$status"
            fi
        ) | zenity --progress --pulsate --auto-close --no-cancel \
            --title=Sunbird --text="$message" >/dev/null 2>&1 || true
        rc=$(cat "$status" 2>/dev/null || printf '1\n')
        if [ "$rc" -ne 0 ]; then
            cat "$log" >&2
            zenity --error --title=Sunbird \
                --text="Update failed. Run sunbird from a terminal for details." >/dev/null 2>&1 || true
        fi
        rm -f "$log" "$status"
        return "$rc"
    fi
    "$@"
}

crc32() {
    gzip -c <"$1" | tail -c8 | od -An -N4 -tu4 | tr -d ' \n'
}

data="''${XDG_DATA_HOME:-$HOME/.local/share}"
conf_dir="''${LIBDISCORD_DATA_DIR:-$data/discord-phoenix}/sunbird"
conf="$conf_dir/launcher.conf"
if [ ! -f "$conf" ]; then
    mkdir -p "$conf_dir"
    printf 'onboarded=true\nauto_update=true\n' > "$conf"
fi

discord_dir="$HOME/.local/opt/discord-phoenix"
find_discord() {
    for app in bin/discord-phoenix bin/DiscordDevelopment; do
        if [ -x "$discord_dir/$app" ]; then
            printf '%s\n' "$discord_dir/$app"
            return 0
        fi
    done
    return 1
}

discord=
if [ -f "$discord_dir/.install-discord" ]; then
    discord=$(find_discord || true)
fi
if [ -z "$discord" ]; then
    progress "Downloading Discord Phoenix..." "@install_discord@" --update
    discord=$(find_discord || true)
fi
if [ -z "$discord" ]; then
    echo "Couldn't find Discord Phoenix in $discord_dir" >&2
    exit 1
fi

home_dir="$data/sunbird"
launcher="$home_dir/launcher.sh"
if [ ! -x "$launcher" ] && [ -x "$home_dir/sunbird" ] &&
    ! grep -q 'sunbird-fhs-shim' "$home_dir/sunbird" 2>/dev/null; then
    mv "$home_dir/sunbird" "$launcher"
fi

if [ ! -x "$launcher" ] || [ ! -f "$home_dir/libphoenix.so" ]; then
    progress "Downloading Sunbird..." "@sunbird_linux@" "$discord"
    if [ -x "$home_dir/sunbird" ] && [ ! -x "$launcher" ] &&
        ! grep -q 'sunbird-fhs-shim' "$home_dir/sunbird" 2>/dev/null; then
        mv "$home_dir/sunbird" "$launcher"
    fi
fi

cat >"$home_dir/sunbird" <<EOF
#!/bin/sh
# sunbird-fhs-shim
home='$home_dir'
exec /run/current-system/sw/bin/sunbird "\$@"
EOF
chmod +x "$home_dir/sunbird"

rm -f "$data/applications/sunbird.desktop" \
    "$data/applications/sunbird-gate-only.desktop" \
    "$data/applications/com.discord.libdiscord.desktop"
if [ -L "$HOME/.local/bin/sunbird" ]; then
    ln -sf /run/current-system/sw/bin/sunbird "$HOME/.local/bin/sunbird"
fi

channel=$(sed -n 's/^ *channel *= *//p' "$conf" 2>/dev/null | tail -n 1 | tr -d ' \r')
base=https://assets.sunbird.tools
[ "$channel" = prerelease ] && base="$base/prerelease"

if ! grep -qx 'auto_update=false' "$conf" 2>/dev/null; then
    manifest=$(curl -fsSL --max-time 5 "$base/version.json" 2>/dev/null || true)
    if [ -n "$manifest" ]; then
        launcher_crc=$(printf '%s\n' "$manifest" |
            sed -n 's/.*"sunbird-linux.sh": *\([0-9]*\).*/\1/p' | head -n 1)
        have_crc=$(crc32 "$launcher" 2>/dev/null || true)
        if [ -n "$launcher_crc" ] && [ "$launcher_crc" != "$have_crc" ]; then
            tmp=$(mktemp)
            if curl -fsSL --proto =https --proto-redir =https --max-time 30 \
                    -o "$tmp" "$base/plugins/sunbird-linux.sh" 2>/dev/null &&
                [ "$(head -c 9 "$tmp" 2>/dev/null)" = '#!/bin/sh' ] &&
                [ "$(crc32 "$tmp")" = "$launcher_crc" ]; then
                mv -f "$tmp" "$launcher"
                chmod +x "$launcher"
                printf '%s\n' "$launcher_crc" > "$home_dir/installer.crc"
            else
                rm -f "$tmp"
            fi
        elif [ -n "$launcher_crc" ]; then
            printf '%s\n' "$launcher_crc" > "$home_dir/installer.crc"
        fi

        remote_version=$(printf '%s\n' "$manifest" |
            sed -n 's/.*"loader": *"\([^"]*\)".*/\1/p' | head -n 1)
        local_version=$(cat "$home_dir/version" 2>/dev/null || true)
        if [ -n "$remote_version" ] && [ "$remote_version" != "$local_version" ]; then
            progress "Updating Sunbird..." "$launcher" --update
        fi
    fi
fi

root=''${discord%/bin/*}
if [ "$root" != "$discord" ] && [ -f "$root/.install-discord" ]; then
    running=
    for p in /proc/[0-9]*; do
        pid=''${p#/proc/}
        [ "$pid" = "$$" ] && continue
        [ "$(readlink "$p/exe" 2>/dev/null || true)" = "$discord" ] || continue
        if grep -qa libphoenix "$p/maps" 2>/dev/null; then
            running=1
            break
        fi
    done
    if [ -z "$running" ]; then
        for staged in "$root.update"/*/; do
            [ -d "$staged" ] || continue
            staged=''${staged%/}
            case $staged in *.partial) continue ;; esac
            [ -f "$staged/.install-discord" ] && [ -x "$staged''${discord#$root}" ] || continue
            rm -rf "$root.old"
            if mv "$root" "$root.old"; then
                if mv "$staged" "$root"; then
                    rm -rf "$root.old" "$root.update"
                else
                    mv "$root.old" "$root"
                fi
            fi
            break
        done
    fi
fi

if [ ! -x "$discord" ]; then
    discord=$(find_discord || true)
    if [ -z "$discord" ]; then
        echo "Couldn't find Discord Phoenix in $discord_dir" >&2
        exit 1
    fi
fi

while [ "''${1:-}" = --no-runtime ] || [ "''${1:-}" = --gate-only ]; do
    export SUNBIRD_GATE_ONLY=1
    shift
done

export LD_PRELOAD="$home_dir/libphoenix.so''${LD_PRELOAD:+:$LD_PRELOAD}"
exec "$discord" "$@"
LAUNCHER
            chmod +x $out/libexec/sunbird/run

            substituteInPlace $out/libexec/sunbird/run \
                --replace-fail "@install_discord@" "$out/libexec/sunbird/install-discord.sh" \
                --replace-fail "@sunbird_linux@" "$out/libexec/sunbird/sunbird-linux.sh"

            cat > $out/share/icons/hicolor/scalable/apps/tools.sunbird.Sunbird.svg <<'EOF'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120">
  <rect x="4" y="4" width="112" height="112" rx="26" fill="#2b2d31"/>
  <circle cx="74" cy="36" r="17" fill="#f2b04e"/>
  <path d="M16 82 C 35 56, 52 56, 63 74 C 74 56, 91 54, 105 66" fill="none" stroke="#f2f2f0" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
EOF

            runHook postInstall
        '';

        meta.mainProgram = "sunbird";
    };
in
buildFHSEnv {
    pname = "sunbird";
    inherit version;

    targetPkgs = p: with p; [
        alsa-lib
        at-spi2-atk
        at-spi2-core
        atk
        brotli
        cairo
        coreutils
        cups
        curl
        dbus
        desktop-file-utils
        expat
        findutils
        fontconfig
        freetype
        gawk
        gdk-pixbuf
        glib
        gnugrep
        gnused
        gnutar
        gst_all_1.gst-libav
        gst_all_1.gst-plugins-bad
        gst_all_1.gst-plugins-base
        gst_all_1.gst-plugins-good
        gst_all_1.gst-plugins-ugly
        gst_all_1.gstreamer
        gtk3
        gzip
        libdrm
        libgbm
        libglvnd
        libnotify
        libpulseaudio
        libsecret
        libuuid
        libva
        libx11
        libxcb
        libxcomposite
        libxcursor
        libxdamage
        libxext
        libxfixes
        libxi
        libxkbcommon
        libxrandr
        libxrender
        libxscrnsaver
        libxshmfence
        libxtst
        nspr
        nss
        pango
        pipewire
        speechd-minimal
        stdenv.cc.cc.lib
        systemdLibs
        wayland
        xdg-utils
        zenity
    ];

    runScript = "${scripts}/libexec/sunbird/run";

    extraInstallCommands = ''
        mkdir -p $out/share/applications $out/share/icons/hicolor/scalable/apps
        install -m644 ${scripts}/share/icons/hicolor/scalable/apps/tools.sunbird.Sunbird.svg \
            $out/share/icons/hicolor/scalable/apps/tools.sunbird.Sunbird.svg

        cat > $out/share/applications/sunbird.desktop <<EOF
[Desktop Entry]
Type=Application
Name=Sunbird
Comment=Discord with Sunbird
Exec="$out/bin/sunbird" %U
Icon=tools.sunbird.Sunbird
Terminal=false
Categories=Network;InstantMessaging;
MimeType=x-scheme-handler/discord;
EOF

        cat > $out/share/applications/sunbird-gate-only.desktop <<EOF
[Desktop Entry]
Type=Application
Name=Sunbird (access gate only)
Comment=Discord past the access gate, without plugins
Exec="$out/bin/sunbird" --no-runtime %U
Icon=tools.sunbird.Sunbird
Terminal=false
Categories=Network;InstantMessaging;
EOF

        cat > $out/share/applications/com.discord.libdiscord.desktop <<EOF
[Desktop Entry]
Type=Application
Name=Discord
Comment=Discord with Sunbird
Exec="$out/bin/sunbird" %U
Icon=discord
StartupWMClass=com.discord.libdiscord
NoDisplay=true
Terminal=false
Categories=Network;InstantMessaging;
MimeType=x-scheme-handler/discord;
EOF
    '';

    meta = {
        description = "Bootstrap and launcher for Sunbird, a plugin platform for Discord Phoenix";
        homepage = "https://github.com/sunbird-tools/sunbird";
        license = lib.licenses.eupl12;
        platforms = [ "x86_64-linux" ];
        mainProgram = "sunbird";
    };
}
