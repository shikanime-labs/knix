{
  config,
  lib,
  pkgs,
  utils,
  ...
}:

with lib;

let
  cfg = config.services.knix;

  longhorn-default-disks =
    (pkgs.writers.writeRustBin "longhorn-default-disks" { } ./longhorn-default-disks.rs).overrideAttrs
      { allowSubstitutes = true; };
in
{
  options.services.knix.addons.longhorn = mkOption {
    type = types.submodule {
      options = {
        enable = mkEnableOption "Longhorn addon" // {
          default = true;
        };

        mountRoot = mkOption {
          type = types.str;
          default = "/mnt";
          description = "The mount root scanned for additional Longhorn disks";
        };

        storageReservedPercentageForDefaultDisk = mkOption {
          type = types.int;
          default = 30;
          description = "The percentage of disk space reserved on the default /var/lib/longhorn/ disk";
        };
      };
    };
    default = { };
    description = "Longhorn addon settings";
  };

  config = mkIf cfg.addons.longhorn.enable {
    boot = {
      kernelModules = [
        "dm_crypt"
        "iscsi_tcp"
      ];

      supportedFilesystems = [ "nfs" ];
    };

    environment.systemPackages = with pkgs; [
      cryptsetup
      lvm2
      nfs-utils
      openiscsi
    ];

    networking.firewall.interfaces.${cfg.interface}.allowedTCPPorts =
      let
        longhornMetricsPort = 9099;
      in
      [ longhornMetricsPort ];

    services = {
      knix.labels."node.longhorn.io/create-default-disk" = "config";

      openiscsi = {
        enable = true;
        name = "iqn.2026-06.io.shikanime:${config.networking.hostName}";
      };
    };

    systemd = {
      tmpfiles.rules = [ "L+ /usr/local/bin - - - - /run/current-system/sw/bin/" ];

      services.rke2-longhorn-default-disks-config = mkIf (cfg.role == "server") {
        description = "Apply Longhorn default-disks-config annotation";
        wants = [ "rke2-server.service" ];
        after = [ "rke2-server.service" ];
        wantedBy = [ "multi-user.target" ];
        environment.KUBECONFIG = "/etc/rancher/rke2/rke2.yaml";
        path = with pkgs; [
          kubectl
          util-linux
        ];
        serviceConfig = {
          ExecStart = utils.escapeSystemdExecArgs [
            (getExe longhorn-default-disks)
            config.networking.hostName
            cfg.addons.longhorn.mountRoot
            cfg.addons.longhorn.storageReservedPercentageForDefaultDisk
          ];
          Type = "oneshot";
        };
        preStart = ''
          until ${pkgs.kubectl}/bin/kubectl get node ${config.networking.hostName} >/dev/null 2>&1; do
            sleep 1
          done
        '';
      };
    };
  };
}
