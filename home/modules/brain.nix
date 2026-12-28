{
  config,
  lib,
  pkgs,
  ...
}:
let
  home = config.home.homeDirectory;

  # Keeps the brain and the work repo level across the workstations. For each
  # repo given as an argument: commit whatever changed, rebase on the remote,
  # push. Anything Claude or Walter committed with a real message is simply
  # pushed; the `sync:` commit only sweeps up what was left lying around.
  #
  # It must never leave a repo half-rebased. If two machines changed the same
  # lines, the rebase is aborted, the local commit stays where it is, and a
  # desktop notification says so, once per conflict rather than every run.
  brainSync = pkgs.writeShellApplication {
    name = "brain-sync";
    runtimeInputs = with pkgs; [
      coreutils
      git
      inetutils # hostname
      libnotify
      openssh
      util-linux # flock
    ];
    text = ''
      state="''${XDG_RUNTIME_DIR:-/tmp}/brain-sync"
      mkdir -p "$state"
      # The timer and the logout run must not overlap.
      exec 9>"$state/lock"
      flock -n 9 || exit 0

      # Give up on a dead connection within seconds. At shutdown the network
      # goes away under the logout run, and ssh on its own waits forever: that
      # held the shutdown for the unit's whole stop timeout.
      export GIT_SSH_COMMAND="ssh -o ConnectTimeout=5 -o ServerAliveInterval=2 -o ServerAliveCountMax=2"

      failed=0
      for repo in "$@"; do
        # Not cloned on this machine (yet): nothing to do, and not an error.
        [ -d "$repo/.git" ] || continue
        cd "$repo"
        name=$(basename "$repo")
        flag="$state/$name.conflict"

        # A rebase or merge someone started by hand: leave it alone.
        if [ -e .git/rebase-merge ] || [ -e .git/rebase-apply ] || [ -e .git/MERGE_HEAD ]; then
          echo "$name: a rebase or merge is in progress, skipping"
          continue
        fi

        # A detached HEAD or a branch that tracks nothing: not ours to sync.
        if ! git rev-parse --quiet --verify '@{upstream}' >/dev/null 2>&1; then
          echo "$name: current branch has no upstream, skipping"
          continue
        fi

        git add -A
        if ! git diff --cached --quiet; then
          if ! git commit --quiet -m "sync: $(hostname) $(date '+%F %H:%M')"; then
            echo "$name: commit failed, skipping" >&2
            failed=1
            continue
          fi
        fi

        # Offline, or the remote is down: the commit is safe locally, try later.
        if ! git fetch --quiet; then
          echo "$name: fetch failed, will retry"
          continue
        fi

        if ! git rebase --quiet '@{upstream}'; then
          git rebase --abort || true
          echo "$name: conflict with the remote, left for a human" >&2
          if [ ! -e "$flag" ]; then
            notify-send --urgency=critical "brain-sync: conflict in $name" \
              "Two machines changed the same lines. Run 'git pull --rebase' in $repo and resolve it." || true
            touch "$flag"
          fi
          failed=1
          continue
        fi
        rm -f "$flag"

        if [ -n "$(git rev-list '@{upstream}..HEAD')" ]; then
          git push --quiet || echo "$name: push failed, will retry"
        fi
      done
      exit "$failed"
    '';
  };

  repos = [
    "${home}/brain"
    "${home}/workspace/skadii"
  ];
  syncCommand = "${brainSync}/bin/brain-sync ${lib.escapeShellArgs repos}";
in
{
  # The brain: an Obsidian vault at ~/brain (private repo mugetsu-x/brain, cloned
  # by hand once per machine). Its rules are in ~/brain/CLAUDE.md. The work repo
  # at ~/workspace/skadii is synced by the same timer. Obsidian's settings and
  # its one plugin are committed in the vault, so the app is all there is to
  # install.
  home.packages = [
    pkgs.obsidian
    brainSync
  ];

  # Uses the session's ssh-agent (gnome-keyring, modules/keyring.nix) through
  # the user manager's SSH_AUTH_SOCK, like any `git push` in a terminal.
  systemd.user.services.brain-sync = {
    Unit.Description = "Sync ~/brain and the work repo with their remotes";
    Service = {
      Type = "oneshot";
      ExecStart = syncCommand;
    };
  };

  systemd.user.timers.brain-sync = {
    Unit.Description = "Sync ~/brain and the work repo every few minutes";
    Timer = {
      OnStartupSec = "1min";
      OnUnitActiveSec = "5min";
    };
    Install.WantedBy = [ "timers.target" ];
  };

  # One last sync on logout or shutdown, so a laptop closed for the day has
  # pushed. Best effort: if the network is already gone, the next login does it.
  systemd.user.services.brain-sync-on-exit = {
    Unit.Description = "Sync ~/brain and the work repo on logout";
    Service = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.coreutils}/bin/true";
      ExecStop = syncCommand;
      # A safety net only: the script's own ssh timeouts end it well before.
      TimeoutStopSec = "15s";
    };
    Install.WantedBy = [ "default.target" ];
  };

  # The coach's API keys (intervals.icu, Hevy) come from sops:
  # modules/brain-secrets.nix decrypts them to /run/secrets/sport_env, and the
  # coach reads sport/.env, so that becomes a link. Nothing happens on a machine
  # that has no clone or is not enrolled as a sops recipient yet. `.env` is
  # gitignored in the vault, so the link itself is never committed.
  home.activation.brainSportEnv = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ -d ${lib.escapeShellArg "${home}/brain/sport"} ] && [ -e /run/secrets/sport_env ]; then
      run ln -sfn /run/secrets/sport_env ${lib.escapeShellArg "${home}/brain/sport/.env"}
    fi
  '';

  # The same for the diet area: Mealie's address and API token.
  home.activation.brainDietEnv = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ -d ${lib.escapeShellArg "${home}/brain/diet"} ] && [ -e /run/secrets/diet_env ]; then
      run ln -sfn /run/secrets/diet_env ${lib.escapeShellArg "${home}/brain/diet/.env"}
    fi
  '';

  # And for the vault as a whole: Paperless's address and API token, used from
  # every area, so the link sits at the root.
  home.activation.brainEnv = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ -d ${lib.escapeShellArg "${home}/brain"} ] && [ -e /run/secrets/brain_env ]; then
      run ln -sfn /run/secrets/brain_env ${lib.escapeShellArg "${home}/brain/.env"}
    fi
  '';

  # The work repo shows up in the vault as ~/brain/work, so Obsidian browses both
  # in one window. It stays its own repo: the vault's .gitignore lists `/work`.
  # Only where both are cloned, and never over a real file or folder of that name.
  home.activation.brainWorkLink = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    link=${lib.escapeShellArg "${home}/brain/work"}
    if [ -d ${lib.escapeShellArg "${home}/brain/.git"} ] \
      && [ -d ${lib.escapeShellArg "${home}/workspace/skadii"} ] \
      && { [ -L "$link" ] || [ ! -e "$link" ]; }; then
      run ln -sfn ${lib.escapeShellArg "${home}/workspace/skadii"} "$link"
    fi
  '';
}
