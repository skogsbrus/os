# Safety net for trying out a new system on a machine nobody can reach.
#
# scripts/keeper-trial-boot.sh boots a new system exactly once, with the old one
# still the default. This module is the new system's half: unless someone logs
# in and runs `trial-confirm` in time, or if boot fails, it reboots, which
# returns to the old system. It does nothing on a normal boot.
{ pkgs, ... }:
let
  # Written by keeper-trial-boot.sh: the store path of the system on trial
  marker = "/var/lib/trial-boot";

  trial-confirm = pkgs.writeShellScriptBin "trial-confirm" ''
    set -euo pipefail
    if [ "$(id -u)" -ne 0 ]; then
      exec /run/wrappers/bin/sudo "$0" "$@"
    fi
    rm -f ${marker}
    echo "Confirmed: this boot will keep running."
    echo "The next reboot still goes to the default entry:"
    grep '^default' /boot/loader/loader.conf || true
  '';
in
{
  environment.systemPackages = [ trial-confirm ];

  # No default dependencies, so this works even if the rest of boot gets stuck.
  systemd.timers.trial-boot-fallback = {
    description = "Deadline for confirming a trial boot";
    wantedBy = [ "sysinit.target" ];
    unitConfig.DefaultDependencies = false;
    timerConfig = {
      OnBootSec = "30min";
      AccuracySec = "1s";
    };
  };
  systemd.services.trial-boot-fallback = {
    description = "Reboot out of an unconfirmed trial boot";
    unitConfig.DefaultDependencies = false;
    serviceConfig.Type = "oneshot";
    script = ''
      [ -e ${marker} ] || exit 0
      [ "$(cat ${marker})" = "$(readlink -f /run/booted-system)" ] || exit 0
      echo "Trial boot was not confirmed, rebooting into the default system"
      rm -f ${marker}
      systemctl --no-block reboot
    '';
  };

  # There's no console to use an emergency shell on: reboot if early boot fails
  # or the kernel panics, and carry on to sshd if something later does.
  boot.kernelParams = [ "boot.panic_on_fail" "panic=30" ];
  systemd.enableEmergencyMode = false;

  # Let the hardware watchdog reset the machine if the system hangs
  systemd.settings.Manager.RuntimeWatchdogSec = "60s";
}
