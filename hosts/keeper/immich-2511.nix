# Temporary: run Immich and Postgres from NixOS 25.11 on an otherwise 26.05 system.
#
# keeper's Immich database was created with pgvecto.rs, which 26.05 removed in
# favour of VectorChord. Immich can only migrate while both extensions are
# loaded, and 25.11 is the last release that ships both. Postgres comes from
# 25.11 too, so that the extensions run in the server they were built for.
#
# Remove this file (and the nixpkgs-2511 flake input) once Immich has migrated
# and the `vectors` extension and schema have been dropped from its database.
{ lib
, pkgs
, nixpkgs-2511
, ...
}:
let
  pkgs2511 = nixpkgs-2511.legacyPackages.${pkgs.stdenv.hostPlatform.system};

  # Drop the module's `meta`: its manual chapter isn't known to the 26.05 manual,
  # which fails the build on unknown section ids.
  upstream = import "${nixpkgs-2511}/nixos/modules/services/web-apps/immich.nix";
  immichModule = lib.setFunctionArgs
    (args: removeAttrs (upstream args) [ "meta" ])
    (lib.functionArgs upstream);
in
{
  disabledModules = [ "services/web-apps/immich.nix" ];
  imports = [ immichModule ];

  services.immich = {
    package = lib.mkForce pkgs2511.immich;
    database = {
      enableVectors = true;
      enableVectorChord = true;
    };
  };

  services.postgresql.package = lib.mkForce pkgs2511.postgresql_14;
}
