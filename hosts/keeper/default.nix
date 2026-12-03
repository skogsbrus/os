{ ... }:
{
  imports = [
    ./hardware.nix
    ./system.nix
    ./tank.nix
    ./trial-boot.nix
  ];

  programs.zsh.enable = true;
}
