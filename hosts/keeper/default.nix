{ ... }:
{
  imports = [
    ./hardware.nix
    ./immich-2511.nix
    ./system.nix
    ./tank.nix
    ./trial-boot.nix
  ];

  programs.zsh.enable = true;
}
