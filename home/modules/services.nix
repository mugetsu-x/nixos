{ pkgs, ... }:

let
  # Keeps every *trusted* paired device connected whenever it is in range: a
  # loop, not a one-shot at login, so a headset switched on later or a resume
  # from suspend is picked up within 30s. Opt a device in with
  # `bluetoothctl trust <mac>`, out with `untrust`. Skips the round while the
  # adapter is powered off, so turning Bluetooth off in blueman sticks.
  btAutoconnect = pkgs.writeShellScript "bt-autoconnect.sh" ''
    set -uo pipefail
    btctl=${pkgs.bluez}/bin/bluetoothctl
    while true; do
      if $btctl show | grep -q "Powered: yes"; then
        for mac in $($btctl devices Trusted | awk '{print $2}'); do
          if ! $btctl info "$mac" | grep -q "Connected: yes"; then
            # An out-of-range device fails after a few seconds of paging.
            timeout 15 $btctl connect "$mac" >/dev/null 2>&1 \
              && echo "Connected $mac"
          fi
        done
      fi
      sleep 30
    done
  '';
in
{
  # Clipboard history daemon
  services.cliphist.enable = true;

  # Tray automounter for removable media
  services.udiskie.enable = true;

  # Bluetooth tray applet
  services.blueman-applet.enable = true;

  # Polkit authentication agent — the GUI password prompt for privileged
  # actions (udiskie unlocking a LUKS stick, GParted, ...). Without one,
  # polkitd has nobody to ask and those requests fail silently.
  services.polkit-gnome.enable = true;

  # Auto-connect Bluetooth trusted devices. No home-manager module for this one,
  # so it stays a hand-written unit.
  systemd.user.services.bt-autoconnect = {
    Unit = {
      Description = "Auto-connect trusted Bluetooth devices";
      After = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = btAutoconnect;
      Restart = "on-failure";
      RestartSec = 10;
    };
    Install = {
      WantedBy = [ "default.target" ];
    };
  };

}
