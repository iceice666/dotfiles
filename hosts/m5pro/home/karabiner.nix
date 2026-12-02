{ ... }:

{
  home.file.".config/karabiner/karabiner.json" = {
    force = true;
    text = builtins.toJSON {
      global = { };
      profiles = [
        {
          name = "Default profile";
          selected = true;
          virtual_hid_keyboard = {
            keyboard_type_v2 = "ansi";
          };
          # Grabbing the built-in keyboard also stalls trackpad scrolling after wake.
          devices = [
            {
              identifiers.is_keyboard = true;
              ignore = true;
            }
          ];
          complex_modifications = {
            rules = [
              {
                description = "CapsLock -> tap: Escape, hold: Left Control";
                manipulators = [
                  {
                    type = "basic";
                    from = {
                      key_code = "caps_lock";
                      modifiers.optional = [ "any" ];
                    };
                    to = [ { key_code = "left_control"; } ];
                    to_if_alone = [ { key_code = "escape"; } ];
                  }
                ];
              }
            ];
          };
        }
      ];
    };
  };
}
