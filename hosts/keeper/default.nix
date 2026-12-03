{ ... }:
{
  imports = [
    ./hardware.nix
    ./system.nix
    ./tank.nix
  ];

  programs.zsh.enable = true;
}
