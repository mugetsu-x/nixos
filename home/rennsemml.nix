{ config, pkgs, ... }:

{
  home.username = "rennsemml";
  home.homeDirectory = "/home/rennsemml";
  home.stateVersion = "25.05";

  imports = [
    ./modules/packages.nix
    ./modules/shell.nix
    ./modules/wayland.nix
    ./modules/desktop-main-pc.nix
    ./modules/services.nix
    ./modules/neovim.nix
    ./modules/chrome.nix
    ./modules/swayimg.nix
    ./modules/media.nix
    ./modules/office.nix
    ./modules/dolphin.nix
    ./modules/theme.nix
    ./modules/pwas.nix
    ./modules/gaming.nix
    ./modules/cli.nix
    ./modules/dev.nix
    ./modules/azure.nix
    ./modules/zed.nix
    ./modules/claude.nix
    ./modules/brain.nix
  ];
}
