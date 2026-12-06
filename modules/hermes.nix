# Hermes Agent + the read-only Google helper it can call.
{ pkgs, ... }:

{
  services.hermes-agent = {
    enable = true;
    addToSystemPackages = true;
    environmentFiles = [ "/run/hermes-secrets/hermes.env" ];
    environment.GOOGLE_USER = "you@yourcompany.com";

    settings = {
      model = {
        provider = "opencode-go";
        default = "deepseek-v4.1-flash";
      };
      memory.memory_enabled = true;
      terminal = {
        backend = "local";
        timeout = 300;
      };
      # browser.cdp_url = "ws://100.x.y.z:9222";  # Chrome on your laptop
    };

    mcpServers.notion = {
      command = "npx";
      args = [
        "-y"
        "@notionhq/notion-mcp-server"
      ];
      # OPENAPI_MCP_HEADERS, not NOTION_TOKEN: the latter drops Notion-Version.
      env.OPENAPI_MCP_HEADERS = ''
        {"Authorization":"Bearer ''${NOTION_TOKEN}","Notion-Version":"2025-09-03"}'';
    };

    hermesHomeFiles = {
      "skills/gws/SKILL.md" = ../skills/gws/SKILL.md;
      "SOUL.md" = "Terse ops assistant on a Raspberry Pi. Prefer shell commands over prose.";
    };

    # `gws`: read-only Google Calendar/Gmail, deps baked in.
    extraPackages = [
      (pkgs.writeShellScriptBin "gws" ''
        exec ${
          pkgs.python3.withPackages (ps: [
            ps.google-auth
            ps.google-api-python-client
          ])
        }/bin/python3 ${../scripts/gws.py} "$@"
      '')
    ];
  };

  # Drain instead of kill on deploy; start only after secrets exist.
  systemd.services.hermes-agent = {
    wants = [ "hermes-secrets.service" ];
    after = [ "hermes-secrets.service" ];
    serviceConfig = {
      TimeoutStopSec = 30;
      KillMode = "mixed";
    };
  };
}
