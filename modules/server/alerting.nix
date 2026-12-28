{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Alerting (nas/build/issues/14), two halves.
  #
  #   failure   a watched unit fails: a Telegram message the same minute,
  #             through the bot brain-inbox already runs.
  #   dead man  a watched unit succeeds: a ping to healthchecks.io, which
  #             raises the alarm when a ping does not come. The only half that
  #             notices a job that never ran, or a server that is off.

  # Needs the project's ping key in secrets/home-server.yaml as
  # `healthchecks_ping_key` (ticket 14): sops-nix fails the build on a declared
  # secret that is not in the file.
  deadMan = true;

  # Every restic leg brings its three units, so a leg switched on in
  # restic.nix is watched without a change here.
  watched =
    lib.concatMap (leg: [
      "restic-backups-${leg}"
      "restic-${leg}-prune"
      "restic-${leg}-check"
    ]) (lib.attrNames config.services.restic.backups)
    ++ [ "postgresqlBackup-paperless" ];

  # curl reads the URL from stdin, so no token shows up in a process list.
  notifyFailure = pkgs.writeShellApplication {
    name = "notify-failure";
    runtimeInputs = [
      pkgs.curl
      pkgs.systemd
      pkgs.coreutils
    ];
    text = ''
      unit=$1
      log=$(journalctl -u "$unit" -n 8 --no-pager -o cat | tail -c 1200)
      printf 'url = "https://api.telegram.org/bot%s/sendMessage"\n' \
        "$(cat "$CREDENTIALS_DIRECTORY/token")" \
        | curl -fsS --max-time 30 --retry 5 --retry-all-errors -o /dev/null -K - \
          --data-urlencode "chat_id=$(cat "$CREDENTIALS_DIRECTORY/user_id")" \
          --data-urlencode "text=home-server: $unit failed

      $log"
    '';
  };

  # One check per unit, named after it and created by its first ping.
  pingSuccess = pkgs.writeShellApplication {
    name = "ping-success";
    runtimeInputs = [
      pkgs.curl
      pkgs.coreutils
    ];
    text = ''
      slug=$1
      printf 'url = "https://hc-ping.com/%s/home-server-%s?create=1"\n' \
        "$(cat "$CREDENTIALS_DIRECTORY/ping_key")" "''${slug,,}" \
        | curl -fsS --max-time 30 --retry 5 --retry-all-errors -o /dev/null -K -
    '';
  };
in
{
  config = lib.mkMerge [
    {
      systemd.services = {
        "notify-failure@" = {
          description = "Telegram: %i failed";
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${lib.getExe notifyFailure} %i";
            LoadCredential = [
              "token:${config.sops.secrets.telegram_bot_token.path}"
              "user_id:${config.sops.secrets.telegram_user_id.path}"
            ];
          };
        };
      }
      // lib.genAttrs watched (_: {
        unitConfig.OnFailure = [ "notify-failure@%n.service" ];
      });
    }

    (lib.mkIf deadMan {
      sops.secrets.healthchecks_ping_key = { };

      systemd.services = {
        "ping-success@" = {
          description = "healthchecks.io: %i succeeded";
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${lib.getExe pingSuccess} %i";
            LoadCredential = [ "ping_key:${config.sops.secrets.healthchecks_ping_key.path}" ];
          };
        };

        # The server itself: no ping for a while means it is off or offline.
        ping-alive = {
          description = "healthchecks.io: home-server is up";
          startAt = "*:0/10";
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${lib.getExe pingSuccess} alive";
            LoadCredential = [ "ping_key:${config.sops.secrets.healthchecks_ping_key.path}" ];
          };
        };
      }
      // lib.genAttrs watched (_: {
        unitConfig.OnSuccess = [ "ping-success@%N.service" ];
      });
    })
  ];
}
