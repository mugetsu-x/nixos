{
  config,
  pkgs,
  pkgs-unstable,
  nix-claude-code,
  ...
}:
let
  # main-pc's key, the same one home-server and xps13 trust.
  mainPcKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILUtqoLVMp0/T2rk+2UFX43a5qtEotXDBLFdYGB1Nzly walter@pariggers.com";
in
{
  # The work laptop, Dell Precision 7680, and the base for the hardening demo
  # (TODO.md section 7). Starts as xps13's desktop, plus Zed, which xps13
  # cannot run. Hardening lands in its own modules on top of this.
  imports = [
    ./precision-hardware.nix
    ./precision-disk.nix
    ../modules/base.nix
    ../modules/common.nix
    ../modules/hyprland.nix
    ../modules/login.nix
    ../modules/laptop.nix
    ../modules/nix-tools.nix
    ../modules/keyring.nix
    ../modules/secure-boot.nix
    ../modules/hibernate.nix
    ../modules/brain-secrets.nix
  ];
  networking.hostName = "precision";
  # Compatibility marker for a fresh 26.05 install, not a version to "update".
  system.stateVersion = "26.05";

  # The work account, not rennsemml. See local.user in modules/base.nix.
  local.user = "wparigger";

  # Disk unlock with the TPM and a PIN (systemd in stage 1 does it). The TPM
  # releases the key only for the right PIN, on this machine, with Secure Boot
  # in its enrolled state (PCR 7), and it rate-limits guessing. Without a TPM
  # slot, or after several wrong PINs, it asks for a passphrase or the recovery
  # key instead. Enrolled by hand, once per install:
  #   D=/dev/disk/by-partlabel/disk-main-crypted
  #   systemd-cryptenroll --recovery-key $D
  #   systemd-cryptenroll --tpm2-device=auto --tpm2-with-pin=yes --tpm2-pcrs=7 $D
  # Changing the Secure Boot keys or dbx changes PCR 7: unlock with the recovery
  # key, then run the last line again with `--wipe-slot=tpm2` added.
  boot.initrd.systemd.enable = true;
  boot.initrd.luks.devices.cryptroot.crypttabExtraOpts = [ "tpm2-device=auto" ];

  # Two separate questions at boot: the PIN unlocks the machine, the password
  # identifies the person.
  local.autologin = false;

  # Key-only SSH from main-pc, as on xps13: for installing (nixos-anywhere)
  # and helping from there. To be narrowed or removed by the hardening work.
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "prohibit-password";
    };
  };
  users.users.root.openssh.authorizedKeys.keys = [ mainPcKey ];
  users.users.${config.local.user}.openssh.authorizedKeys.keys = [ mainPcKey ];

  # Firmware (BIOS, Thunderbolt, NVMe, dock) updates from LVFS, where Dell
  # publishes them: `fwupdmgr refresh && fwupdmgr update`.
  services.fwupd.enable = true;
  # Thunderbolt device manager (`boltctl list`). The firmware runs at security
  # level "none" with IOMMU DMA protection on, so docks work without enrolling.
  services.hardware.bolt.enable = true;

  home-manager.backupFileExtension = "hm-bak";
  home-manager.useGlobalPkgs = true;
  home-manager.useUserPackages = true;
  # Zed comes from unstable (see home/modules/zed.nix), as on main-pc.
  home-manager.extraSpecialArgs = { inherit pkgs-unstable; };
  home-manager.users.${config.local.user} = import ../home/precision.nix;

  environment.systemPackages = [
    nix-claude-code.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];
}
