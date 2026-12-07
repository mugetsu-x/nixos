{ lib, pkgs, ... }:

{
  # Secure Boot with the machine's own keys (lanzaboote, imported per host in
  # flake.nix). Every rebuild signs the boot loader and each generation's boot
  # stub; the stub carries the hashes of its kernel and initrd. With the
  # firmware enforcing it, a modified /boot (the only unencrypted partition)
  # no longer boots.
  #
  # One-time setup per machine, in this order:
  #   1. `sbctl create-keys` as root, *before* the first rebuild with this
  #      module: signing fails without keys.
  #   2. Rebuild; `sbctl verify` should show the loader and stubs as signed.
  #      (Kernels and initrds under EFI/nixos show as unsigned. That is right:
  #      they are checked by hash.)
  #   3. Firmware setup: put Secure Boot into setup mode / delete the PK.
  #      Delete only the PK: "delete all keys" also drops dbx, the revocation
  #      list. On the Precision: Expert Key Management, Custom Mode on (and it
  #      stays on).
  #   4. `sbctl enroll-keys --microsoft --firmware-builtin`, then turn Secure
  #      Boot on. If it complains about immutable files, `chattr -i` the ones
  #      it names (chattr is in e2fsprogs, not installed on a btrfs system).
  #      Microsoft's keys stay because option ROMs (the NVIDIA GPU) are signed
  #      with them, the vendor's for its own tools.
  #
  # The private keys are in /var/lib/sbctl, root-only on the encrypted disk.
  # They are not in this repo, and a reinstall means new keys and steps 1-4
  # (leave this module out for the nixos-anywhere run, or it fails at signing).
  # Secure Boot is only worth something with a firmware admin password set.
  boot.loader.systemd-boot.enable = lib.mkForce false;
  # No editing of the kernel command line from the boot menu
  # (`init=/bin/sh` would be a root shell).
  boot.loader.systemd-boot.editor = false;
  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl";
  };

  # fwupd keeps working: lanzaboote signs its EFI program too and starts it
  # without shim.
  environment.systemPackages = [ pkgs.sbctl ];
}
