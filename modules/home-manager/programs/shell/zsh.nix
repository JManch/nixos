{
  lib,
  pkgs,
  config,
  osConfig,
}:
let
  inherit (lib) mkIf optionalString singleton;

  # Tells zellij when sudo has been waiting for authentication for a while, usually
  # because something else ran it and we didn't notice. Doesn't affect sudo itself.
  sudoWithStatus = pkgs.writeShellScriptBin "sudo" ''
    status() {
      printf '\e]7501;id=sudo:%s\a' "$1" > /dev/tty
    }

    # It starts a child process, or gets replaced, once it's allowed to run the command
    waiting() {
      [[ $(< /proc/$$/comm) == "sudo" && -z $(< /proc/$$/task/$$/children) ]]
    }

    # Double fork because otherwise it would be a child of sudo
    (
      (
        sleep 3
        if waiting; then
          status "state=blocked:kind=auth:app=sudo:title=$(printf "Waiting for authentication" | base64)"
          while waiting; do
            sleep 0.5
          done
          status "state=clear"
        fi
      ) &
    ) < /dev/null &> /dev/null

    exec /run/wrappers/bin/sudo "$@"
  '';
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
            ${optionalString (osConfig != null) "path=(${sudoWithStatus}/bin $path)"}
            local -a zellij_cwd_cmds=(l ls ll la lll cd pwd rm)
            local -a zellij_ignore_cmds=(clear exit)
            local zellij_show_cwd=0
            local -a zellij_agents=(claude pi)
            local zellij_agent=""
            local zellij_agent_follower=0
            local zellij_command_running=0

            # Unless forced, tabs with an agent in them are left alone
            function zellij_rename_tab() {
              {
                # Zellij has a bug where it gets stuck waiting for a reply from
                # the IPC socket with high CPU usage
                local line=''${(M)''${(f)"$(timeout -k 1 2 zellij action list-panes -t)"}:#*"  terminal_$ZELLIJ_PANE_ID  "*}
                [[ -n $line ]] || return
                [[ -z $2 && $line == *"  "(''${(j:|:)~zellij_agents})(|: *)"  "*"terminal_"* ]] && return
                timeout -k 1 2 zellij action rename-tab-by-id "''${line%% *}" "$1"
              } &>/dev/null &!
            }

            # Agents put the name of the session in the title of the pane. Runs in its
            # own process group until it gets killed.
            function zellij_follow_agent_title() {
              {
                local agent=$1 event tab title last
                zellij events --no-initial-state -t pane_renamed pane_closed -p "terminal_$ZELLIJ_PANE_ID" | while read -r event; do
                  [[ $event == *'"event":"pane_closed"'* ]] && kill 0
                  IFS=$'\t' read -r tab title <<< "$(${lib.getExe pkgs.jq} -r '[.tab_id, .title] | @tsv' <<< "$event")"
                  if [[ $agent == pi ]]; then
                    # π - <session> - <directory>
                    title=''${title#π - }
                    [[ $title == "''${PWD:t}" ]] && title="" || title=''${title% - "''${PWD:t}"}
                  else
                    # There's a symbol that changes whilst it's busy at the start
                    [[ $title == [^[:alnum:]]" "* ]] && title=''${title#* }
                    [[ -z $title ]] && continue
                    [[ $title == "Claude Code" ]] && title=""
                  fi
                  title="$agent''${title:+: ''${title[1,30]}}"
                  [[ $title == "$last" ]] && continue
                  last=$title
                  timeout -k 1 2 zellij action rename-tab-by-id "$tab" "$title"
                done
              } &>/dev/null &!
              zellij_agent_follower=$!
            }

            function precmd_zellij_cwd_title() {
              if (( zellij_agent_follower )); then
                kill -- "-$zellij_agent_follower" 2>/dev/null
                zellij_agent_follower=0
              fi
              if (( zellij_show_cwd )) || [[ -n $zellij_agent ]]; then
                local dir="''${PWD##*/}/"
                [[ "$PWD" == "$HOME" ]] && dir="~"
                zellij_rename_tab "$dir" $zellij_agent
                zellij_show_cwd=0
                zellij_agent=""
              fi
            }

            function preexec_zellij_process_title() {
              if [[ -n $ZELLIJ ]]; then
                local -a cmd=(''${(z)1})
                local process_name=''${cmd[1]:t}
                [[ $process_name == (claude|pi)-hass ]] && process_name=''${process_name%-hass}
                if [[ -n $process_name ]]; then
                  if (( ''${zellij_ignore_cmds[(Ie)$process_name]} )); then
                    return
                  elif (( ''${zellij_cwd_cmds[(Ie)$process_name]} )); then
                    zellij_show_cwd=1
                  elif (( ''${zellij_agents[(Ie)$process_name]} )); then
                    zellij_agent=$process_name
                    zellij_rename_tab $process_name force
                    zellij_follow_agent_title $process_name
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

            # Tell zellij when commands start and whether they succeed. Its
            # desktop app then shows failed and long running commands.
            function precmd_zellij_command_status() {
              local exit_code=$?
              (( zellij_command_running )) && printf '\e]133;D;%s\a' $exit_code
              zellij_command_running=0
              printf '\e]133;A\a'
            }

            # Commands that only follow something never finish so they shouldn't count as working
            local zellij_follow_regex='(^|[|;&[:cntrl:]] *)(sudo )?((journalctl|tail) ([^|;&]* )?(-[a-zA-Z]*[fF]|--follow)|dmesg ([^|;&]* )?(-[a-zA-Z]*w|--follow)|(watch|ping) )'

            function preexec_zellij_command_status() {
              [[ $3 =~ $zellij_follow_regex ]] && return
              zellij_command_running=1
              printf '\e]133;C;cmdline=%s\a' "''${(q)1}"
            }

            add-zsh-hook preexec preexec_zellij_command_status
            add-zsh-hook precmd precmd_zellij_command_status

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
