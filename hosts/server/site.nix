# Coruscnium's personal site at coruscnium.me, served by the site repo's
# serve.mjs (static files + /api/steam and /api/discord proxy endpoints).
# cloudflared routes the apex and www hostnames through Anubis (127.0.0.1:8083)
# to this loopback server. The served copy is synced from a git clone by
# `laptop-update site` (updates.nix).
{ pkgs, ... }:

{
  systemd.tmpfiles.rules = [
    "d /srv/coruscnium-site 0755 coru users -"
  ];

  services.anubis.instances.site = {
    enable = true;
    settings = {
      TARGET = "http://127.0.0.1:4173";
      BIND = "127.0.0.1:8083";
      BIND_NETWORK = "tcp";
      DIFFICULTY = 5;
      SERVE_ROBOTS_TXT = false;
      REDIRECT_DOMAINS = "coruscnium.me,www.coruscnium.me";
    };
    extraFlags = [ "-custom-real-ip-header=Cf-Connecting-Ip" ];
  };

  systemd.services.coruscnium-site = {
    description = "Coruscnium personal site";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    environment = {
      HOST = "127.0.0.1";
      PORT = "4173";
    };
    serviceConfig = {
      ExecStart = "${pkgs.nodejs}/bin/node /srv/coruscnium-site/serve.mjs";
      WorkingDirectory = "/srv/coruscnium-site";
      DynamicUser = true;
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      Restart = "on-failure";
    };
  };
}
