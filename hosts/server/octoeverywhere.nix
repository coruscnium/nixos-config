# OctoEverywhere Companion — Elegoo Centauri Carbon 2
#
# NixOS SYSTEM MODULE (imported by hosts/server/default.nix). The image is pinned
# in ./octoeverywhere-image.nix and fetched at build time, so there is no
# registry pull at unit start. Moved off the desktop 2026-12-17 -- the server is
# always on, the desktop is not.

{
  config,
  pkgs,
  lib,
  ...
}:

let
  pin = import ./octoeverywhere-image.nix;

  imageTarball = pkgs.dockerTools.pullImage {
    inherit (pin)
      imageName
      imageDigest
      finalImageName
      finalImageTag
      ;
    inherit (pin) sha256;
  };
in
{
  # The companion's MQTT relay. Kept here rather than in a shared file because it
  # exists only for this container.
  networking.firewall.allowedTCPPorts = [ 1883 ];

  virtualisation = {
    # The server skips nixos/ (nixos/services.nix is desktop policy), and this
    # container is the only thing on this box that needs docker.
    docker.enable = true;

    oci-containers = {
      backend = "docker";
      containers.octoeverywhere = {
        # image must match the name:tag inside the loaded file; imageFile
        # bypasses the registry pull.
        image = "${pin.finalImageName}:${pin.finalImageTag}";
        imageFile = imageTarball;
        pull = "never";

        environment = {
          COMPANION_MODE = "elegoo_cc2";
          PRINTER_IP = "192.168.1.129";

          # The printer has its access code disabled, so this is the documented
          # default. Enable it on the printer and this must move to a root-only
          # env file -- the Nix store is world-readable.
          ACCESS_CODE = "123456";

          MQTT_RELAY_ENABLED = "true";
          MQTT_RELAY_REQUIRE_UPSTREAM_AUTH = "true";
          TZ = "America/Chicago";
        };

        # Copied over from the desktop so the existing printer pairing carries
        # over (the secrets live in octoeverywhere-store). The container runs as
        # root, so files it writes are root-owned.
        volumes = [ "/home/coru/.octoeverywhere-elegoo:/data" ];
        ports = [ "1883:1883" ];
      };
    };
  };
}
