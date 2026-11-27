{
    services.kanata = {
        enable = true;
        keyboards.thinkpad = {
            devices = [
                "/dev/input/by-path/platform-i8042-serio-0-event-kbd"
                "/dev/input/by-id/usb-Logitech_USB_Receiver-if01-event-kbd"
            ];
            config = builtins.readFile ./keyboard/thinkpad.kbd;
        };
    };
}
