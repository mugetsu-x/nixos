{
  config,
  lib,
  pkgs,
  ...
}:
let
  # restic (nas/build/issues/13), the USB leg: copy #2 of the 3-2-1, a nightly
  # pull onto a disk of its own on this machine. The Drive leg and the rotated
  # SSD are further `services.restic.backups` entries, each with its own repo.
  #
  # The disk is ext4 with the label `restic-usb`; restic encrypts the repo
  # itself. The repo is initialised by hand, once (`restic-usb init`), never by
  # the unit: an `init` against an unplugged disk would create a repo on the
  # NVMe and back up into it.
  disk = "/mnt/restic-usb";
  repo = "${disk}/repo";
  passwordFile = config.sops.secrets.restic_password.path;

  # Everything behind NFS. Each must be a live mount before a snapshot is taken
  # (see nas-mount-guard in storage.nix). Add the `files` share here once it
  # exists.
  nasPaths = [
    "/photos"
    "/documents"
  ];

  # App state on the NVMe that the flake cannot rebuild. Postgres never as
  # files: Paperless is dumped to /var/backup/postgresql at 01:15, Immich into
  # /photos/backups at 02:00. The arr apps' SQLite files are copied live, which
  # can catch them mid-write; each app also zips a consistent copy into its own
  # Backups/ folder every week, and that is the one to restore from.
  statePaths = [
    "/var/backup/postgresql"
    "/var/lib/paperless"
    # DynamicUser: /var/lib/mealie is only a link to this. SQLite copied live,
    # like the arr apps.
    "/var/lib/private/mealie"
    "/var/lib/radarr"
    "/var/lib/sonarr"
    "/var/lib/prowlarr"
    "/var/lib/sabnzbd"
    "/var/lib/seerr"
    "/var/lib/jellyfin"
    "/var/lib/enshrouded/server/savegame"
  ];

  nasGuard = lib.getExe (
    lib.findFirst (p: (p.name or "") == "nas-mount-guard") (throw "restic.nix needs nas-mount-guard from storage.nix")
      config.environment.systemPackages
  );

  # Without the disk, ${disk} is an empty folder on the NVMe.
  usbGuard = pkgs.writeShellApplication {
    name = "restic-usb-guard";
    runtimeInputs = [
      pkgs.util-linux
      pkgs.coreutils
    ];
    text = ''
      # Touching the path triggers the automount. No disk: it fails after the
      # device timeout instead of reading the folder underneath.
      timeout 60 stat -t ${disk}/. >/dev/null 2>&1 || {
        echo "restic-usb-guard: ${disk} unreachable, is the disk plugged in?" >&2; exit 1
      }
      findmnt -rn -t ext4 --mountpoint ${disk} >/dev/null || {
        echo "restic-usb-guard: ${disk} is not the mounted backup disk" >&2; exit 1
      }
      [ -f ${repo}/config ] || {
        echo "restic-usb-guard: no restic repository at ${repo}" >&2; exit 1
      }
    '';
  };

  # The same repository and password as the nightly unit, for the units below
  # and for a shell: `restic-usb snapshots`, `restic-usb restore …`.
  resticUsb = pkgs.writeShellApplication {
    name = "restic-usb";
    runtimeInputs = [ pkgs.restic ];
    text = ''
      export RESTIC_REPOSITORY=${repo}
      export RESTIC_PASSWORD_FILE=${passwordFile}
      export RESTIC_CACHE_DIR=/var/cache/restic-backups-usb
      exec restic "$@"
    '';
  };

  # Proof that the repo restores: a read of 5 % of the pack files, then a few
  # random files per share restored and compared with the originals by hash.
  check = pkgs.writeShellApplication {
    name = "restic-usb-check";
    runtimeInputs = [
      resticUsb
      usbGuard
      pkgs.coreutils
      pkgs.jq
    ];
    text = ''
      restic-usb-guard
      ${nasGuard} ${lib.escapeShellArgs nasPaths}
      restic-usb check --read-data-subset=5%

      compared=0 failed=0
      for root in /documents/media /photos/library; do
        while IFS= read -r file; do
          # Deleted or replaced since the snapshot: nothing to compare with.
          [ -f "$file" ] || continue
          want=$(sha256sum < "$file")
          have=$(restic-usb dump latest "$file" | sha256sum)
          compared=$((compared + 1))
          if [ "$want" != "$have" ]; then
            failed=$((failed + 1))
            echo "restic-usb-check: MISMATCH $file" >&2
          fi
        done < <(restic-usb ls latest --recursive --json "$root" \
          | jq -r 'select(.type == "file") | .path' | shuf -n 10)
      done
      echo "restic-usb-check: $compared files restored and compared, $failed differ"
      [ "$failed" -eq 0 ]
    '';
  };
in
{
  fileSystems.${disk} = {
    device = "/dev/disk/by-label/restic-usb";
    fsType = "ext4";
    options = [
      "noauto"
      "nofail"
      "noatime"
      "x-systemd.automount"
      "x-systemd.device-timeout=20s"
      # Unmounted when idle, so the disk can spin down and survives an unplug.
      "x-systemd.idle-timeout=10min"
    ];
  };

  sops.secrets.restic_password = { };

  environment.systemPackages = [
    resticUsb
    usbGuard
    check
  ];

  services.restic.backups.usb = {
    repository = repo;
    inherit passwordFile;
    initialize = false;
    createWrapper = false; # `restic-usb` above is the wrapper
    paths = nasPaths ++ statePaths;
    exclude = [
      # Immich regenerates both from the library.
      "/photos/thumbs"
      "/photos/encoded-video"
      "/var/lib/*/logs"
      "/var/lib/*/logs.db*"
      "/var/lib/*/MediaCover"
      "/var/lib/*/Sentry"
      "/var/lib/sabnzbd/Downloads" # incomplete downloads
      "/var/lib/jellyfin/config/log"
      "/var/lib/paperless/log"
    ];
    extraBackupArgs = [ "--exclude-caches" ];
    # ⚠️ Not optional. An unmounted share is an empty folder: restic would
    # snapshot it, and the next prune would age out the real history.
    backupPrepareCommand = ''
      #!${pkgs.runtimeShell}
      set -eu
      ${nasGuard} ${lib.escapeShellArgs nasPaths}
      ${lib.getExe usbGuard}
    '';
    # No pruneOpts: the nightly unit only adds. Retention is the weekly unit.
    timerConfig = {
      OnCalendar = "03:30"; # after both database dumps
      Persistent = true;
    };
  };

  # Retention 7 daily, 8 weekly, 12 monthly, 5 yearly. Its own unit and its own
  # log (`journalctl -u restic-usb-prune`): it is the one step that deletes.
  # Grouped by host only, so adding a path to the backup does not start a
  # second history that is never thinned.
  systemd.services.restic-usb-prune = {
    description = "restic: apply retention to the USB repository and prune it";
    startAt = "Sun 05:00";
    serviceConfig.Type = "oneshot";
    script = ''
      ${lib.getExe usbGuard}
      ${lib.getExe resticUsb} forget --group-by host \
        --keep-daily 7 --keep-weekly 8 --keep-monthly 12 --keep-yearly 5 --prune
    '';
  };

  systemd.services.restic-usb-check = {
    description = "restic: verify the USB repository and restore a sample";
    startAt = "*-*-01 06:00";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = lib.getExe check;
    };
  };
}
