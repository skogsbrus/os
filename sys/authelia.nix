{ config
, lib
, pkgs
, skogsbrus
, private
, ...
}:
let
  cfg = config.skogsbrus.authelia;
  authelia = pkgs.authelia;

  # Non-secret settings, merged with the encrypted config.yaml.
  # Lock out an IP (and the account) after repeated failed logins.
  # LAN logins reach Authelia through Anubis as 127.0.0.1, so a lockout
  # there applies to the whole LAN.
  extraConfig = pkgs.writeText "authelia-extra.yml" (builtins.toJSON {
    regulation = {
      modes = [ "user" "ip" ];
      max_retries = 5;
      find_time = "10 minutes";
      ban_time = "1 hour";
    };
  });
  inherit (lib) mkIf mkOption mkEnableOption types;
in
{
  options.skogsbrus.authelia = {
    enable = mkEnableOption "authelia";
    inputDir = mkOption {
      type = types.str;
      example = "/tmp/foo/bar";
      description = "Input directory";
    };
    outputDir = mkOption {
      type = types.str;
      example = "/tmp/foo/bar";
      description = "Output directory";
    };
  };

  config = mkIf cfg.enable {
    environment.systemPackages = [
      authelia
    ];

    age.secrets.authelia_users_yaml = {
      file = "${private}/secrets/authelia_users_yaml.age";
      owner = "root";
      group = "root";
      mode = "444"; # TODO: make this only accessibly by root or fold into authelia config
    };

    age.secrets.authelia_cfg_yaml = {
      file = "${private}/secrets/authelia_cfg_yaml.age";
      owner = "root";
      group = "root";
      mode = "400";
    };

    # Ban IPs that probe for exploits (.php, .env, wp-admin, ...) on the sites
    # behind Authelia. None of the apps serve such paths, so one hit is enough.
    services.fail2ban = {
      enable = true;
      ignoreIP = [ "10.0.0.0/8" "127.0.0.0/8" "::1" ]; # LAN, VPN, hairpin
      bantime-increment.enable = true; # repeat offenders are banned longer
      jails.authelia-probe = {
        filter.Definition = {
          failregex = ''msg="Access to https?://[^/ ]+/\S*(?:\.php|\.aspx?|\.jsp|\.cgi|\.env|/\.git|wp-admin|wp-login|wp-content|wp-includes|cgi-bin|phpmyadmin|xmlrpc|/vendor/|\.\./)\S* \(method \w+\) is not authorized .* remote_ip=<HOST>$'';
          ignoreregex = "";
        };
        settings = {
          backend = "systemd";
          journalmatch = "_SYSTEMD_UNIT=authelia.service";
          port = "http,https";
          maxretry = 1;
          findtime = "1h";
          bantime = "1d";
        };
      };
    };

    systemd.services.authelia = {
      wantedBy = [ "default.target" ];
      description = "Start Authelia";

      unitConfig = {
        StartLimitInterval = 200;
        StartLimitBurst = 3;
      };

      serviceConfig = skogsbrus.lib.secureSystemdServiceOptions {
        options = {
          # TODO: why doesn't this work without the bash wrapper? Complains about '--config' not receiving an argument
          ExecStart = "${pkgs.bash}/bin/bash -c \"${authelia}/bin/authelia --config $CREDENTIALS_DIRECTORY/config.yaml --config ${extraConfig}\"";
          LoadCredential = [
            "config.yaml:${config.age.secrets.authelia_cfg_yaml.path}"
          ];
          Restart = "always";
          RestartSec = 10;

          IPAddressAllow = [ "0.0.0.0/0" ];
          PrivateNetwork = false;
          #JoinsNamespaceOf = [ "caddy" "postgres" ];
          RestrictAddressFamilies = [ "AF_INET" "AF_INET6" ];
        };
        name = "authelia";
      };
    };
  };
}
