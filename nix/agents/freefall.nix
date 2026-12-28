{
  lib,
  pkgs,
  ...
}: let
  agentsLib = import ./lib.nix {inherit pkgs;};
  configEntry = {
    format = "toml";
    value.codex_bin = "/run/current-system/sw/bin/codex";
    dest = "$HOME/.config/freefall/config.toml";
    label = "freefall-config";
  };
in {
  dotfilesAgents.classAMerges = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin [
    (agentsLib.mkDiffCommand configEntry)
  ];
  home.activation.mergeFreefallConfig = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin (lib.hm.dag.entryAfter ["writeBoundary"] (
    agentsLib.mkMergeActivation (configEntry // {backupDir = "$HOME/.config/freefall/backups";})
  ));
}
