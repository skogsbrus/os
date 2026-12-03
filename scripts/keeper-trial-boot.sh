#!/usr/bin/env bash
# Boot a new system on keeper once, keeping the running one as the default.
# Run on keeper, as a normal user, from a checkout of the config to try.
# Doesn't reboot; see hosts/keeper/trial-boot.nix for what happens afterwards.
set -euo pipefail

profile=/nix/var/nix/profiles/system
marker=/var/lib/trial-boot
die() { echo "error: $*" >&2; exit 1; }
generation() { readlink "$profile" | sed -n 's/^system-\([0-9]*\)-link$/\1/p'; }

[ "$(hostname)" = keeper ] || die "this isn't keeper"
[ "$(id -u)" -ne 0 ] || die "run this as your normal user"

old=$(readlink -f "$profile")
old_gen=$(generation)
[ -n "$old_gen" ] || die "can't tell which generation $profile points to"
[ "$old" = "$(readlink -f /run/booted-system)" ] || die "the default system isn't the one that's running"
[ -x "$old/sw/bin/tank-unlock" ] || die "the running system can't boot unattended, so it's no use as a fallback"

echo "Building..."
new=$(nix --extra-experimental-features 'nix-command flakes' build --no-link --print-out-paths \
  .#nixosConfigurations.keeper.config.system.build.toplevel)
[ "$new" != "$old" ] || die "that's the system that's already running"
[ -x "$new/sw/bin/tank-unlock" ] || die "the new system has no tank-unlock"
[ -e "$new/etc/systemd/system/sysinit.target.wants/trial-boot-fallback.timer" ] || die "the new system has no fallback timer"

# Register the new generation, then immediately make the old one current again.
# Its own tools then write the boot entries, so it stays the default and the
# boot loader isn't upgraded to the new system's version.
restore() { sudo nix-env -p "$profile" --switch-generation "$old_gen"; }
trap restore EXIT
sudo nix-env -p "$profile" --set "$new"
new_gen=$(generation)
restore
trap - EXIT
sudo "$old/bin/switch-to-configuration" boot

entry=nixos-generation-$new_gen.conf
grep -qx "default nixos-generation-$old_gen.conf" /boot/loader/loader.conf || die "generation $old_gen isn't the default, don't reboot"
grep -q "init=$old/init" "/boot/loader/entries/nixos-generation-$old_gen.conf" || die "the fallback entry is wrong, don't reboot"
grep -q "init=$new/init" "/boot/loader/entries/$entry" || die "the trial entry is wrong"

echo "$new" | sudo tee "$marker" >/dev/null
sudo bootctl set-oneshot "$entry"
sync

cat <<EOF

Ready. The next boot runs generation $new_gen once:
  $new
Every boot after that runs generation $old_gen:
  $old

After 'sudo reboot', log in within 30 minutes and run: trial-confirm
To call it off instead: sudo bootctl set-oneshot '' && sudo rm $marker
EOF
