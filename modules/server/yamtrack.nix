{ config, ... }:
let
  port = 8000;
  redisPort = 6380;
in
{
  # Yamtrack (nas/build/issues/22): the log and the backlog of what was
  # watched, read and played. Everything is entered by hand or imported from a
  # CSV; nothing reports to it (no Jellyfin webhook: the household's plays
  # would all land in one log).
  #
  # A container: nixpkgs has neither a package nor a module. SQLite in
  # /var/lib/yamtrack, upstream's default for a personal install.
  #
  # Registration is closed, so the account is made on the server:
  #   podman exec -it -u abc yamtrack python manage.py createsuperuser
  virtualisation.oci-containers.containers.yamtrack = {
    image = "ghcr.io/fuzzygrim/yamtrack:0.27.0";
    autoStart = true;
    # Host networking, like the rest of home-server. nginx in the image
    # listens on 8000; gunicorn behind it takes 23847.
    extraOptions = [ "--network=host" ];
    volumes = [ "/var/lib/yamtrack:/yamtrack/db" ];
    environment = {
      TZ = "Europe/Vienna";
      REDIS_URL = "redis://127.0.0.1:${toString redisPort}";
      REGISTRATION = "False";
      # Seconds a browser login lasts: a year. The default is 14 days.
      SESSION_COOKIE_AGE = toString (365 * 24 * 60 * 60);
    };
    environmentFiles = [ config.sops.templates."yamtrack.env".path ];
  };

  # Cache and job queue. Its own instance: Immich's valkey holds 6379, and
  # sharing it would tie two unrelated services together. Nothing in it is
  # worth backing up.
  services.redis.servers.yamtrack = {
    enable = true;
    bind = "127.0.0.1";
    port = redisPort;
  };

  systemd.services.podman-yamtrack = {
    after = [ "redis-yamtrack.service" ];
    wants = [ "redis-yamtrack.service" ];
  };

  # Django's signing key. Changing it logs every browser out.
  sops.secrets.yamtrack_secret = { };
  sops.templates."yamtrack.env".content = ''
    SECRET=${config.sops.placeholder.yamtrack_secret}
  '';

  # 1000 is the image's default PUID/PGID. Its entrypoint chowns the directory
  # on start, but tmpfiles re-runs on rebuilds and must not take it back.
  systemd.tmpfiles.rules = [
    "d /var/lib/yamtrack 0755 1000 1000 -"
  ];

  # LAN and tailnet only: nothing forwards this port.
  networking.firewall.allowedTCPPorts = [ port ];
}
