# Fursonal Quartz site, built on the desktop and rsynced to /srv/fursonal
# (owned by coru so publishing needs no sudo).
#
# Traffic for vault.coruscnium.me:
#   cloudflared -> Anubis (127.0.0.1:8081) -> nginx (127.0.0.1:8080)
#   nginx auth_request -> fursonal-auth (127.0.0.1:3000), which serves one
#   password field on auth.coruscnium.me and sets a session cookie for
#   .coruscnium.me. Nothing under /srv/fursonal is served without it.
{ pkgs, ... }:

{
  systemd.tmpfiles.rules = [
    "d /srv/fursonal 0755 coru users -"
  ];

  # Password gate: hash of the password and the cookie signing secret live in
  # /etc/fursonal-auth/ (root-only credentials, outside the store).
  systemd.services.fursonal-auth = {
    description = "Fursonal wiki password gate";
    wantedBy = [ "multi-user.target" ];
    after = [ "network.target" ];
    serviceConfig = {
      ExecStart = "${pkgs.python3}/bin/python3 ${./fursonal-auth.py}";
      DynamicUser = true;
      LoadCredential = [
        "password-hash:/etc/fursonal-auth/password-hash"
        "secret:/etc/fursonal-auth/secret"
      ];
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      RestrictAddressFamilies = [
        "AF_INET"
        "AF_INET6"
      ];
    };
  };

  services.anubis.instances.vault = {
    enable = true;
    settings = {
      TARGET = "http://127.0.0.1:8080";
      BIND = "127.0.0.1:8081";
      BIND_NETWORK = "tcp";
      DIFFICULTY = 5;
      SERVE_ROBOTS_TXT = false;
      REDIRECT_DOMAINS = "vault.coruscnium.me";
    };
    # Cloudflared connects from loopback; the real client IP arrives in
    # Cloudflare's header.
    extraFlags = [ "-custom-real-ip-header=Cf-Connecting-Ip" ];
  };

  services.anubis.instances.privatebin = {
    enable = true;
    settings = {
      TARGET = "http://127.0.0.1:8080";
      BIND = "127.0.0.1:8082";
      BIND_NETWORK = "tcp";
      DIFFICULTY = 5;
      SERVE_ROBOTS_TXT = false;
      REDIRECT_DOMAINS = "bin.coruscnium.me";
    };
    extraFlags = [ "-custom-real-ip-header=Cf-Connecting-Ip" ];
  };

  services.nginx.virtualHosts."vault.coruscnium.me" = {
    listen = [
      {
        addr = "127.0.0.1";
        port = 8080;
      }
    ];
    root = "/srv/fursonal";
    locations."/" = {
      tryFiles = "$uri $uri.html $uri/ =404";
      extraConfig = ''
        auth_request /tinyauth;
        error_page 401 = @tinyauth_login;
      '';
    };
    locations."= /tinyauth" = {
      extraConfig = ''
        internal;
        proxy_pass http://127.0.0.1:3000/api/auth;
        proxy_pass_request_body off;
        proxy_set_header Content-Length "";
      '';
    };
    locations."@tinyauth_login" = {
      extraConfig = ''
        return 302 https://auth.coruscnium.me/login?redirect_uri=https://$http_host$request_uri;
      '';
    };
    locations."= /robots.txt" = {
      extraConfig = ''
        default_type text/plain;
        return 200 "User-agent: *\nDisallow: /\n";
      '';
    };
    extraConfig = ''
      error_page 404 /404.html;
      add_header X-Robots-Tag "noindex, nofollow, noarchive, nosnippet, noimageindex" always;
    '';
  };
}
