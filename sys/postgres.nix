{ config
, pkgs
, lib
, ...
}:
let
  cfg = config.skogsbrus.postgres;
  inherit (lib) mkOption types mkIf mkEnableOption;

  # Temporary: copies the databases to PostgreSQL 17. From the NixOS manual,
  # "Upgrading" under PostgreSQL. Run as root before changing the package below.
  pg = config.services.postgresql;
  newPostgres = pkgs.postgresql_17.withPackages pg.extensions;
  upgrade-pg-cluster = pkgs.writeShellScriptBin "upgrade-pg-cluster" ''
    set -eux
    systemctl stop paperless-web paperless-consumer paperless-scheduler paperless-task-queue \
      immich-server immich-machine-learning miniflux authelia
    systemctl stop postgresql

    export NEWDATA="/var/lib/postgresql/${newPostgres.psqlSchema}"
    export NEWBIN="${newPostgres}/bin"

    export OLDDATA="${pg.dataDir}"
    export OLDBIN="${pg.finalPackage}/bin"

    install -d -m 0700 -o postgres -g postgres "$NEWDATA"
    cd "$NEWDATA"
    sudo -u postgres "$NEWBIN/initdb" -D "$NEWDATA" ${lib.escapeShellArgs pg.initdbArgs}

    # Immich's VectorChord extension only works when it's preloaded
    sudo -u postgres "$NEWBIN/pg_upgrade" \
      --old-datadir "$OLDDATA" --new-datadir "$NEWDATA" \
      --old-bindir "$OLDBIN" --new-bindir "$NEWBIN" \
      --new-options "-c shared_preload_libraries=${toString pg.settings.shared_preload_libraries}" \
      "$@"
  '';
in
{
  options.skogsbrus.postgres = {
    enable = mkEnableOption "postgres";

    user = mkOption {
      type = types.str;
      example = "foobar";
      description = "Admin user name";
    };

  };

  config = mkIf cfg.enable {
    environment.systemPackages = [ upgrade-pg-cluster ];

    services.postgresql = {
      enable = true;
      package = pkgs.postgresql_14;
      enableTCPIP = false;
      authentication = pkgs.lib.mkForce ''
        # Generated file; do not edit!
        # TYPE  DATABASE        USER            ADDRESS                 METHOD
        local   all             all                                     trust
        host    all             all             127.0.0.1/32            trust
        host    all             all             ::1/128                 trust
      '';
      initialScript = pkgs.writeText "backend-initScript" ''
        CREATE ROLE ${cfg.user} WITH LOGIN PASSWORD 'postgres' CREATEDB;
        CREATE DATABASE ${cfg.user};
        GRANT ALL PRIVILEGES ON DATABASE ${cfg.user} TO ${cfg.user};
      '';
    };
  };
}
