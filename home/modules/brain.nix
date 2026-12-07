{ pkgs, ... }:
let
  # Phone capture for the brain vault. A note typed into a GitHub issue on the
  # vault's repo (GitHub mobile app) becomes a file in ~/brain/inbox, and the
  # issue is closed. Each note is committed on its own *before* its issue is
  # closed, so a failure in between leaves a duplicate at worst, never a loss.
  # The file name is derived from the issue alone, so two workstations importing
  # the same issue produce the same file and the commits merge cleanly.
  brainInbox = pkgs.writeShellApplication {
    name = "brain-inbox";
    runtimeInputs = with pkgs; [
      coreutils
      gh
      git
      gnused
      jq
      openssh
    ];
    text = ''
      vault="$HOME/brain"
      # Not cloned on this machine (yet): nothing to do, and not an error.
      [ -d "$vault/.git" ] || exit 0
      cd "$vault"

      issues=$(gh issue list --state open --limit 100 --json number,title,body,createdAt)
      count=$(jq length <<<"$issues")
      [ "$count" -gt 0 ] || exit 0

      for i in $(seq 0 $((count - 1))); do
        number=$(jq -r ".[$i].number" <<<"$issues")
        title=$(jq -r ".[$i].title" <<<"$issues")
        body=$(jq -r ".[$i].body // \"\"" <<<"$issues")
        date=$(jq -r ".[$i].createdAt[0:10]" <<<"$issues")
        slug=$(tr '[:upper:]' '[:lower:]' <<<"$title" | sed -E 's/[äÄ]/ae/g; s/[öÖ]/oe/g; s/[üÜ]/ue/g; s/ß/ss/g; s/[^a-z0-9]+/-/g; s/^-+|-+$//g' | cut -c1-60)
        file="inbox/$date-$number''${slug:+-$slug}.md"

        printf '# %s\n\n%s\n' "$title" "$body" >"$file"
        git add -- "$file"
        # --only: commit this note alone, whatever else is staged or half-edited.
        git commit --quiet --only -m "inbox: $title" -- "$file" || true
        gh issue close "$number" >/dev/null
        echo "imported #$number -> $file"
      done

      # Best effort. Obsidian's Git plugin pushes anyway the next time it runs.
      git pull --quiet --rebase --autostash && git push --quiet || true
    '';
  };
in
{
  # The brain: an Obsidian vault at ~/brain (private repo mugetsu-x/brain, cloned
  # by hand once per machine). Layout and rules are in ~/brain/CLAUDE.md. The
  # vault's settings and its Git plugin are committed in the vault itself, so
  # there is nothing to configure here beyond installing the app.
  home.packages = [
    pkgs.obsidian
    brainInbox
  ];

  systemd.user.services.brain-inbox = {
    Unit.Description = "Import phone notes (GitHub issues) into ~/brain/inbox";
    Service = {
      Type = "oneshot";
      ExecStart = "${brainInbox}/bin/brain-inbox";
    };
  };

  systemd.user.timers.brain-inbox = {
    Unit.Description = "Import phone notes into ~/brain/inbox";
    Timer = {
      OnStartupSec = "2min";
      OnUnitActiveSec = "30min";
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
