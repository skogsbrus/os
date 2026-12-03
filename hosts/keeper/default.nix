{ ... }:
{
  imports = [
    ./hardware.nix
    ./immich-2511.nix
    ./system.nix
    ./tank.nix
  ];

  programs.zsh.enable = true;
}
