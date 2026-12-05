{ config
, pkgs
, lib
, private
, ...
}:
let
  cfg = config.skogsbrus.router;
  dhcpLease = "infinite";
  dnsMasqFormatDhcpHost = key: value: "${value.mac},${value.ip}";
  formatHostName = key: value: "${value.ip} ${key}";
  dnsMasqFormatDhcpRange = x:  "${x}.10,${x}.245,${dhcpLease}";
  mergeAttrSets = attrsets: builtins.foldl' lib.recursiveUpdate { } attrsets;

  dnsEnabledInterfaces = ["br0" "wlp4s0" "wlp1s0-1" "wg0" ];
  dhcpEnabledIpSubnets = (map dnsMasqFormatDhcpRange [cfg.privateSubnet cfg.guestSubnet cfg.workSubnet ]);
  staticIps = lib.mapAttrsToList dnsMasqFormatDhcpHost cfg.hosts;

  allowedUdpPorts = [
    # https://serverfault.com/a/424226
    # DNS
    53
    # DHCP
    67
    68
    # NTP
    123
    # Wireguard
    666
  ];
  allowedTcpPorts = [
    # https://serverfault.com/a/424226
    # SSH
    22
    # DNS
    53
    # HTTP(S)
    80
    443
    110
    # Email (pop3, pop3s)
    995
    114
    # Email (imap, imaps)
    993
    # Email (SMTP Submission RFC 6409)
    587
    # Git
    2222
  ];
  inherit (lib) mapAttrs' genAttrs nameValuePair mkOption types mkIf mkEnableOption;
in
{
  options.skogsbrus.router = {
    enable = mkEnableOption "router";

    publicIp = mkOption {
      type = types.str;
      example = "192.168.1.1";
      description = "Public IP of the router";
    };

    privateSubnet = mkOption {
      type = types.str;
      example = "192.168.1";
      description = "IP block (/24) to use for the private subnet";
    };

    guestSubnet = mkOption {
      type = types.str;
      example = "192.168.2";
      description = "IP block (/24) to use for the guest subnet";
    };

    workSubnet = mkOption {
      type = types.str;
      example = "192.168.2";
      description = "IP block (/24) to use for the work subnet.";
    };

    hosts = mkOption {
      type = types.attrsOf (types.attrsOf types.str);
      default = { };
      example = {
        "Bob's phone" = {
          ip = "192.168.1.1";
          mac = "00:00:00:00:00:00";
        };
      };
      description = "Known hosts that should be assigned a static IP";
    };
  };

  # TODO: parameterize things like interfaces, hosts, domains, ...
  config = mkIf cfg.enable {
    # https://github.com/mdlayher/homelab/blob/391cfc0de06434e4dee0abe2bec7a2f0637345ac/nixos/routnerr-2/configuration.nix#L38
    # https://serverfault.com/questions/248841/ip-forwarding-when-and-why-is-this-required
    boot = {
      kernel = {
        sysctl = {
          # Forward on all interfaces.
          "net.ipv4.conf.all.forwarding" = true;
          "net.ipv6.conf.all.forwarding" = true;
        };
      };
    };

    age.secrets.morot_pw = {
      file = "${private}/secrets/morot.age";
      owner = "root";
      group = "root";
      mode = "400";
    };

    age.secrets.cybercorp_pw = {
      file = "${private}/secrets/cybercorp.age";
      owner = "root";
      group = "root";
      mode = "400";
    };

    age.secrets.icecream_pw = {
      file = "${private}/secrets/icecreamiscream.age";
      owner = "root";
      group = "root";
      mode = "400";
    };

    age.secrets.ddclient_pw = {
      file = "${private}/secrets/ddclient.age";
      owner = "root";
      group = "root";
      mode = "400";
    };

    services.ddclient = {
      enable = true;
      use = "web, web=checkip.amazonaws.com, web-skip=''";
      protocol = "namecheap";
      server = "dynamicdns.park-your-domain.com";
      username = "skogsbrus.xyz";
      passwordFile = config.age.secrets.ddclient_pw.path;
      domains = [ "vpn" "www.vpn" ];
    };

    networking.hostName = "router";
    networking.useDHCP = false;

    # request an IP from ISP
    networking.interfaces.enp2s0.useDHCP = true;

    networking.firewall = {
      enable = true;
      trustedInterfaces = [ "br0" "wg0" ];

      extraCommands = lib.concatStrings ([
        # Rewrite destination IP of incoming HTTP(s) requests to Keeper
        # Match packets destined to a local address on the WAN interface,
        ''
          iptables -A PREROUTING -t nat -i enp2s0 -p tcp -m addrtype --dst-type LOCAL --dport 80 -j DNAT --to-destination 10.77.77.38:80
          iptables -A PREROUTING -t nat -i enp2s0 -p tcp -m addrtype --dst-type LOCAL --dport 443 -j DNAT --to-destination 10.77.77.38:443
        ''
        # Hairpin NAT so LAN clients can reach Keeper through the public domain
        ''
          for IFACE in br0 wlp4s0 wlp1s0-1 wg0; do
            iptables -A PREROUTING -t nat -i "$IFACE" -p tcp -m addrtype --dst-type LOCAL --dport 80 -j DNAT --to-destination 10.77.77.38:80
            iptables -A PREROUTING -t nat -i "$IFACE" -p tcp -m addrtype --dst-type LOCAL --dport 443 -j DNAT --to-destination 10.77.77.38:443
          done
        ''
        # Forward incoming HTTP(s) requests with a destination IP to Keeper
        ''
          iptables -A FORWARD -i enp2s0 -p tcp --dport 80 -d 10.77.77.38 -j ACCEPT -m state --state NEW,RELATED,ESTABLISHED
          iptables -A FORWARD -i enp2s0 -p tcp --dport 443 -d 10.77.77.38 -j ACCEPT -m state --state NEW,RELATED,ESTABLISHED
        ''
        # Allow hairpin forwarded traffic from LANs to Keeper
        ''
          for IFACE in br0 wlp4s0 wlp1s0-1 wg0; do
            iptables -A FORWARD -i "$IFACE" -p tcp --dport 80 -d 10.77.77.38 -j ACCEPT -m state --state NEW,RELATED,ESTABLISHED
            iptables -A FORWARD -i "$IFACE" -p tcp --dport 443 -d 10.77.77.38 -j ACCEPT -m state --state NEW,RELATED,ESTABLISHED
          done
        ''
        # Hairpin from Keeper's own subnet: rewrite the source to the router,
        # or Keeper would answer the client directly and the client would drop
        # the reply. Other traffic keeps its real source IP; Keeper routes the
        # replies back through the router (see wg1 postUp in wireguard.nix).
        ''
          iptables -A POSTROUTING -t nat -s ${cfg.privateSubnet}.0/24 -p tcp -d 10.77.77.38 --dport 80 -j SNAT --to-source 10.77.77.1
          iptables -A POSTROUTING -t nat -s ${cfg.privateSubnet}.0/24 -p tcp -d 10.77.77.38 --dport 443 -j SNAT --to-source 10.77.77.1
        ''
      ]);

      # Flush config on reload
      extraStopCommands = ''
        iptables -F
        iptables -t nat -F
        ip6tables -F
        ip6tables -t nat -F || true
      '';

      # TODO: add VLANs
      interfaces = {
        enp2s0 = {
          allowedTCPPorts = [ 80 443 ];
          allowedUDPPorts = [
            # Wireguard
            666
          ];
        };
        wlp4s0 = {
          allowedTCPPorts = allowedTcpPorts;
          allowedUDPPorts = allowedUdpPorts;
        };
        wlp1s0-1 = {
          allowedTCPPorts = allowedTcpPorts;
          allowedUDPPorts = allowedUdpPorts;
        };
      };
    };

    # Prevent sshd from opening port 22 (circumventing the firewall)
    services.openssh.openFirewall = false;

    networking.nat = {
      enable = true;
      internalInterfaces = [
        "br0"
        "wlp4s0"
        "wlp1s0-1"
        "wg0" # ./wireguard.nix
      ];
      externalInterface = "enp2s0";
    };

    networking.bridges = {
      br0 = {
        interfaces = [
          "enp3s0"
          # wireless interface added by hostapd
        ];
      };
    };

    networking.interfaces = {
      wlp4s0 = {
        ipv4.addresses = [
          {
            address = "${cfg.guestSubnet}.1";
            prefixLength = 24;
          }
        ];
      };
      br0 = {
        ipv4.addresses = [
            {
                address = "${cfg.privateSubnet}.1";
                prefixLength = 24;
            }
        ];
      };
      wlp1s0-1 = {
        ipv4.addresses = [
            {
                address = "${cfg.workSubnet}.1";
                prefixLength = 24;
            }
        ];
      };
    };

    networking.networkmanager.enable = false;

    services.dnsmasq = {
      enable = true;
      settings = mergeAttrSets [
          {
            # sensible behaviours
            domain-needed = true;
            bogus-priv = true;
            no-resolv = true;

            # upstream name servers
            server = [ "9.9.9.9" "1.1.1.1" ];
            expand-hosts = true;

            # local domains
            domain = "home";
            local = "/home/";
          }
          { interface = dnsEnabledInterfaces; }
          { dhcp-range = dhcpEnabledIpSubnets; }
          { dhcp-host = staticIps; }
      ];
    };

    # Define host names to make dnsmasq resolve them, e.g. http://router.home
    networking.extraHosts =
      lib.concatStringsSep "\n" (lib.mapAttrsToList formatHostName cfg.hosts);

    # Some notes:
    # 2.4ghz network is for guests / IOT devices that don't need LAN discoverability
    # Work network is essentially also a guest network, but 5ghz (interference on 2.4ghz is too much for video calls)
    services.hostapd = {
      enable = true;
      radios = {
        # Compex WLE200NX
        wlp4s0 = {
          channel = 6;
          band = "2g";
          settings = {
            logger_syslog = 127;
            logger_syslog_level = 2;
            logger_stdout = 127;
            logger_stdout_level = 2;
          };
          wifi4 = {
            enable = true;
            # TODO: 20MHz instead?
            capabilities = [ "HT40+" "SHORT-GI-40" "TX-STBC" "RX-STBC1" "DSSS_CCK-40" ];
            require = false;
          };
          wifi5 = {
            enable = false;
          };
          networks = {
            wlp4s0 = {
              ssid = "icecreamiscream";
              authentication = {
                wpaPasswordFile = config.age.secrets.icecream_pw.path;
                mode = "wpa2-sha1";
              };
              logLevel = 2;
              apIsolate = true;
            };
          };
          settings = {
            # Country code and 80211d are set manually to avoid 80211h when
            # countryCode is set (NIC seems to freak out when doing DFS)
            country_code = "SE";
            ieee80211d = true;
          };
        };
        # Compex WLE600VX
        wlp1s0 = {
          channel = 36;
          band = "5g";
          settings = {
            logger_syslog = 127;
            logger_syslog_level = 2;
            logger_stdout = 127;
            logger_stdout_level = 2;
          };
          wifi4 = {
            enable = true;
            capabilities = [ "HT40+" "SHORT-GI-40" "TX-STBC" "RX-STBC1" "DSSS_CCK-40" ];
            require = false;
          };
          networks = {
            wlp1s0 = {
              ssid = "morot";
              # BSSID is hidden to prevent geo-lookup from WiFi databases
              # At the time of writing, the hostapd module requires manually
              # set BSSIDs for interfaces with multiple networks
              bssid = private.router.bssids.wlp1s0;
              authentication = {
                wpaPasswordFile = config.age.secrets.morot_pw.path;
                mode = "wpa2-sha1";
              };
              logLevel = 2;
              settings = {
                # Add to bridge once AP is live
                bridge = "br0";
              };
            };
            wlp1s0-1 = {
              ssid = "cybercorp";
              # BSSID is hidden to prevent geo-lookup from WiFi databases
              # At the time of writing, the hostapd module requires manually
              # set BSSIDs for interfaces with multiple networks
              bssid = private.router.bssids.wlp1s01;
              authentication = {
                wpaPasswordFile = config.age.secrets.cybercorp_pw.path;
                # tmp hack to allow setting WPA-PSK auth
                # TODO: contribute to nixpkgs (allow WPA-PSK)
                mode = "none";
              };
              logLevel = 2;
              apIsolate = true;
              settings = {
                wpa = 2;
                wpa_key_mgmt = "WPA-PSK";
                wpa_pairwise = "CCMP";
              };
            };
          };
          settings = {
            # Country code and 80211d are set manually to avoid 80211h when
            # countryCode is set (NIC seems to freak out when doing DFS)
            country_code = "SE";
            ieee80211d = false;
          };
        };
      };
    };
  };
}
