{ config, pkgs, ... }:

{
  # Dell Precision 7680: i9-13950HX, 64 GB, 1 TB WD SN770, Intel UHD + NVIDIA
  # RTX 3500 Ada, Intel Wi-Fi + I219-LM Ethernet, 16" 1920x1200 panel, no touch.
  # Kernel modules as `nixos-generate-config` detected them (2026-12-07), plus
  # vmd. Filesystems, LUKS and swap come from precision-disk.nix.
  boot.initrd.availableKernelModules = [
    "xhci_pci"
    "thunderbolt"
    "nvme"
    "usb_storage"
    "sd_mod"
    "rtsx_pci_sdmmc"
    # Not needed today: the NVMe is attached directly. If the firmware is ever
    # switched to Intel VMD ("RAID On"), the disk is only visible through this.
    "vmd"
  ];
  boot.kernelModules = [ "kvm-intel" ];

  hardware.cpu.intel.updateMicrocode = true;

  # Hybrid graphics. The panel (eDP-1) is on the Intel GPU and the desktop runs
  # there. The NVIDIA GPU has DP and HDMI outputs of its own, so its driver is
  # needed for external monitors too, not only for `nvidia-offload <program>`.
  # modules/nvidia.nix is not used: it makes NVIDIA the main GPU and pins a
  # driver for a game.
  services.xserver.videoDrivers = [
    "modesetting"
    "nvidia"
  ];
  hardware.nvidia = {
    package = config.boot.kernelPackages.nvidiaPackages.stable;
    open = true;
    modesetting.enable = true;
    nvidiaSettings = false;
    # Saves video memory across suspend and hibernation.
    powerManagement.enable = true;
    prime = {
      intelBusId = "PCI:0:2:0";
      nvidiaBusId = "PCI:1:0:0";
      offload.enable = true;
      offload.enableOffloadCmd = true;
    };
  };

  # Hardware video decoding on the Intel GPU (Gen 12: the iHD driver).
  hardware.graphics.extraPackages = [ pkgs.intel-media-driver ];
  environment.sessionVariables.LIBVA_DRIVER_NAME = "iHD";
}
