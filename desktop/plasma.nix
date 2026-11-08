{ pkgs, ... }:

{
    services.desktopManager.plasma6.enable = true;
    services.displayManager.sddm.enable = true;
    services.displayManager.sddm.wayland.enable = true;
    environment.plasma6.excludePackages = with pkgs.kdePackages; [
        plasma-browser-integration
    ];

    environment.systemPackages = with pkgs; [
        kurve
        plasmusic-toolbar
        qt6.qtwebengine
    ];

    programs.kdeconnect.enable = true;
}
