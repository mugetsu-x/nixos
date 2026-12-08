{ ... }:
{
  # The laptops. Some networks block outbound port 22, so git over SSH to
  # github.com hangs. GitHub serves the same SSH endpoint on ssh.github.com:443.
  # HostKeyAlias makes ssh verify against the existing `github.com` known_hosts
  # entry (same host keys) instead of prompting for `[ssh.github.com]:443`.
  # Remotes stay `git@github.com:…` — nothing per-repo changes.
  programs.ssh = {
    enable = true;
    # Opt out of home-manager's legacy default block (deprecated); set only
    # what is needed here.
    enableDefaultConfig = false;
    settings."github.com" = {
      HostName = "ssh.github.com";
      Port = 443;
      User = "git";
      HostKeyAlias = "github.com";
    };
  };
}
