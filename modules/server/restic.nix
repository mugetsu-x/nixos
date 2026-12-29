{
  config,
  lib,
  pkgs,
  ...
}:
let
  # restic (nas/build/issues/13): two legs, each a `services.restic.backups`
  # entry with a repo of its own, both pulled from the source. Never one repo
  # copied to the other place: a bad read must not land in both.
  #
  #   usb     copy #2, a disk of its own on this machine
  #   gdrive  copy #3, Google Drive through rclone
  #
  # restic encrypts both repos itself, with the same password. A repo is
  # initialised by hand, once (`restic-usb init`, `restic-gdrive init`), never
  # by a unit: an `init` against an unplugged disk would create a repo on the
  # NVMe and back up into it.
  passwordFile = config.sops.secrets.restic_password.path;

  # The USB disk is ext4 with the label `restic-usb`.
  disk = "/mnt/restic-usb";

  # Off until that disk is plugged in (ticket 13, the USB list): without it
  # the leg fails every night, and alerting.nix would report it every night.
  usbLeg = false;

  # Needs the Drive login in secrets/home-server.yaml as `rclone_conf` (ticket
  # 13, "Drive leg"): sops-nix fails the build on a declared secret that is not
  # in the file.
  driveLeg = true;

  # Everything behind NFS. Each must be a live mount before a snapshot is taken
  # (see nas-mount-guard in storage.nix).
  nasPaths = [
    "/photos"
    "/documents"
    "/files"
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
    # The H2 database is copied live as well; Suwayomi writes a Mihon-format
    # backup into backups/ every night, and that is the one to restore from.
    # The chapters are on /data and, like films, not backed up.
    "/var/lib/suwayomi"
    # SQLite, copied live like the arr apps. Yamtrack's own CSV export
    # (Settings, Export) is the second way out.
    "/var/lib/yamtrack"
    "/var/lib/enshrouded/server/savegame"
  ];

  nasGuard = lib.getExe (
    lib.findFirst (
      p: (p.name or "") == "nas-mount-guard"
    ) (throw "restic.nix needs nas-mount-guard from storage.nix") config.environment.systemPackages
  );

  # ⚠️ Not optional. An unmounted share is an empty folder: restic would
  # snapshot it, and the next prune would age out the real history.
  sourceGuard = "${nasGuard} ${lib.escapeShellArgs nasPaths}";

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
      [ -f ${disk}/repo/config ] || {
        echo "restic-usb-guard: no restic repository at ${disk}/repo" >&2; exit 1
      }
    '';
  };

  # What one leg needs besides its nightly unit: a wrapper for a shell, the
  # weekly retention and the monthly proof that the repo restores.
  mkLeg =
    {
      name,
      repository,
      # A command that fails when the repository is not where it should be.
      guard ? "true",
      env ? { },
      pruneAt,
      checkAt,
    }:
    rec {
      inherit repository;

      # The same repository and password as the nightly unit:
      # `restic-usb snapshots`, `restic-gdrive restore …`.
      wrapper = pkgs.writeShellApplication {
        name = "restic-${name}";
        runtimeInputs = [
          pkgs.restic
          pkgs.rclone
        ];
        text = ''
          export RESTIC_REPOSITORY=${repository}
          export RESTIC_PASSWORD_FILE=${passwordFile}
          export RESTIC_CACHE_DIR=/var/cache/restic-backups-${name}
          ${lib.concatStrings (lib.mapAttrsToList (k: v: "export ${k}=${lib.escapeShellArg v}\n") env)}
          exec restic "$@"
        '';
      };

      # A read of 5 % of the pack files, then a few random files per share
      # restored and compared with the originals by hash.
      check = pkgs.writeShellApplication {
        name = "restic-${name}-check";
        runtimeInputs = [
          wrapper
          pkgs.coreutils
          pkgs.jq
        ];
        text = ''
          ${guard}
          ${sourceGuard}
          restic-${name} check --read-data-subset=5%

          compared=0 failed=0
          for root in /documents/media /photos/library /files; do
            while IFS= read -r file; do
              # Deleted or replaced since the snapshot: nothing to compare with.
              [ -f "$file" ] || continue
              want=$(sha256sum < "$file")
              have=$(restic-${name} dump latest "$file" | sha256sum)
              compared=$((compared + 1))
              if [ "$want" != "$have" ]; then
                failed=$((failed + 1))
                echo "restic-${name}-check: MISMATCH $file" >&2
              fi
            done < <(restic-${name} ls latest --recursive --json "$root" \
              | jq -r 'select(.type == "file") | .path' | shuf -n 10)
          done
          echo "restic-${name}-check: $compared files restored and compared, $failed differ"
          [ "$failed" -eq 0 ]
        '';
      };

      # The nightly unit only adds (no pruneOpts). Retention is the weekly unit.
      backup = {
        inherit repository passwordFile;
        initialize = false;
        createWrapper = false; # `wrapper` above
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
        backupPrepareCommand = ''
          #!${pkgs.runtimeShell}
          set -eu
          ${sourceGuard}
          ${guard}
        '';
      };

      services = {
        # Retention 7 daily, 8 weekly, 12 monthly, 5 yearly. Its own unit and
        # its own log (`journalctl -u restic-usb-prune`): it is the one step
        # that deletes. Grouped by host only, so adding a path to the backup
        # does not start a second history that is never thinned.
        "restic-${name}-prune" = {
          description = "restic: apply retention to the ${name} repository and prune it";
          startAt = pruneAt;
          serviceConfig.Type = "oneshot";
          script = ''
            ${guard}
            ${lib.getExe wrapper} forget --group-by host \
              --keep-daily 7 --keep-weekly 8 --keep-monthly 12 --keep-yearly 5 --prune
          '';
        };

        "restic-${name}-check" = {
          description = "restic: verify the ${name} repository and restore a sample";
          startAt = checkAt;
          serviceConfig = {
            Type = "oneshot";
            ExecStart = lib.getExe check;
          };
        };
      };
    };

  usb = mkLeg {
    name = "usb";
    repository = "${disk}/repo";
    guard = lib.getExe usbGuard;
    pruneAt = "Sun 05:00";
    checkAt = "*-*-01 06:00";
  };

  # The remote `gdrive:` is defined in the rclone config from sops: Walter's
  # own OAuth client (the shared rclone one is rate-limited into uselessness)
  # with scope `drive.file`, so this machine reaches only what rclone itself
  # created in the Drive, nothing else in the account.
  gdrive = mkLeg {
    name = "gdrive";
    repository = "rclone:gdrive:restic-home-server";
    env = {
      RCLONE_CONFIG = config.sops.secrets.rclone_conf.path;
      # MiB, default 16. A quarter of the objects, which is what makes `check`
      # and `prune` tolerable against Drive's paginated, rate-limited API.
      RESTIC_PACK_SIZE = "64";
    };
    pruneAt = "Sun 07:00";
    checkAt = "*-*-02 06:00";
  };
in
{
  config = lib.mkMerge [
    { sops.secrets.restic_password = { }; }

    (lib.mkIf usbLeg {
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

      environment.systemPackages = [
        usb.wrapper
        usb.check
        usbGuard
      ];

      services.restic.backups.usb = usb.backup // {
        timerConfig = {
          OnCalendar = "03:30"; # after both database dumps
          Persistent = true;
        };
      };

      systemd.services = usb.services;
    })

    (lib.mkIf driveLeg {
      sops.secrets.rclone_conf = { };

      environment.systemPackages = [
        gdrive.wrapper
        gdrive.check
      ];

      services.restic.backups.gdrive = gdrive.backup // {
        rcloneConfigFile = config.sops.secrets.rclone_conf.path;
        timerConfig = {
          OnCalendar = "04:30";
          Persistent = true;
        };
      };

      systemd.services = gdrive.services // {
        # The module's unit has only ssh on its PATH.
        restic-backups-gdrive = {
          path = [ pkgs.rclone ];
          environment.RESTIC_PACK_SIZE = "64";
        };
      };
    })
  ];
}
