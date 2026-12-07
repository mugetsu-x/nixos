{ ... }:

{
  # precision's whole disk, declared. nixos-anywhere (or `disko --mode
  # destroy,format,mount`) creates exactly this, so a reinstall needs no
  # hand-partitioning and every laptop built from this file is laid out alike.
  # After install, the same file generates fileSystems, swapDevices, the LUKS
  # device and boot.resumeDevice, so there is no separate hardware list of them.
  #
  #   nvme0n1
  #   ├─ ESP     1 GiB  vfat   /boot   (kernels + initrd, the only clear text)
  #   └─ crypted rest   LUKS2
  #      └─ LVM vg "pool"
  #         ├─ swap  = RAM size   hibernation target
  #         └─ root  rest         btrfs: /, /home, /nix, /var/log
  #
  # Swap is inside LUKS so a hibernation image (all of RAM) is encrypted, and
  # it is an LV rather than a btrfs swapfile because resuming from a swapfile
  # needs a physical offset that changes if the file is ever recreated.
  disko.devices = {
    disk.main = {
      type = "disk";
      device = "/dev/nvme0n1";
      content = {
        type = "gpt";
        partitions = {
          ESP = {
            size = "1G";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot";
              mountOptions = [ "umask=0077" ];
            };
          };
          crypted = {
            size = "100%";
            content = {
              type = "luks";
              name = "cryptroot";
              # Read only while formatting: nixos-anywhere copies the
              # passphrase here (`--disk-encryption-keys /tmp/disk.key ...`).
              # It is not part of the installed system.
              passwordFile = "/tmp/disk.key";
              # TRIM through to the NVMe, as on xps13. Leaks which blocks are
              # free, not what is in them.
              settings.allowDiscards = true;
              content = {
                type = "lvm_pv";
                vg = "pool";
              };
            };
          };
        };
      };
    };

    lvm_vg.pool = {
      type = "lvm_vg";
      lvs = {
        swap = {
          size = "64G";
          content = {
            type = "swap";
            resumeDevice = true;
          };
        };
        root = {
          size = "100%FREE";
          content = {
            type = "btrfs";
            extraArgs = [ "-f" ];
            # Subvolumes, so / can be snapshotted or rolled back without
            # touching /home, and /var/log (later: audit logs) survives either.
            subvolumes =
              let
                opts = [
                  "compress=zstd"
                  "noatime"
                ];
              in
              {
                "/root" = {
                  mountpoint = "/";
                  mountOptions = opts;
                };
                "/home" = {
                  mountpoint = "/home";
                  mountOptions = opts;
                };
                "/nix" = {
                  mountpoint = "/nix";
                  mountOptions = opts;
                };
                "/log" = {
                  mountpoint = "/var/log";
                  mountOptions = opts;
                };
              };
          };
        };
      };
    };
  };
}
