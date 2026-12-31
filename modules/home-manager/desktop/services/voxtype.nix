{
  lib,
  pkgs,
  config,
}:
let
  inherit (lib)
    ns
    getExe
    getExe'
    ;
  inherit (lib.${ns}) mkHyprBind;

  osd = lib.${ns}.osdCommand pkgs config.${ns}.desktop.services.quickshell;

  package = pkgs.${ns}.voxtype;
  voxtype = getExe package;

  model = pkgs.fetchurl {
    url = "https://models.voxtype.io/cohere/cohere-transcribe-2.0-q8_0-gguf/cohere-transcribe-2.0-Q8_0.gguf";
    hash = "sha256-VUHt8pbRwurHKqKZ1lOtdQ3BFhyJhuGj31YMPxUH2co=";
  };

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

  mkConfig =
    backend:
    (pkgs.formats.toml { }).generate "voxtype-config-${backend}.toml" {
      engine = "cohere";
      state_file = "auto";
      hotkey.enabled = false;
      osd.enabled = false;
      tray.enabled = false;

      cohere = {
        model = "${model}";
        language = "en";
        gguf_backend = backend;
        # Loads whilst we're talking. Otherwise it permanently uses a few GB of memory.
        on_demand_loading = true;
      };

      audio = {
        device = "default";
        sample_rate = 16000;
        max_duration_secs = 900;
        # Finish the last word if the key is released too early
        stop_tail_ms = 600;
        keep_failed_recordings = false;
        # Lower the volume of anything that's playing whilst recording
        duck_media = true;
        duck_media_volume_percent = 20;
      };

      text = {
        # Ending a dictation with "submit" presses enter instead of typing it
        smart_auto_submit = true;
        # Remove stutters and phrases corrected with "scratch that" or "I mean"
        collapse_restarts = true;
      };

      output = {
        # Hyprland sends the paste shortcut straight to the focused window so it
        # can't trigger binds, even if modifiers are held
        mode = "paste";
        driver_order = [ "hyprland" ];
        paste_keys = "auto";
        restore_clipboard = true;
        # Separates dictations that follow each other
        append_text = " ";
        notification = {
          on_transcription = false;
          # Displayed in the osd instead
          on_no_speech = !(config.${ns}.desktop.services.quickshell.enable or false);
        };
        post_process.command = "${saveLast}";
      };
    };

  configFile = mkConfig "auto";
  cpuConfigFile = mkConfig "cpu";

  daemon = pkgs.writeShellScript "voxtype-daemon" ''
    if [[ -e $XDG_RUNTIME_DIR/voxtype-cpu ]]; then
      exec ${voxtype} -c ${cpuConfigFile} daemon
    fi
    exec ${voxtype} daemon
  '';

  # Useful when something else needs the VRAM. Lasts until logging out.
  setBackend = pkgs.writeShellApplication {
    name = "voxtype-backend";
    runtimeInputs = with pkgs; [
      coreutils
      systemd
    ];
    text = ''
      cpu="$XDG_RUNTIME_DIR/voxtype-cpu"
      current=gpu
      [[ -e $cpu ]] && current=cpu

      case "''${1:-toggle}" in
        cpu | gpu) backend=$1 ;;
        toggle) [[ $current == gpu ]] && backend=cpu || backend=gpu ;;
        status) echo "$current"; exit ;;
        *) echo "Usage: voxtype-backend [cpu|gpu|toggle|status]" >&2; exit 1 ;;
      esac

      if [[ $backend != "$current" ]]; then
        if [[ $backend == cpu ]]; then touch "$cpu"; else rm "$cpu"; fi
        systemctl --user try-restart voxtype.service
      fi
      echo "Voxtype is using the ''${backend^^}"
      ${osd} status 󰍬 "Voxtype" "Using the ''${backend^^}" on || true
    '';
  };

  # Holding the key records until it's released. Tapping it keeps recording until it's
  # pressed again.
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
        tap_ms=300
        # Contains when the key was pressed whilst it's held to record
        held="$XDG_RUNTIME_DIR/voxtype-held"
        # Contains the microphone to mute after recording and which press unmuted it
        remute="$XDG_RUNTIME_DIR/voxtype-remute"
        now=$(date +%s%3N)

        # Ensures that a quick tap is not released before it has started
        exec 9>"$XDG_RUNTIME_DIR/voxtype-record.lock"
        flock 9

        recording() {
          [[ $(${voxtype} status --format text) == "recording" ]]
        }

        # Mutes the microphone again once the recording ends, however that happens. Waits
        # for the state to change because recording continues briefly after being stopped.
        remute_after() {
          state="$XDG_RUNTIME_DIR/voxtype/state"
          capturing() { [[ $(cat "$state" 2>/dev/null) == "recording" ]]; }

          # The daemon ignores us if it's still busy with the last dictation
          for (( i = 0; i < 20; i++ )); do
            if capturing; then break; fi
            sleep 0.1
          done
          while capturing; do sleep 0.1; done

          exec 9>"$XDG_RUNTIME_DIR/voxtype-record.lock"
          flock 9
          # A newer recording takes over responsibility for muting
          read -r owner source < "$remute" || exit 0
          [[ $owner == "$1" ]] || exit 0
          rm "$remute"
          wpctl set-mute "$source" 1
        }

        start() {
          systemctl is-active --quiet --user voxtype.service || exit 1
          # @DEFAULT_AUDIO_SOURCE@ can resolve to a sink if no sources exist
          wpctl inspect @DEFAULT_AUDIO_SOURCE@ | grep 'media\.class' | grep -q '"Audio/Source' || exit 1
          # The default could change whilst recording so remember which one we unmuted
          source=$(wpctl inspect @DEFAULT_AUDIO_SOURCE@ | grep -oP '^id \K\d+')
          if [[ $(wpctl get-volume "$source") == *MUTED* ]]; then
            echo "$now $source" > "$remute"
          elif [[ -e $remute ]]; then
            # Only unmuted because the last recording hasn't muted it again yet
            read -r _ previous < "$remute"
            echo "$now $previous" > "$remute"
          fi
          if [[ -e $remute ]]; then
            # Must not inherit the lock
            remute_after "$now" 9>&- &
          fi
          wpctl set-mute "$source" 0
          ${voxtype} record start || exit 1
          echo "$now" > "$held"
        }

        case "$1" in
          press)
            rm -f "$held"
            if recording; then ${voxtype} record stop; else start; fi
            ;;
          release)
            # Missing if the press stopped a recording or it was cancelled
            [[ -e $held ]] || exit 0
            pressed=$(< "$held")
            rm "$held"
            if (( now - pressed >= tap_ms )); then ${voxtype} record stop; fi
            ;;
          cancel)
            rm -f "$held"
            ${voxtype} record cancel
            ;;
        esac
      '';
    }
  );
in
{
  home.packages = [
    package
    setBackend
  ];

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
      ExecStart = daemon;
      Restart = "on-failure";
      RestartSec = 5;
      # Otherwise quickshell would keep showing a recording if we get killed
      ExecStopPost = "${getExe' pkgs.coreutils "rm"} -f %t/voxtype/state";
    };

    Install.WantedBy = [ "graphical-session.target" ];
  };

  ns.desktop = {
    hyprland.binds = [
      (mkHyprBind "mod" "V" ''hl.dsp.exec_cmd("${record} press")'')
      (mkHyprBind "mod" "V" ''hl.dsp.exec_cmd("${record} release"), { release = true }'')
      (mkHyprBind "mod_shift" "V" ''hl.dsp.exec_cmd("${copyLast}")'')
    ];

    services.quickshell = {
      dictationStateDir = "voxtype";
      dictationCancelCommand = "${record} cancel";
    };
  };
}
