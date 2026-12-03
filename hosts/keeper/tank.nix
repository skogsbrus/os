# Boot without waiting for tank's passphrases, then unlock it over SSH.
#
# Only the data pool (tank) is encrypted; the system pool (rpool) is not. By
# default NixOS asks for tank's passphrases on the console and holds back
# local-fs.target, and therefore sshd, until they're typed in.
#
# After a reboot: `ssh -t keeper tank-unlock`
{ config
, lib
, pkgs
, utils
, ...
}:
let
  mounts = [
    "/tank/backup"
    "/tank/media/books"
    "/tank/media/documents"
    "/tank/media/games"
    "/tank/media/music"
    "/tank/media/photos"
    "/tank/media/videos"
  ];
  mountUnits = map (m: "${utils.escapeSystemdPath m}.mount") mounts;

  # Long-running services that use tank. Started by tank-unlock.
  services = {
    immich-server = [ "/tank/media/photos" ];
    jellyfin = mounts;
    komga = [ "/tank/media/books" ];
    lidarr = mounts;
    macUserSetup = [ "/tank/backup" ];
    netatalk = [ "/tank/backup" ];
    nfs-server = mounts;
    paperless-consumer = [ "/tank/media/documents" "/tank/backup" ];
    paperless-scheduler = [ "/tank/media/documents" "/tank/backup" ];
    paperless-task-queue = [ "/tank/media/documents" "/tank/backup" ];
    paperless-web = [ "/tank/media/documents" "/tank/backup" ];
    radarr = mounts;
    samba-smbd = [ "/tank/backup" ];
    sonarr = mounts;
    syncthing = mounts;
    transmission = mounts;
    transmission-setup = mounts;
  };

  # Started by timers. These only need to refuse to run while tank is locked.
  # The Backblaze jobs are guarded in sys/rclone_backup.nix.
  timerJobs = {
    photo_organizer_import = [ "/tank/backup" "/tank/media/photos" ];
  };

  tank-unlock = pkgs.writeShellScriptBin "tank-unlock" ''
    set -euo pipefail
    if [ "$(id -u)" -ne 0 ]; then
      exec /run/wrappers/bin/sudo "$0" "$@"
    fi
    zfs=${config.boot.zfs.package}/bin/zfs
    systemctl=${config.systemd.package}/bin/systemctl

    "$systemctl" start zfs-import-tank.service

    for ds in $("$zfs" list -rHo encryptionroot -t filesystem tank | sort -u); do
      [ "$ds" != "-" ] || continue
      if [ "$("$zfs" get -Ho value keystatus "$ds")" != available ]; then
        "$zfs" load-key "$ds"
      fi
    done

    # Clear the failures from booting with tank locked
    "$systemctl" reset-failed
    "$systemctl" start ${lib.escapeShellArgs mountUnits}
    # At boot these rules were applied to the empty mount points
    ${config.systemd.package}/bin/systemd-tmpfiles --create --prefix=/tank || true
    "$systemctl" start tank.target
    "$systemctl" --failed --no-pager
  '';
in
{
  boot.zfs.requestEncryptionCredentials = false;

  # noauto: don't mount at boot. nofail: don't order local-fs.target after these.
  fileSystems = lib.genAttrs mounts (_: { options = [ "noauto" "nofail" ]; });

  # Without this, services would see empty directories while tank is locked.
  systemd.services = lib.mapAttrs
    (_: paths: { unitConfig.RequiresMountsFor = paths; })
    (services // timerJobs);

  systemd.targets.tank = {
    description = "Services that use the encrypted tank pool";
    requires = mountUnits;
    after = mountUnits;
    wants = map (s: "${s}.service") (lib.attrNames services);
  };

  environment.systemPackages = [ tank-unlock ];
}
