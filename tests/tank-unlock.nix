# Rehearses a remote reboot of keeper: sshd must come up while tank is locked,
# nothing may run against the empty mount points, and tank-unlock must bring
# everything back.
{ pkgs, lib, ... }:
let
  passphrase = "correct horse battery";
  media = [ "books" "documents" "games" "music" "photos" "videos" ];
  datasets = [ "tank/backup" ] ++ map (m: "tank/media/${m}") media;

  # zfs prints its prompt, then disables echo and flushes pending input, so an
  # instant answer is lost. Wait a moment before typing, like a person would.
  unlock = pkgs.writeText "unlock.exp" ''
    set timeout 60
    proc answer {prompt} {
      expect {
        $prompt { sleep 2; send "${passphrase}\r" }
        timeout { puts "timed out waiting for $prompt"; exit 1 }
        eof { puts "exited before asking for $prompt"; exit 1 }
      }
    }
    spawn tank-unlock
    answer "passphrase for 'tank/backup':"
    answer "passphrase for 'tank/media':"
    expect {
      timeout { puts "tank-unlock did not finish"; exit 1 }
      eof
    }
    exit [lindex [wait] 3]
  '';
in
{
  name = "tank-unlock";

  nodes.machine = { config, ... }: {
    imports = [ ../hosts/keeper/tank.nix ];

    networking.hostId = "deadcafe";
    boot.supportedFilesystems = [ "zfs" ];
    boot.zfs.forceImportRoot = false;
    boot.zfs.devNodes = "/dev";
    virtualisation.emptyDiskImages = [ 1024 ];
    virtualisation.memorySize = 1536;
    # The VM module replaces fileSystems, so repeat tank.nix's options here.
    virtualisation.fileSystems = lib.listToAttrs (map
      (d: lib.nameValuePair "/${d}" {
        device = d;
        fsType = "zfs";
        options = [ "noauto" "nofail" ];
      })
      datasets);

    services.openssh.enable = true;
    environment.systemPackages = [ pkgs.expect ];

    # Stand-ins for a long-running service and a timer job guarded by tank.nix
    systemd.services.jellyfin = {
      wantedBy = [ "multi-user.target" ];
      serviceConfig.ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
    };
    systemd.services.photo_organizer_import.serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.coreutils}/bin/touch /root/job-ran";
    };
  };

  testScript = ''
    machine.start()
    machine.wait_for_unit("sshd.service")

    with subtest("create an encrypted pool like keeper's"):
        machine.succeed("zpool create -O mountpoint=none tank /dev/vdb")
        for root in ["tank/backup", "tank/media"]:
            mp = "legacy" if root == "tank/backup" else "none"
            machine.succeed(
                f"echo '${passphrase}' | zfs create -o encryption=aes-256-gcm"
                f" -o keyformat=passphrase -o keylocation=prompt -o mountpoint={mp} {root}"
            )
        for m in "${toString media}".split():
            machine.succeed(f"zfs create -o mountpoint=legacy tank/media/{m}")
        machine.succeed("mkdir -p /mnt && mount -t zfs tank/media/photos /mnt && touch /mnt/marker && umount /mnt")
        machine.succeed("zpool export tank")

    machine.shutdown()
    machine.start()

    with subtest("sshd comes up while tank is locked"):
        machine.wait_for_unit("sshd.service", timeout=120)
        machine.wait_for_open_port(22)
        machine.wait_for_unit("multi-user.target", timeout=180)
        machine.fail("mountpoint -q /tank/media/photos")

    with subtest("nothing runs against the empty mount points"):
        machine.fail("systemctl is-active jellyfin.service")
        machine.fail("systemctl start photo_organizer_import.service")
        machine.fail("test -e /root/job-ran")

    with subtest("tank-unlock brings everything back"):
        machine.succeed("expect ${unlock} >&2")
        for d in "${toString datasets}".split():
            machine.succeed(f"mountpoint -q /{d}")
        machine.succeed("test -e /tank/media/photos/marker")
        machine.wait_for_unit("jellyfin.service")
        machine.succeed("systemctl start photo_organizer_import.service && test -e /root/job-ran")
  '';
}
