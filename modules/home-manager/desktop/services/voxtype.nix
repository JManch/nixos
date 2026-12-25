{
  lib,
  pkgs,
  config,
  osConfig,
}:
let
  inherit (lib)
    ns
    getExe
    getExe'
    mapAttrs
    ;
  inherit (lib.${ns}) mkHyprBind sliceSuffix;

  osd = lib.${ns}.osdCommand pkgs config.${ns}.desktop.services.quickshell;

  package = pkgs.${ns}.voxtype-onnx;
  voxtype = getExe package;

  # English-only model. The int8 weights are a quarter of the size of the full
  # precision weights. They are renamed because voxtype only detects the model
  # by the full precision file names.
  model = pkgs.linkFarm "parakeet-tdt-0.6b-v2-int8" (
    mapAttrs
      (
        _: file:
        pkgs.fetchurl {
          url = "https://huggingface.co/istupakov/parakeet-tdt-0.6b-v2-onnx/resolve/13288b36e8b7a7e90d46f10cae60d9c5ec7b1d45/${file.name}";
          inherit (file) hash;
        }
      )
      {
        "encoder-model.onnx" = {
          name = "encoder-model.int8.onnx";
          hash = "sha256-SqB4AAspfnayYg0dB77Psf1hKXGEX9Pif8yjXpEU2J0=";
        };
        "decoder_joint-model.onnx" = {
          name = "decoder_joint-model.int8.onnx";
          hash = "sha256-CX1sZWq0DSZrgDDDaaTYNpNMt/Oq6nuIJ6N3hKG27hk=";
        };
        "vocab.txt" = {
          name = "vocab.txt";
          hash = "sha256-7BgrcN1CETr/bFNyx1ysWMlSRD6yIyL1e71/U5d9SX0=";
        };
        "config.json" = {
          name = "config.json";
          hash = "sha256-6qtSAAm5cvsnii7NrbgGYQMarH0UzaiyO2qJ7v4d3Rw=";
        };
      }
  );

  # Keep the last transcription so that it can be recovered if it gets pasted into
  # the wrong place. The runtime directory is in memory and private to the user.
  saveLast = pkgs.writeShellScript "voxtype-save-last" ''
    umask 077
    exec ${getExe' pkgs.coreutils "tee"} "$XDG_RUNTIME_DIR/voxtype-last"
  '';

  copyLast = pkgs.writeShellScript "voxtype-copy-last" ''
    last="$XDG_RUNTIME_DIR/voxtype-last"
    if [[ -s $last ]]; then
      ${getExe' pkgs.wl-clipboard "wl-copy"} --type text/plain < "$last"
      ${osd} status 󰅌 "Voxtype" "Copied last transcription" on
    else
      ${osd} status 󰅌 "Voxtype" "No transcription to copy" alert
    fi
  '';

  configFile = (pkgs.formats.toml { }).generate "voxtype-config.toml" {
    engine = "parakeet";
    state_file = "auto";
    hotkey.enabled = false;
    osd.enabled = false;
    tray.enabled = false;

    parakeet = {
      model = "${model}";
      model_type = "tdt";
      # Loads whilst we're talking. Otherwise it permanently uses ~900MB.
      on_demand_loading = true;
    };

    audio = {
      device = "default";
      sample_rate = 16000;
      # Transcribed in 4 minute windows, which peaks at ~8GB. Shorter windows
      # use less but make more mistakes where they get joined.
      max_duration_secs = 900;
    };

    # Ending a dictation with "submit" presses enter instead of typing it
    text.smart_auto_submit = true;

    output = {
      # Hyprland sends the paste shortcut straight to the focused window so it
      # can't trigger binds, even if modifiers are held
      mode = "paste";
      driver_order = [ "hyprland" ];
      paste_keys = "auto";
      restore_clipboard = true;
      notification = {
        on_transcription = false;
        # Displayed in the osd instead
        on_no_speech = !(config.${ns}.desktop.services.quickshell.enable or false);
      };
      post_process.command = "${saveLast}";
    };
  };

  # Supports both holding a key to record and toggling with a separate key
  record = getExe (
    pkgs.writeShellApplication {
      name = "voxtype-record";
      runtimeInputs = with pkgs; [
        coreutils
        gnugrep
        systemd
        util-linux
        wireplumber
      ];
      text = ''
        toggled="$XDG_RUNTIME_DIR/voxtype-toggled"

        # Ensures that a quick tap does not stop before it has started
        exec 9>"$XDG_RUNTIME_DIR/voxtype-record.lock"
        flock 9

        recording() {
          [[ $(${voxtype} status --format text) == "recording" ]]
        }

        start() {
          systemctl is-active --quiet --user voxtype.service || exit 1
          # @DEFAULT_AUDIO_SOURCE@ can resolve to a sink if no sources exist
          wpctl inspect @DEFAULT_AUDIO_SOURCE@ | grep 'media\.class' | grep -q '"Audio/Source' || exit 1
          wpctl set-mute @DEFAULT_AUDIO_SOURCE@ 0
          ${voxtype} record start || exit 1
          if [[ $1 == "toggle" ]]; then touch "$toggled"; fi
        }

        stop() {
          ${voxtype} record stop || true
          rm -f "$toggled"
        }

        case "$1" in
          start)
            if recording; then
              # Also stops toggled recordings
              if [[ -e $toggled ]]; then stop; fi
              exit 0
            fi
            rm -f "$toggled"
            start hold
            ;;
          release)
            # Releasing shift before the key in the toggle bind can trigger the
            # release bind so it must not stop toggled recordings
            [[ -e $toggled ]] || stop
            ;;
          toggle) if recording; then stop; else start toggle; fi ;;
          cancel)
            ${voxtype} record cancel || true
            rm -f "$toggled"
            ;;
        esac
      '';
    }
  );
in
{
  home.packages = [ package ];

  xdg.configFile."voxtype/config.toml".source = configFile;

  # Quickshell can only watch the state file if its directory exists
  systemd.user.tmpfiles.rules = [ "d %t/voxtype 0700" ];

  systemd.user.services.voxtype = {
    Unit = {
      Description = "Voxtype dictation daemon";
      After = [
        "graphical-session.target"
        "pipewire.service"
      ];
      PartOf = [ "graphical-session.target" ];
      Requisite = [ "graphical-session.target" ];
      X-Restart-Triggers = [ "${configFile}" ];
    };

    Service = {
      Slice = "background${sliceSuffix osConfig}.slice";
      ExecStart = "${voxtype} daemon";
      Restart = "on-failure";
      RestartSec = 5;
      # Otherwise quickshell would keep showing a recording if we get killed
      ExecStopPost = "${getExe' pkgs.coreutils "rm"} -f %t/voxtype/state";
    };

    Install.WantedBy = [ "graphical-session.target" ];
  };

  ns.desktop = {
    hyprland.binds = [
      (mkHyprBind "mod" "V" ''hl.dsp.exec_cmd("${record} start")'')
      (mkHyprBind "mod" "V" ''hl.dsp.exec_cmd("${record} release"), { release = true }'')
      (mkHyprBind "mod_shift" "V" ''hl.dsp.exec_cmd("${record} toggle")'')
      (mkHyprBind "mod_shift_ctrl" "V" ''hl.dsp.exec_cmd("${copyLast}")'')
    ];

    services.quickshell = {
      dictationStateDir = "voxtype";
      dictationCancelCommand = "${record} cancel";
    };
  };
}
