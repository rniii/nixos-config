{
    services.kanata = {
        enable = true;
        keyboards.thinkpad = {
            devices = [ "/dev/input/by-path/platform-i8042-serio-0-event-kbd" ];
            config = builtins.readFile ./keyboard/thinkpad.kbd;
        };
    };
}
