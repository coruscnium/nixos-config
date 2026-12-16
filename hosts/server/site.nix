# Coruscnium's personal site at coruscnium.me, served by the site repo's
# serve.mjs (static files + /api/steam and /api/discord proxy endpoints).
# Desktop rsyncs the repo to /srv/coruscnium-site; cloudflared routes the apex
# and www hostnames straight to this loopback server.
{ pkgs, ... }:

{
  systemd.tmpfiles.rules = [
    "d /srv/coruscnium-site 0755 coru users -"
  ];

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
