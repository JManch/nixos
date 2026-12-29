{
  lib,
  cfg,
  pkgs,
  config,
  pins,
  osConfig,
}:
let
  inherit (lib)
    ns
    mkIf
    getExe
    getExe'
    optional
    optionalAttrs
    optionalString
    mkEnableOption
    ;
  inherit (lib.${ns}) mkHyprBind mkHyprExec;
  inherit (config.${ns}) desktop;
  inherit (config.home) homeDirectory;
  inherit (config.${ns}.programs.desktop) mpv;
  inherit (osConfig.${ns}.core) device;
  impermanence = osConfig.${ns}.system.impermanence or null;
in
{
  opts = {
    backup = mkEnableOption "Firefox backup";
    hideToolbar = mkEnableOption "automatic toolbar hiding";
    runInRam = mkEnableOption "running Firefox in RAM";

    uiScale = lib.mkOption {
      type = lib.types.float;
      default = -1.0;
      description = "UI scaling factor";
    };
  };

  asserts = [
    (cfg.runInRam -> impermanence.enable or false)
    "Firefox run in RAM option can only be used on hosts with impermanence enabled"
    (cfg.hideToolbar -> !pkgs.stdenv.hostPlatform.isDarwin)
    "Hide toolbar does not currently work on darwin because of how we hardcode the userChrome.css path to avoid IFD"
  ];

  programs.firefox = {
    enable = true;

    package =
      # Can't use pkgs.symlinkJoin here because home-manager wraps this package
      pkgs.firefox.overrideAttrs (old: {
        buildCommand =
          let
            systemctl = getExe' pkgs.systemd "systemctl";
            osd = lib.${ns}.osdCommand pkgs desktop.services.quickshell;
          in
          # Setting MESA_SHADER_CACHE_DIR here fixes the following log spam:
          # Failed to create /home/joshua/.cache for shader cache (Permission denied)---disabling.
          # I've got no idea why firefox can't access ~/.cache
          # Same issue but with flatpak: https://github.com/zen-browser/desktop/issues/2767
          # bash
          ''
            ${old.buildCommand}
            wrapProgram $out/bin/firefox \
              --set MESA_SHADER_CACHE_DIR "${homeDirectory}/.mozilla/.cache" \
              ${optionalString cfg.runInRam ''
                --run "${systemctl} is-active --quiet --user firefox-persist-init \
                              || { ${osd} status 󰈹 'Firefox' 'Still syncing' off; exit 0; }"''}
          '';
      });

    # Not switching to the new xdg dir layout because multiple dirs slightly
    # complicates our run-in-ram script
    configPath = ".mozilla/firefox";

    profiles = {
      default = {
        id = 0;
        name = "default";
        isDefault = true;

        settings = {
          # General
          "general.autoScroll" = true; # middle-click scrolling
          "toolkit.legacyUserProfileCustomizations.stylesheets" = true; # enable userChrome.css modifications
          "dom.security.https_only_mode" = true;
          "media.hardware-video-decoding-vulkan.enabled" = true; # prefer vulkan decode (had bad experience with vaapi)
          "media.hardware-video-decoding-vulkan.direct-export.enabled" = true;
          "media.webrtc.camera.allow-pipewire" = true; # otherwise the bar can't tell when the camera is in use

          # UI
          "layout.css.devPixelsPerPx" = cfg.uiScale;
          "browser.compactmode.show" = true;
          "browser.uidensity" = 1;
          "browser.urlbar.suggest.engines" = false;
          "browser.urlbar.suggest.openpage" = false;
          "browser.urlbar.suggest.quicksuggest.sponsored" = false;
          "browser.urlbar.suggest.quicksuggest.nonsponsored" = false;
          "browser.toolbars.bookmarks.visibility" = "never";
          "browser.newtabpage.activity-stream.showSponsored" = false;
          "browser.newtabpage.activity-stream.showSponsoredTopSites" = false;
          "browser.newtabpage.activity-stream.default.sites" = "";
          "browser.newtabpage.activity-stream.feeds.telemetry" = false;
          "browser.newtabpage.activity-stream.telemetry" = false;
          "browser.newtabpage.activity-stream.feeds.system.topstories" = false;
          "browser.newtabpage.activity-stream.improvesearch.topSiteSearchShortcuts" = false;
          "browser.newtabpage.activity-stream.widgets.enabled" = false;
          "media.videocontrols.picture-in-picture.video-toggle-enabled" = false;
          "findbar.highlightAll" = true;

          # QOL
          "signon.rememberSignons" = false;
          "layout.word_select.eat_space_to_next_word" = false;
          "browser.download.useDownloadDir" = false;
          "browser.aboutConfig.showWarning" = false;
          "extensions.formautofill.creditCards.enabled" = false;

          # Privacy
          "privacy.fingerprintingProtection" = true;
          "browser.contentblocking.category" = "strict";
          "privacy.globalprivacycontrol.enabled" = true;
          "extensions.getAddons.showPane" = false;
          "extensions.htmlaboutaddons.recommendations.enabled" = false;
          "browser.discovery.enabled" = false;
          "datareporting.policy.dataSubmissionEnabled" = false;
          "datareporting.healthreport.uploadEnabled" = false;
          "toolkit.telemetry.enabled" = false;
          "toolkit.telemetry.unified" = false;
          "toolkit.telemetry.coverage.opt-out" = true;
          "toolkit.coverage.opt-out" = true;
          "toolkit.coverage.endpoint.base" = "";
          "browser.ping-centre.telemetry" = false;
          "breakpad.reportURL" = "";
          "browser.tabs.crashReporting.sendReport" = false;
          "browser.crashReports.unsubmittedCheck.autoSubmit2" = false;
          "captivedetect.canonicalURL" = "";
          "network.captive-portal-service.enabled" = false;
          "network.connectivity-service.enabled" = false;
          "app.normandy.enabled" = false;
          "app.normandy.api_url" = "";
          "app.shield.optoutstudies.enabled" = false;
        }
        // optionalAttrs (device.type != "laptop") {
          # Scrolling
          "mousewheel.default.delta_multiplier_x" = 99;
          "mousewheel.default.delta_multiplier_y" = 99;
          "mousewheel.default.delta_multiplier_z" = 99;
          "general.smoothScroll" = true;
          "general.smoothScroll.lines.durationMaxMS" = 125;
          "general.smoothScroll.lines.durationMinMS" = 125;
          "general.smoothScroll.mouseWheel.durationMaxMS" = 200;
          "general.smoothScroll.mouseWheel.durationMinMS" = 100;
          "general.smoothScroll.other.durationMaxMS" = 125;
          "general.smoothScroll.other.durationMinMS" = 125;
          "general.smoothScroll.pages.durationMaxMS" = 125;
          "general.smoothScroll.pages.durationMinMS" = 125;
          "mousewheel.system_scroll_override_on_root_content.horizontal.factor" = 175;
          "mousewheel.system_scroll_override_on_root_content.vertical.factor" = 175;
          "toolkit.scrollbox.horizontalScrollDistance" = 6;
          "toolkit.scrollbox.verticalScrollDistance" = 2;
        };

        userChrome = mkIf (!cfg.hideToolbar) ''
          * {
            font-family: "${desktop.style.font.family}" !important;
            font-size: 15px !important;
          }
        '';
      };
    };
  };

  home.file.".mozilla/firefox/default/chrome/userChrome.css".source = mkIf cfg.hideToolbar (
    let
      font = pkgs.writeText "user-chrome-font.css" ''
        * {
          font-family: "${desktop.style.font.family}" !important;
          font-size: 15px !important;
        }
      '';
    in
    pkgs.runCommand "firefox-auto-hide-toolbar-css" { buildInputs = [ pkgs.gnused ]; } ''
      cat ${font} > $out
      cat ${pins.firefox-csshacks}/chrome/autohide_toolbox.css >> $out
      # Preferred activation distance
      sed 's/^  --uc-toolbox-rotation:.*/  --uc-toolbox-rotation: 70deg;/' -i $out
      # Without this replacement the tab bar has a black background
      substituteInPlace $out --replace-fail 'var(--lwt-accent-color,black)' 'var(--lwt-accent-color,-moz-dialog)'

      # Firefox draws a separator between the toolbar and the page. With the
      # toolbar hidden it shows as a line along the top of the window.
      cat >> $out <<'EOF'

      :root:not([mini-window]) #tabbrowser-tabpanels > :not(.split-view-panel) .browserContainer {
        border-block-start: none !important;
      }
      EOF
    ''
  );

  # Use systemd to synchronise Firefox data with persistent storage. Allows for
  # running Firefox on tmpfs with improved performance.

  # Ideally we would make the sync service a strict dependency of
  # graphical-session.target to ensure that firefox cannot be launched before
  # the sync has finished (if firefox launches it creates files and breaks
  # the sync). However, I don't want graphical-session.target to be delayed
  # ~10 secs every boot until the sync finishes. Instead, I wrap the firefox
  # package to prevent launch unless sync has finished. That way I can use
  # other applications until firefox is ready.
  systemd.user =
    let
      rsync = getExe pkgs.rsync;
      fd = getExe pkgs.fd;
      persistDir = "/persist/${homeDirectory}/.mozilla/";
      tmpfsDir = "${homeDirectory}/.mozilla/";

      syncToTmpfs = # bash
        ''
          # Do not delete the existing Nix store links when syncing
          ${fd} -Ht l --base-directory "${tmpfsDir}" | \
            ${rsync} -ah --no-links --delete --info=stats1 \
            --exclude-from=- "${persistDir}" "${tmpfsDir}"
        '';

      syncToPersist = # bash
        ''
          ${rsync} -ah --no-links --delete --info=stats1 \
            "${tmpfsDir}" "${persistDir}"
        '';
    in
    mkIf cfg.runInRam {
      services.firefox-persist-init = {
        Unit = {
          Description = "Firefox persist initialiser";
          X-SwitchMethod = "keep-old";
          # We don't want graphical-session.target activation to be delayed
          # until this service is active.
          After = [ "graphical-session.target" ];
          PartOf = [ "graphical-session.target" ];
          Requisite = [ "graphical-session.target" ];
        };

        Service = {
          Type = "oneshot";
          ExecStart =
            (pkgs.writeShellScript "firefox-persist-init" # bash
              ''
                if [ ! -e "${persistDir}" ]; then
                  ${syncToPersist}
                else
                  ${syncToTmpfs}
                fi
              ''
            ).outPath;
          # Backup on shutdown
          ExecStop = syncToPersist;
          RemainAfterExit = true;
        };

        Install.WantedBy = [ "graphical-session.target" ];
      };

      services.firefox-persist-sync = {
        Unit = {
          Description = "Firefox persist synchroniser";
          X-SwitchMethod = "keep-old";
          After = [ "firefox-persist-init.service" ];
          Requires = [ "firefox-persist-init.service" ];
          Requisite = [ "graphical-session.target" ];
        };

        Service = {
          Type = "oneshot";
          Slice = "background.slice";
          CPUSchedulingPolicy = "idle";
          # Sleep in an attempt to mitigate EXT4 file system corruption when resuming from hibernation
          ExecStartPre = "${getExe' pkgs.coreutils "sleep"} 30";
          IOSchedulingClass = "idle";
          ExecStart =
            (pkgs.writeShellScript "firefox-persist-sync" ''
              ${syncToPersist}
            '').outPath;
        };
      };

      timers.firefox-persist-sync = {
        Unit = {
          Description = "Firefox persist synchroniser timer";
          X-SwitchMethod = "keep-old";
          PartOf = [ "graphical-session.target" ];
        };

        Timer = {
          OnCalendar = "*:0/30";
        };

        Install.WantedBy = [ "graphical-session.target" ];
      };
    };

  # The extension must also be installed https://github.com/Baldomo/open-in-mpv
  home.packages = optional mpv.enable pkgs.open-in-mpv;
  xdg.mimeApps.defaultApplications = {
    "x-scheme-handler/mpv" = mkIf mpv.enable [ "open-in-mpv.desktop" ];

    # Set firefox as default browser
    "default-web-browser" = [ "firefox.desktop" ];
    "text/html" = [ "firefox.desktop" ];
    "x-scheme-handler/http" = [ "firefox.desktop" ];
    "x-scheme-handler/https" = [ "firefox.desktop" ];
  };

  ns.backups.firefox = mkIf cfg.backup {
    backend = "restic";
    paths = [ ".mozilla" ];
    backendOptions.exclude = [ ".cache" ];
    restore = mkIf cfg.runInRam {
      preRestoreScript = "systemctl stop --user firefox-persist-init";
      postRestoreScript = "systemctl start --user firefox-persist-init";
    };
  };

  ns.persistence.directories = mkIf (!cfg.runInRam) [
    ".mozilla"
    ".cache/mozilla"
  ];

  ns.desktop.hyprland = {
    binds = [
      (mkHyprExec "mod" "Backspace" "app2unit -t service firefox.desktop")
      (mkHyprBind "mod_shift" "Backspace" ''hl.dsp.focus({ workspace = "emptym" })'')
      (mkHyprExec "mod_shift" "Backspace" "app2unit -t service firefox.desktop")
    ];

    extraConf = # lua
      ''
        hl.window_rule({ match = { class = "firefox", title = "Extension: \\(Bitwarden Password Manager\\) - Bitwarden — Mozilla Firefox" }, no_screen_share = true })

        -- New windows, such as the one of bitwarden, are maximized if the previous one was. The
        -- title is only known after opening so this has to apply to all of them.
        hl.window_rule({ match = { class = "firefox" }, suppress_event = "maximize" })

        -- float bitwarden extension window
        hl.on("window.title", function(w)
          -- The name of the page is missing at first
          if w ~= nil and (w.title == "Extension: (Bitwarden Password Manager) - — Mozilla Firefox"
            or w.title == "Extension: (Bitwarden Password Manager) - Bitwarden — Mozilla Firefox") then
            hl.dispatch(hl.dsp.focus({ window = w }))
            hl.dispatch(hl.dsp.window.float({ action = "enable", window = w }))
            hl.dispatch(hl.dsp.window.resize(mon_px(0.2, 0.5, false, { relative = false, window = w })))
            hl.dispatch(hl.dsp.window.center({ window = w }))
          end
        end)
      '';
  };
}
