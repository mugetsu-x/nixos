{ lib, ... }:

{
  # precision only: sleep that ends in hibernation. While suspended, the disk
  # key is in RAM and only the lock screen protects the data. Hibernated, the
  # machine is off, RAM is in the encrypted swap, and the disk needs the PIN
  # again. Needs a RAM-sized swap inside LUKS (hosts/precision-disk.nix).

  # Closing the lid or pressing the sleep key suspends; after 30 minutes the
  # laptop wakes by itself and hibernates, on mains power too. With an external
  # screen attached, closing the lid does nothing (logind's default).
  services.logind.settings.Login = {
    HandleLidSwitch = "suspend-then-hibernate";
    HandleSuspendKey = "suspend-then-hibernate";
  };
  systemd.sleep.settings.Sleep.HibernateDelaySec = "30min";

  # Almost empty battery: keep the open work instead of powering off.
  services.upower.criticalPowerAction = lib.mkForce "Hibernate";
}
