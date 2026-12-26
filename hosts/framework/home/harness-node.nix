# Lets the harness on lumo work in the folders that this laptop offers.
# Pair it once with `harness machine join '<link>'`, and offer folders with
# `harness machine allow <folder>`. Nothing is offered by default.
{ config, pkgs, ... }:

{
  home.packages = [ pkgs.harness ];

  systemd.user.services.harness-node = {
    Unit = {
      Description = "Harness node";
      ConditionPathExists = "%h/.config/harness/node.json";
      StartLimitIntervalSec = 0;
    };

    Service = {
      ExecStart = "${pkgs.harness}/bin/harness machine run";
      # Commands in the sandbox get the programs of these folders.
      Environment = [ "PATH=${config.home.profileDirectory}/bin:/run/current-system/sw/bin" ];
      Restart = "on-failure";
      RestartSec = 30;
    };

    Install.WantedBy = [ "default.target" ];
  };
}
