# Cursor: class A (merge) cli-config/mcp, class B (out-of-store link)
# everything it reads but never writes. See docs/management-policy.md.
{
  config,
  lib,
  pkgs,
  dotfilesRepo ? "${config.home.homeDirectory}/.config/nix-darwin",
  ...
}: let
  agentsLib = import ./lib.nix {inherit pkgs;};
  shared = import ./mcp.nix {inherit config pkgs;};
  inherit (shared) linearMcpUrl;
  mkLink = path: config.lib.file.mkOutOfStoreSymlink "${dotfilesRepo}/${path}";

  mcpValue = {
    mcpServers = {
      # Linear's official Cursor integration uses mcp-remote so OAuth is
      # handled by the local MCP bridge without an API key in this config.
      linear = {
        command = shared.pnpmMcpCommand;
        args = [
          "dlx"
          "mcp-remote"
          linearMcpUrl
        ];
      };
      "awslabs.aws-documentation-mcp-server" = {
        command = shared.uvxCommand;
        args = shared.uvxTlsArgs ++ ["awslabs.aws-documentation-mcp-server@latest"];
        env = {
          FASTMCP_LOG_LEVEL = "ERROR";
          AWS_DOCUMENTATION_PARTITION = "aws";
        };
      };
      "aws-knowledge-mcp-server".url = "https://knowledge-mcp.global.api.aws";
      aws-sandbox = shared.awsMcpServers.aws-sandbox;
      aws-app = shared.awsMcpServers.aws-app;
      context7 = {
        command = shared.pnpmMcpCommand;
        args = [
          "dlx"
          "@upstash/context7-mcp@latest"
        ];
      };
    };
  };

  backupDir = "$HOME/.cursor/backups";

  mcpEntry = {
    format = "json";
    value = lib.recursiveUpdate mcpValue {mcpServers = shared.obscuraMcpServers;};
    dest = "$HOME/.cursor/mcp.json";
    label = "cursor-mcp";
  };
in {
  dotfilesAgents.classAMerges = [
    (agentsLib.mkDiffCommand mcpEntry)
  ];

  home = {
    # Class A: merge-on-switch keeps declared keys durable without
    # clobbering Cursor's own runtime state. See nix/agents/lib.nix for the
    # dict-only merge caveat.
    activation.mergeCursorMcp = lib.hm.dag.entryAfter ["writeBoundary"] (
      agentsLib.mkMergeActivation (mcpEntry // {inherit backupDir;})
    );

    # Class B: Cursor never writes to this, so a repo-editable
    # symlink is safe and gives "edit repo, effective immediately" without
    # a switch.
    file = {
      ".cursor/AGENTS.md".source = mkLink "home/ai/AGENTS.md";
    };
  };
}
