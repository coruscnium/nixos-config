# PrivateBin ("CoruBin"), moved off the old VPS (bin.coruscnium.me) onto the
# laptop. Matches the old /opt/privatebin/conf.php: 10 MiB uploads, 1-day
# expiry, plaintext/markdown/code, no discussions, filesystem storage.
#
# nginx listens on loopback only. Public access is meant to come through a
# cloudflared tunnel (`services.cloudflared`) pointed at 127.0.0.1:8080, so
# the firewall stays closed and no cert is needed on this end.
{ pkgs, lib, ... }:

{
  services.privatebin = {
    enable = true;
    enableNginx = true;
    virtualHost = "bin.coruscnium.me";

    # Coru's branding from the VPS: dragon favicons/icon and the dark purple
    # bootstrap5 theme (+ old bootstrap copy-button styles). The rest of
    # css/img stays upstream 2.1.1.
    package = pkgs.privatebin.overrideAttrs {
      postInstall = ''
        chmod -R u+w $out
        cp -r --no-preserve=mode,ownership ${./privatebin-assets}/. $out/
      '';
    };

    settings = {
      main = {
        name = "CoruBin";
        discussion = false;
        opendiscussion = false;
        password = false;
        fileupload = true;
        burnafterreadingselected = true;
        defaultformatter = "plaintext";
        syntaxhighlighting = true;
        sizelimit = 10485760;
        template = "bootstrap5";
        languageselection = false;
        qrcode = true;
        icon = "none";
      };

      expire = {
        default = "1day";
      };
      expire_options."1day" = 86400;

      formatter_options = {
        plaintext = "Plain Text";
        markdown = "Markdown";
        syntaxhighlighting = "Code";
      };

      traffic.limit = 10;
      purge = {
        limit = 300;
        batchsize = 10;
      };
    };
  };

  # The PrivateBin module creates this vhost on 0.0.0.0:80 by default; keep it
  # reachable only from localhost until the tunnel is configured.
  services.nginx.virtualHosts."bin.coruscnium.me" = {
    listen = lib.mkForce [
      {
        addr = "127.0.0.1";
        port = 8080;
      }
    ];
    locations."= /robots.txt" = {
      extraConfig = ''
        default_type text/plain;
        return 200 "User-agent: *\nDisallow: /\n";
      '';
    };
    extraConfig = ''
      add_header X-Robots-Tag "noindex, nofollow, noarchive, nosnippet, noimageindex" always;
    '';
  };
}
