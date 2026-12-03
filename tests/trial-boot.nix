# An unconfirmed trial boot must reboot by itself; a confirmed or normal one
# must not.
{ lib, ... }:
{
  name = "trial-boot";

  nodes.machine = {
    imports = [ ../hosts/keeper/trial-boot.nix ];
    systemd.timers.trial-boot-fallback.timerConfig.OnBootSec = lib.mkForce "90s";
  };

  testScript = ''
    def boot_id():
        return machine.succeed("cat /proc/sys/kernel/random/boot_id").strip()

    mark = "readlink -f /run/booted-system > /var/lib/trial-boot && sync"

    machine.start(allow_reboot=True)
    machine.wait_for_unit("multi-user.target")
    first = boot_id()

    with subtest("a normal boot, or another system's marker, is left alone"):
        machine.succeed("systemctl start trial-boot-fallback.service")
        machine.succeed("echo /nix/store/other > /var/lib/trial-boot")
        machine.succeed("systemctl start trial-boot-fallback.service")
        machine.sleep(5)
        assert boot_id() == first

    with subtest("an unconfirmed trial reboots when the timer runs out"):
        machine.succeed(mark)
        machine.wait_for_console_text("reboot: Restarting system")
        machine.connected = False
        machine.connect()
        machine.wait_for_unit("multi-user.target")
        second = boot_id()
        assert second != first
        machine.fail("test -e /var/lib/trial-boot")

    with subtest("a confirmed trial keeps running"):
        machine.succeed(mark)
        machine.succeed("trial-confirm")
        machine.wait_until_succeeds(
            "test -n \"$(systemctl show -P LastTriggerUSec trial-boot-fallback.timer)\"", timeout=180
        )
        machine.sleep(10)
        assert boot_id() == second
  '';
}
