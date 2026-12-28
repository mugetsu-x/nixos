{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Photos and PDFs go to Paperless, and the inbox note carries the link. Off
  # only because the token is missing: the wait for restic (13) was dropped on
  # 2026-12-28 (Walter); the photo stays on the phone until the restore drill
  # has passed. To switch on: put a Paperless API token
  # into sops as `paperless_api_token` (Paperless → My Profile → API token),
  # then set this to true.
  documents = false;
in
{
  # Phone capture for the brain (TODO.md section 8): a Telegram bot that writes
  # each text Walter sends it into the vault's inbox/ and pushes. Capture only:
  # it runs no commands and answers nobody else. Long polling, so no open port.
  #
  # Its clone in /var/lib/brain-inbox is disposable, GitHub has everything once
  # it is pushed: nothing for 13 to back up.
  systemd.services.brain-inbox = {
    description = "Telegram capture into the brain's inbox";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    # A long outage must not end in start-limit-hit.
    startLimitIntervalSec = 0;
    path = [
      pkgs.git
      pkgs.openssh
    ];
    environment = {
      BRAIN_REMOTE = "git@github.com:mugetsu-x/brain.git";
      # %d is the credentials directory.
      GIT_SSH_COMMAND = "ssh -i %d/deploy_key -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=20";
      GIT_AUTHOR_NAME = "brain-inbox";
      GIT_AUTHOR_EMAIL = "brain-inbox@home-server";
      GIT_COMMITTER_NAME = "brain-inbox";
      GIT_COMMITTER_EMAIL = "brain-inbox@home-server";
      HOME = "%S/brain-inbox";
    };
    serviceConfig = {
      ExecStart = "${pkgs.python3}/bin/python3 ${./brain-inbox.py}";
      Restart = "always";
      RestartSec = 30;
      DynamicUser = true;
      StateDirectory = "brain-inbox";
      StateDirectoryMode = "0700";
      LoadCredential = [
        "token:${config.sops.secrets.telegram_bot_token.path}"
        "user_id:${config.sops.secrets.telegram_user_id.path}"
        "deploy_key:${config.sops.secrets.brain_deploy_key.path}"
      ]
      ++ lib.optional documents "paperless_token:${config.sops.secrets.paperless_api_token.path}";
      ProtectHome = true;
      PrivateDevices = true;
      ProtectKernelTunables = true;
      ProtectControlGroups = true;
      CapabilityBoundingSet = "";
    };
  };

  # The deploy key opens the brain repo only, with write access (GitHub → brain →
  # Settings → Deploy keys, "home-server inbox bot"). The user id is the one
  # Telegram account the bot listens to.
  sops.secrets = {
    telegram_bot_token.restartUnits = [ "brain-inbox.service" ];
    telegram_user_id.restartUnits = [ "brain-inbox.service" ];
    brain_deploy_key.restartUnits = [ "brain-inbox.service" ];
  }
  // lib.optionalAttrs documents {
    paperless_api_token.restartUnits = [ "brain-inbox.service" ];
  };

  programs.ssh.knownHosts."github.com".publicKey =
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl";
}
