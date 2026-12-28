{ config, ... }:
{
  # API keys for the brain (~/brain, see home/modules/brain.nix). One file,
  # secrets/brain.yaml, shared by every workstation that is a recipient in
  # .sops.yaml: main-pc with its machine key, the laptops with their SSH host
  # keys (sops-nix's default once sshd is on, as on home-server).
  #
  # Import this on a host only *after* enrolling it, or its activation fails to
  # decrypt. Steps are in TODO.md section 8.
  sops.gnupg.sshKeyPaths = [ ]; # age only, as on the other hosts

  sops.secrets.sport_env = {
    sopsFile = ../secrets/brain.yaml;
    # The coach's whole .env (intervals.icu + Hevy), linked to
    # ~/brain/sport/.env by home/modules/brain.nix.
    owner = config.local.user;
    mode = "0400";
  };

  sops.secrets.diet_env = {
    sopsFile = ../secrets/brain.yaml;
    # Mealie's address and Claude's API token for the diet area, linked to
    # ~/brain/diet/.env the same way.
    owner = config.local.user;
    mode = "0400";
  };

  sops.secrets.brain_env = {
    sopsFile = ../secrets/brain.yaml;
    # What no single area owns: Paperless's address and Claude's API token
    # (documents are filed from every area). Linked to ~/brain/.env.
    owner = config.local.user;
    mode = "0400";
  };
}
