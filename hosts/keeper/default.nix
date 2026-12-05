{ ... }:
{
  imports = [
    ./hardware.nix
    ./system.nix
    ./tank.nix
    ./trial-boot.nix
  ];

  programs.zsh.enable = true;

  # agenix decrypts with this post-quantum key, not the SSH host key.
  # Created by hand: age-keygen -pq -o /etc/age/host-pq.txt
  age.identityPaths = [ "/etc/age/host-pq.txt" ];
}
