# NixOS module for the VoShooter dedicated server.
{ self }:
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.voshooter;
in
{
  options.services.voshooter = {
    enable = lib.mkEnableOption "the VoShooter dedicated game server";

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.server;
      defaultText = lib.literalExpression "voshooter.packages.\${system}.server";
      description = "The VoShooter server package to run.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 5001;
      description = "TCP/UDP port the VoShooter server listens on.";
    };

    nginx = {
      enable = lib.mkEnableOption ''
        exposing the VoShooter server through nginx.

        VoShooter speaks a raw TCP protocol (KryoNet), so this configures an
        nginx `stream` proxy rather than an HTTP virtual host
      '';

      listenPort = lib.mkOption {
        type = lib.types.port;
        default = cfg.port;
        defaultText = lib.literalExpression "config.services.voshooter.port";
        description = "Port nginx listens on and forwards to the VoShooter server.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.voshooter = {
      description = "VoShooter dedicated game server";
      wantedBy = [ "multi-user.target" ];
      after = [ "network.target" ];

      serviceConfig = {
        ExecStart = "${lib.getExe cfg.package} ${toString cfg.port}";
        Restart = "on-failure";

        DynamicUser = true;
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        PrivateDevices = true;
        ProtectKernelTunables = true;
        ProtectControlGroups = true;
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
        ];
      };
    };

    networking.firewall = {
      allowedTCPPorts = [ cfg.port ] ++ lib.optional cfg.nginx.enable cfg.nginx.listenPort;
      allowedUDPPorts = [ cfg.port ] ++ lib.optional cfg.nginx.enable cfg.nginx.listenPort;
    };

    services.nginx = lib.mkIf cfg.nginx.enable {
      enable = true;
      # The game protocol is raw TCP, so proxy it at the stream (L4) level.
      streamConfig = ''
        upstream voshooter {
          server 127.0.0.1:${toString cfg.port};
        }
        server {
          listen ${toString cfg.nginx.listenPort};
          listen ${toString cfg.nginx.listenPort} udp;
          proxy_pass voshooter;
        }
      '';
    };
  };
}
