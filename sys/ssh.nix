{ config
, pkgs
, lib
, ...
}:
let
  cfg = config.skogsbrus.ssh;
  inherit (lib) mkIf mkEnableOption;
in
{
  options.skogsbrus.ssh = {
    enable = mkEnableOption "ssh";
  };

  config = mkIf cfg.enable {
    services.openssh = {
      enable = true;
      settings = {
        PermitRootLogin = "no";
        PasswordAuthentication = false;
        # NixOS enables this by default, and through PAM it asks for the
        # password anyway. Keys only.
        KbdInteractiveAuthentication = false;
      };
    };
  };
}
