{ ... }:

{
  # home-manager entrypoint for precision, the work laptop: xps13's
  # set plus Zed. home.username and home.homeDirectory are not set here: the
  # NixOS module fills them in from the account in local.user (hosts/precision.nix).
  # Compatibility marker for a fresh 26.05 install, not a version to "update".
  home.stateVersion = "26.05";

  imports = [
    ./modules/packages.nix
    ./modules/shell.nix
    ./modules/wayland.nix
    ./modules/desktop-precision.nix
    ./modules/services.nix
    ./modules/neovim.nix
    ./modules/chrome.nix
    ./modules/swayimg.nix
    ./modules/media.nix
    ./modules/office.nix
    ./modules/dolphin.nix
    ./modules/theme.nix
    ./modules/pwas.nix
    ./modules/cli.nix
    ./modules/dev.nix
    ./modules/azure.nix
    ./modules/zed.nix
    ./modules/claude.nix
    ./modules/brain.nix
    ./modules/ssh-github-443.nix
  ];
}
