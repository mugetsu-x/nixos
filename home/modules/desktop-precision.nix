{ pkgs, ... }:
{
  # precision's half of the desktop config. wayland.nix links everything the
  # hosts share; these are the files that name the laptop's panel and inputs.
  xdg.configFile."hypr/host.conf".source = ../dotfiles/hosts/precision/hyprland.conf;
  xdg.configFile."hypr/hyprpaper.conf".source = ../dotfiles/hosts/precision/hyprpaper.conf;
  xdg.configFile."waybar/config.jsonc".source = ../dotfiles/hosts/precision/waybar.jsonc;

  # See wayland.nix for why these units restart when their files change.
  systemd.user.services.waybar.Unit.X-Restart-Triggers = [
    "${../dotfiles/hosts/precision/waybar.jsonc}"
  ];
  systemd.user.services.hyprpaper.Unit.X-Restart-Triggers = [
    "${../dotfiles/hosts/precision/hyprpaper.conf}"
  ];

  # hyprpaper.conf and hyprlock.conf both point at this path.
  home.file."Pictures/wallpapers/hole.jpeg".source = ../dotfiles/hypr/wallpapers/hole.jpeg;

  # Brightness keys and waybar's backlight module, via logind.
  home.packages = [ pkgs.brightnessctl ];
}
