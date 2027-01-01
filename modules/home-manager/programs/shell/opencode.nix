{
  lib,
  pkgs,
  config,
  osConfig,
  inputs,
}:
let
  inherit (inputs.nix-resources.secrets) fqDomain;
  codingAgent = import ../../../../lib/coding-agent.nix { inherit lib pkgs inputs; };
  configDir = "${config.xdg.configHome}/opencode";
  # ID must match a llama-cpp worker model name on ncase-m1
  defaultModel = "muse-glimmer-1.5-30b";

  # Created on the host because the jail can only mount directories that exist
  mountState = codingAgent.jailCombinators.add-runtime ''
    for _dir in ~/.local/share/opencode ~/.local/state/opencode ~/.cache/opencode; do
      ${lib.getExe' pkgs.coreutils "mkdir"} -p "$_dir"
      RUNTIME_ARGS+=(--bind "$_dir" "$_dir")
    done
  '';
in
{
  programs.opencode = {
    enable = true;

    package = codingAgent.jail {
      name = "opencode";
      pkg = pkgs.opencode;
      inherit configDir;
      hostName = osConfig.networking.hostName;
      env = {
        EDITOR = lib.getExe pkgs.${lib.ns}.nvim;
        # Hosted models that could otherwise be used by mistake
        OPENCODE_DISABLE_FREE_MODELS = "1";
      };
      extraJailOptions = [ mountState ];
    };

    settings = {
      share = "disabled";
      update = "disable";
      # Compact at 60% because llama-cpp gets slow with a large context
      compaction.buffer = "40%";

      providers.llama-cpp = {
        name = "llama.cpp";
        package = "@opencode/ai/providers/openai-compatible";
        settings.baseURL = "https://llm.${fqDomain}/v1";
        # llama-cpp lists context sizes and modalities in the OpenRouter format.
        # The openai format only reads model IDs.
        discovery.format = "openrouter";
        # Discovery finishes too late for a model to be selected at startup unless
        # one is declared. Not using the `model` option because switching agents
        # then resets the selected model.
        models.${defaultModel} = { };
      };

      permissions =
        map
          (resource: {
            action = "shell";
            inherit resource;
            effect = "deny";
          })
          [
            "git push *"
            "git * push *"
          ];
    };

    context = ''
      ${codingAgent.rules.nixos}

      ${codingAgent.rules.playwright}
      The sections below only apply when working on `.nix` files.

      ${codingAgent.rules.nixComments}
      ${codingAgent.rules.nixVerification}'';

    skills = inputs.nix-resources.claudeSkills;
  };

  # By default all sessions share one background server. It would run the tools of
  # every session inside the jail of the session that started it.
  xdg.configFile."opencode/service.json".text = builtins.toJSON { disabled = true; };

  home.packages = [
    codingAgent.inspect
    codingAgent.paste
  ];

  ns.persistence.directories = [
    ".cache/opencode"
    ".config/opencode"
    ".local/share/opencode"
    ".local/state/opencode"
  ];
}
