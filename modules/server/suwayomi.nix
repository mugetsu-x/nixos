{ ... }:
let
  port = 4567;
  # Inside the container. The image fixes both paths; neither is configurable.
  dataDir = "/home/suwayomi/.local/share/Tachidesk";
  library = "/data/media/manga";
in
{
  # Suwayomi-Server (nas/build/issues/21): downloads manga and is the library
  # the Kindle reads from. KOReader on the jailbroken Paperwhite browses
  # http://home-server:4567/api/opds/v1.2 over Wi-Fi and fetches the chapters
  # it is told to; nothing is converted and nothing runs on main-pc.
  #
  # A container, not `services.suwayomi-server`: nixpkgs is stuck on 2.1
  # (July 2025), which cannot load a current extension. Sources, series and
  # schedules are set in the web UI, like the arr apps.
  virtualisation.oci-containers.containers.suwayomi = {
    image = "ghcr.io/suwayomi/suwayomi-server:v2.4.2373";
    autoStart = true;
    extraOptions = [ "--network=host" ];
    volumes = [
      # One level below the image's downloads/ folder, so a series is
      # /data/media/manga/<source>/<series>/<chapter>.cbz, with no `mangas/` in
      # between, and downloads/thumbnails stays on the NVMe.
      "${library}:${dataDir}/downloads/mangas"
      "/var/lib/suwayomi:${dataDir}"
    ];
    # ⚠️ A variable set here overwrites the web UI's value at every start. So
    # only what the rest of the setup depends on is listed.
    environment = {
      TZ = "Europe/Vienna";
      BIND_PORT = toString port;
      # KOReader reads CBZ; the default is a folder of loose images.
      DOWNLOAD_AS_CBZ = "true";
      # Keiyoushi: the extension repository Mihon uses.
      EXTENSION_STORES = builtins.toJSON [
        "https://github.com/keiyoushi/extensions/raw/repo/index.pb"
      ];
      # The web UI that ships in the image. The default fetches a newer one by
      # itself, which would leave the tag above pinning only half the app.
      WEB_UI_CHANNEL = "bundled";
    };
  };

  systemd.services.podman-suwayomi = {
    unitConfig.RequiresMountsFor = [ "/data" ];
    # podman does not create a missing bind source, it refuses to start.
    preStart = "mkdir -p ${library}";
  };

  # The image runs as uid 1000 and podman creates a missing mount point as
  # root: without the two downloads rules Suwayomi could not write its
  # thumbnails next to the mount.
  systemd.tmpfiles.rules = [
    "d /var/lib/suwayomi 0755 1000 1000 -"
    "d /var/lib/suwayomi/downloads 0755 1000 1000 -"
    "d /var/lib/suwayomi/downloads/mangas 0755 1000 1000 -"
  ];

  # LAN (the Kindle) and tailnet, no login: nothing forwards this port.
  networking.firewall.allowedTCPPorts = [ port ];
}
