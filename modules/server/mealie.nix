{ config, ... }:
let
  cfg = config.services.mealie;
in
{
  # Mealie: the recipes, the week's meal plan and the shopping list for the
  # brain's diet area (~/brain/diet). It is the phone screen in the kitchen and
  # in the shop; the rules and the weekly decision stay in the brain, and Claude
  # writes into Mealie through its API. Native module, SQLite: one user and a
  # few dozen recipes need no Postgres.
  #
  # First start: open http://home-server:9000 and sign in as
  # changeme@example.com / MyPassword. The setup wizard then asks for the real
  # account. Do that right away: until then anyone on the LAN can.
  services.mealie = {
    enable = true;
    port = 9000;
    settings = {
      # Links Mealie builds itself (shared recipes, notifications).
      BASE_URL = "http://home-server:${toString cfg.port}";
      # Hours a browser login lasts. The default of 48 means signing in again
      # in the shop every Saturday.
      TOKEN_TIME = 24 * 30;
    };
  };

  # LAN and tailnet only, like Paperless: nothing forwards this port.
  networking.firewall.allowedTCPPorts = [ cfg.port ];
}
