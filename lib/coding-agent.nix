# Shared between the coding agent modules
{
  lib,
  pkgs,
  inputs,
}:
let
  devicons =
    let
      pin = (lib.importJSON "${inputs.nvf}/npins/sources.json").pins.nvim-web-devicons;
    in
    pkgs.fetchzip { inherit (pin) url hash; };
in
{
  # Extension -> icon -> colour table from the same devicons pin nvf uses for
  # Neovim
  deviconsTable =
    mode:
    pkgs.runCommand "devicons-${mode}.tsv" { nativeBuildInputs = [ pkgs.lua ]; } ''
      lua -e '
        local t = dofile("${devicons}/lua/nvim-web-devicons/${
          if mode == "dark" then "default" else "light"
        }/icons_by_file_extension.lua")
        for ext, v in pairs(t) do
          local r, g, b = v.color:match("#(%x%x)(%x%x)(%x%x)")
          print(string.format("%s\t%s\t%d;%d;%d", ext, v.icon, tonumber(r, 16), tonumber(g, 16), tonumber(b, 16)))
        end
      ' > $out
    '';

  # Launches an agent with temporary access to Home Assistant
  hass =
    {
      name,
      agent,
      exe,
      endpoint,
      stateHome,
      extraWrapperArgs ? [ ],
    }:
    let
      haMcp = pkgs.ha-mcp.overridePythonAttrs {
        # Tests of the Home Assistant component fail
        doCheck =
          assert lib.assertMsg (pkgs.ha-mcp.version == "9.1.0") "ha-mcp tests might pass now";
          false;
      };
    in
    pkgs.writers.writePython3Bin name {
      flakeIgnore = [
        "E501"
        "W503"
      ];
      makeWrapperArgs = [
        "--set HASS_URL ${endpoint}"
        "--set HASS_MCP ${lib.getExe' haMcp "ha-mcp-web"}"
        "--set HASS_AGENT ${agent}"
        "--set HASS_EXE ${exe}"
        "--set HA_MCP_CONFIG_DIR ${stateHome}/ha-mcp"
        "--suffix PATH : ${lib.makeBinPath [ pkgs.xdg-utils ]}"
      ]
      ++ extraWrapperArgs;
    } (builtins.readFile ../modules/home-manager/programs/shell/hass.py);

  rules = {
    nixComments = ''
      # Comments in Nix files

      Keep comments to a minimum.

      - Only add a comment to explain something complex that isn't obvious
        from the code itself, e.g. a workaround or a non-obvious constraint.
      - Keep comments short and to the point. Usually one line.
      - Don't add comments that restate what the code does, describe an
        option's obvious purpose, or label sections.
      - Don't explain your change in a comment. That belongs in your reply,
        not the file.
    '';

    nixVerification = ''
      # Verifying Nix changes

      Don't evaluate, build or otherwise verify simple Nix changes. The user
      catches problems when they rebuild.

      - Simple changes, such as small edits that follow an existing pattern
        or change option values, need no verification. Make the change and
        report it.
      - Only run `nix eval`, `nix build`, `nix flake check` or similar when
        the change is complex or risky, e.g. new modules, non-trivial Nix
        logic, or refactors touching many files, or when the user asks.
      - If you do verify, run the single narrowest check that covers the
        change. Don't build whole system closures to check one option.
    '';
  };
}
