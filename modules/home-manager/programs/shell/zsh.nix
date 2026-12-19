{
  lib,
  pkgs,
  config,
  osConfig,
}:
let
  inherit (lib) mkIf singleton;
in
{
  enableOpt = false;

  programs.zsh = {
    enable = true;
    autosuggestion.enable = true;
    enableCompletion = true;
    dotDir = "${config.xdg.configHome}/zsh";

    plugins = singleton {
      name = "zsh-vi-mode";
      file = "share/zsh-vi-mode/zsh-vi-mode.plugin.zsh";
      src = pkgs.zsh-vi-mode;
    };

    syntaxHighlighting = {
      enable = true;
      styles = {
        path = "none";
        path_prefix = "none";
        unknown-token = "fg=red";
        precommand = "fg=green";
      };
    };

    history = {
      path = "${config.xdg.stateHome}/zsh/zsh_history";
      extended = true;
      ignoreDups = true;
      ignoreSpace = true;
      expireDuplicatesFirst = true;
      size = 500000;
    };

    shellAliases = {
      cat = "bat -pp --theme=base16";
      reload = "exec zsh";
      dupe =
        mkIf config.${lib.ns}.desktop.enable
          "app2unit -t service -T -e zsh '-c' \"cd '$(pwd)'; zsh -i\"";
    };

    envExtra =
      mkIf (osConfig != null) # bash
        ''
          # Fix for `nix develop` making our default shell bash
          export SHELL=/run/current-system/sw/bin/zsh
        '';

    initContent =
      lib.mkBefore # bash
        ''
          if [[ -z $ZELLIJ ]]; then
            function set_term_title() {
              print -Pn "\e]2;$1\a"
            }

            function preexec_update_title() {
              set_term_title "%~: $1"
            }

            add-zsh-hook preexec preexec_update_title
          else
            local -a zellij_cwd_cmds=(l ls ll la lll cd pwd rm)
            local -a zellij_ignore_cmds=(clear exit)
            local zellij_show_cwd=0
            local zellij_claude=0

            # Unless forced, a tab named "claude" is left alone
            function zellij_rename_tab() {
              {
                # Zellij has a bug where it gets stuck waiting for a reply from
                # the IPC socket with high CPU usage
                local line=''${(M)''${(f)"$(timeout -k 1 2 zellij action list-panes -t)"}:#*"  terminal_$ZELLIJ_PANE_ID  "*}
                [[ -n $line ]] || return
                [[ -z $2 && $line == *"  claude  terminal_"* ]] && return
                timeout -k 1 2 zellij action rename-tab-by-id "''${line%% *}" "$1"
              } &>/dev/null &!
            }

            function precmd_zellij_cwd_title() {
              if (( zellij_show_cwd || zellij_claude )); then
                local dir="''${PWD##*/}/"
                [[ "$PWD" == "$HOME" ]] && dir="~"
                zellij_rename_tab "$dir" ''${zellij_claude:#0}
                zellij_show_cwd=0
                zellij_claude=0
              fi
            }

            function preexec_zellij_process_title() {
              if [[ -n $ZELLIJ ]]; then
                local -a cmd=(''${(z)1})
                local process_name=''${cmd[1]:t}
                if [[ -n $process_name ]]; then
                  if (( ''${zellij_ignore_cmds[(Ie)$process_name]} )); then
                    return
                  elif (( ''${zellij_cwd_cmds[(Ie)$process_name]} )); then
                    zellij_show_cwd=1
                  elif [[ $process_name == claude ]]; then
                    zellij_claude=1
                    zellij_rename_tab claude force
                  else
                    zellij_show_cwd=0
                    zellij_rename_tab "''${process_name[1,20]}"
                  fi
                fi
              else
                set_term_title "%~: $1"
              fi
            }

            add-zsh-hook preexec preexec_zellij_process_title
            add-zsh-hook precmd precmd_zellij_cwd_title

            # Set the initial tab name to the cwd
            zellij_show_cwd=1
            precmd_zellij_cwd_title
          fi

          function zvm_config() {
            ZVM_LINE_INIT_MODE=$ZVM_MODE_INSERT
            ZVM_VI_INSERT_ESCAPE_BINDKEY=jk
            ZVM_KEYTIMEOUT=0.6
            # Load the plugin straight away so we don't have to deal with keybind
            # order for things like fzf
            ZVM_INIT_MODE=sourcing
          }

          function zvm_after_lazy_keybindings() {
            zvm_define_widget jump_start_of_line
            zvm_define_widget jump_end_of_line
            zvm_bindkey vicmd 'H' vi-first-non-blank
            zvm_bindkey vicmd 'L' vi-end-of-line
            zvm_bindkey visual 'H' vi-first-non-blank
            zvm_bindkey visual 'L' vi-end-of-line
          }

          setopt interactivecomments

          reboot() {
            read -q "REPLY?Are you sure you want to reboot? (y/N)"
            if [[ $REPLY =~ ^[Yy]$ ]]; then
              command reboot
            fi
          }

          edit-home-file() {
            if [ -z "$1" ] || [ ! -e "$1" ]; then
              echo "Usage: edit-home-file <file_path>"
              return 1
            fi

            file_path="$1"
            dir_path=$(dirname "$file_path")
            file_name=$(basename -- "$file_path")

            copy_path="$dir_path/''${file_name%.*}.copy.''${file_name##*.}"
            cat "$file_path" > "$copy_path" && rm "$file_path" && mv "$copy_path" "$file_path"
            $EDITOR "$file_path"
          }

          edit-script() {
            if [[ $# -lt 1 ]]; then
              echo "edit-script <command>"
              return 1
            fi

            local cmd="$1"
            local src
            if ! src=$(command -v "$cmd" 2>/dev/null); then
              echo "error: command '$cmd' does not exist"
              return 1
            fi

            local real=$(readlink -f "$src")
            if [[ ! -f "$real" ]]; then
              echo "error: '$real' is not a file"
              return 1
            fi

            if [[ -f "$cmd" ]]; then
              echo "error: file with name '$cmd' already exists in cwd"
              return 1
            fi

            cp "$real" "$cmd"
            chmod u+rwx "$cmd"
            $EDITOR "$cmd"
          }
        '';
  };

  ns.persistence.directories = [
    ".config/zsh" # for zcompdump
    ".local/state/zsh"
    ".cache/zsh"
  ];
}
