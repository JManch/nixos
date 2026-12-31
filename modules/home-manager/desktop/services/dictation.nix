{
  lib,
  pkgs,
  config,
}:
let
  inherit (lib) ns getExe getExe';
  inherit (lib.${ns}) mkHyprBind;

  model = pkgs.fetchurl {
    url = "https://models.voxtype.io/cohere/cohere-transcribe-2.0-q8_0-gguf/cohere-transcribe-2.0-Q8_0.gguf";
    hash = "sha256-VUHt8pbRwurHKqKZ1lOtdQ3BFhyJhuGj31YMPxUH2co=";
  };

  paste = pkgs.writeShellApplication {
    name = "dictation-paste";
    runtimeInputs = with pkgs; [
      coreutils
      gnugrep
      hyprland
      jq
      wl-clipboard
    ];
    text = ''
      # In memory and private to the user
      previous=$(mktemp -p "$XDG_RUNTIME_DIR")
      trap 'rm "$previous"' EXIT

      # Pasting is the only thing that needs the clipboard so restore it afterwards
      types=$(wl-paste --list-types 2>/dev/null || true)
      type=$(grep -m1 -xE 'text/plain;charset=utf-8|image/png' <<< "$types" || head -n1 <<< "$types")
      if [[ -n $type ]]; then
        timeout 1 wl-paste --no-newline --type "$type" > "$previous" || type=
      fi

      # The space separates dictations that follow each other
      printf '%s ' "$1" | wl-copy --type text/plain
      # Sent straight to the focused window so it can't trigger binds, even if modifiers
      # are held
      mods=CTRL
      if hyprctl activewindow -j | jq -e '.class // "" | test("alacritty|ghostty|foot"; "i")' >/dev/null; then
        mods="CTRL SHIFT"
      fi
      hyprctl dispatch "hl.dsp.send_shortcut({ mods = '$mods', key = 'V' })" >/dev/null

      # The window reads the clipboard after receiving the shortcut
      sleep 0.5
      if [[ -n $type ]]; then
        wl-copy --type "$type" < "$previous"
      else
        wl-copy --clear
      fi
    '';
  };
in
{
  asserts = [
    config.${ns}.desktop.services.quickshell.enable
    "Dictation requires Quickshell"
  ];

  # Otherwise the microphone would stay unmuted if we're recording. Uses the PID because
  # the config has already changed when rebuilding.
  systemd.user.services.quickshell.Service.ExecStop =
    "-${getExe config.programs.quickshell.package} ipc --pid $MAINPID call dictation cancel";

  ns.desktop = {
    services.quickshell.dictation = {
      record = [
        (getExe' pkgs.pipewire "pw-record")
        "-P"
        "{ application.name = dictation }"
        "--raw"
        "--format=s16"
        "--rate=16000"
        "--channels=1"
      ];
      transcribe = [
        (getExe pkgs.${ns}.dictate-transcribe)
        model
      ];
      paste = [ (getExe paste) ];
      copy = [
        (getExe' pkgs.wl-clipboard "wl-copy")
        "--type=text/plain"
        "--"
      ];
    };

    hyprland.binds = [
      # Also receives when the key is released
      (mkHyprBind "mod" "V" ''hl.dsp.global("shell:dictate")'')
      (mkHyprBind "mod_shift" "V" ''hl.dsp.global("shell:dictation-copy")'')
      (mkHyprBind "mod_shift_ctrl" "V" ''hl.dsp.global("shell:dictation-toggle-cpu")'')
    ];
  };
}
