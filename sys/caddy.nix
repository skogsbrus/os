{ config
, pkgs
, lib
, skogsbrus
, ...
}:
let
  cfg = config.skogsbrus.caddy;
  inherit (lib) mapAttrs' genAttrs nameValuePair mkOption types mkIf mkEnableOption;
in
{
  options.skogsbrus.caddy = {
    enable = mkEnableOption "caddy";

    publicUrl = mkOption {
      type = types.str;
      example = "foo.bar";
      description = "Domain name to use";
    };

    openFirewall = mkEnableOption "Open firewall";
  };

  # TODO:
  # Options for auth location
  # Option list for services behind auth
  config = mkIf cfg.enable {
    services.caddy = {
      enable = true;
      virtualHosts = {
        # TODO: Make this smarter
        "media.${cfg.publicUrl}" = {
          extraConfig = ''
            forward_auth localhost:9999 {
                uri /api/verify?rd=https://auth.${cfg.publicUrl}/
                copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
            }
            reverse_proxy localhost:${toString config.skogsbrus.immich.httpPort} { }
          '';
        };
        "stream.${cfg.publicUrl}" = {
          extraConfig = ''
            forward_auth localhost:9999 {
                uri /api/verify?rd=https://auth.${cfg.publicUrl}/
                copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
            }
            reverse_proxy localhost:8096 { }
          '';
        };
        # The login portal goes through Anubis, so bots must solve a
        # proof-of-work challenge before they can try passwords. Other hosts
        # need no challenge: forward_auth already rejects them without a session.
        "auth.${cfg.publicUrl}" = {
          extraConfig = ''
            reverse_proxy ${config.services.anubis.instances.auth.settings.BIND} {
                header_up X-Real-Ip {remote_host}
            }
          '';
        };
        "rss.${cfg.publicUrl}" = {
          extraConfig = ''
            forward_auth localhost:9999 {
                uri /api/verify?rd=https://auth.${cfg.publicUrl}/
                copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
            }
            reverse_proxy localhost:5656 { }
          '';
        };
        "grafana.${cfg.publicUrl}" = {
          extraConfig = ''
            forward_auth localhost:9999 {
                uri /api/verify?rd=https://auth.${cfg.publicUrl}/
                copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
            }
            reverse_proxy localhost:8888 { }
          '';
        };
        "comics.${cfg.publicUrl}" = {
          extraConfig = ''
            forward_auth localhost:9999 {
                uri /api/verify?rd=https://auth.${cfg.publicUrl}/
                copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
            }
            reverse_proxy localhost:4246 { }
          '';
        };
        "docs.${cfg.publicUrl}" = {
          extraConfig = ''
            forward_auth localhost:9999 {
                uri /api/verify?rd=https://auth.${cfg.publicUrl}/
                copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
            }
            reverse_proxy localhost:8000 { }
          '';
        };
      };
    };
    # The default rules only challenge browser-like user agents and let
    # everything else through. Only browsers use the login portal, so after
    # the default deny/allow rules, challenge every remaining request.
    services.anubis.instances.auth.policy.extraBots = [
      {
        name = "challenge-everything";
        path_regex = ".*";
        action = "CHALLENGE";
        challenge = {
          algorithm = "fast";
          difficulty = config.services.anubis.instances.auth.settings.DIFFICULTY;
        };
      }
    ];

    services.anubis.instances.auth.settings = {
      TARGET = "http://localhost:9999"; # Authelia
      # Leading zero hex digits in the SHA-256 hash: about 16^5 = 1M hashes,
      # a few seconds on a laptop. Each step multiplies the work by 16.
      DIFFICULTY = 5;
      # After a challenge, only redirect back to the login portal (no open redirect)
      REDIRECT_DOMAINS = "auth.${cfg.publicUrl}";
      BIND_NETWORK = "tcp";
      BIND = "127.0.0.1:8923";
      METRICS_BIND_NETWORK = "tcp";
      METRICS_BIND = "127.0.0.1:8924";
    };

    systemd.services.caddy = {
      serviceConfig = skogsbrus.lib.overrideSystemdServiceOptions {
        name = "caddy";
        current = config.systemd.services.caddy.serviceConfig;
        options = {
          # Need capabilities to bind port 80 & 443
          CapabilityBoundingSet = "CAP_NET_BIND_SERVICE";
          AmbientCapabilities = "CAP_NET_BIND_SERVICE";

          # Private users have no capabilities on host --> we can't enable this
          # AND bind privileged ports on host
          PrivateUsers = false;

          # Since PrivatUsers=false, we need access to the host's /var/run folder
          BindPaths = [
            "/var/run/caddy"
            "/var/lib/caddy"
          ];

          # Needs to be able to reach outside services such as let's encrypt
          PrivateNetwork = false;
          RestrictAddressFamilies = [ "AF_INET" "AF_INET6" "AF_UNIX" ];
          IPAddressAllow = [ "0.0.0.0/0" "::/0" ];
          IPAddressDeny = [ ];
          Environment = [
            "HOME=/var/lib/caddy"
          ];
        };
      };
    };
    networking.firewall = mkIf cfg.openFirewall {
      allowedTCPPorts = [ 80 443 ];
    };
  };
}
