{ lib, cfg }:
let
  inherit (lib)
    types
    mkOption
    mkIf
    optional
    optionals
    all
    singleton
    mkMerge
    mapAttrsToList
    mkEnableOption
    ;
in
{
  opts.rooms = mkOption {
    type = types.attrsOf (
      types.submodule (
        { name, config, ... }:
        {
          options.lighting = mkOption {
            description = ''
              Modular smart lighting functionality for the room. Also generates
              lovelace cards that can be added to the room's dashboard. Smart
              lighting features include: (1) adaptive lighting that changes
              lighting color and brightness to match the sun (in bedrooms, the
              adaptive lighting schedule is synced with the users wake-up and
              sleep-time determined from their next phone alarm and desired
              sleep duration configured in the dashboard), (2) wake-up lighting
              that automatically turns on the lights 1 hour before wake-up time
              and gradually increases brightness, (3) automated lighting toggle
              based on luminence and presence in the room , and (4), automated
              sleep mode that dims the brightness and optionally turns off
              certain lights when the user's phone is placed on charge around
              sleep time.
            '';
            default = { };
            type = types.submodule {
              options = {
                enable = mkEnableOption "smart lighting integration";

                basicLights = mkEnableOption "basic lights that don't support warmth" // {
                  default = false;
                };

                wallSwitch.topic = mkOption {
                  type = with types; nullOr str;
                  default = null;
                  description = ''
                    Zigbee topic of wall switch in the room. A single flick
                    will toggle the lights whilst up to 3 repeated flicks will
                    send custom flicked events that other automations can
                    subscribe to.
                  '';
                };

                individualLights = mkOption {
                  type = with types; listOf str;
                  default = [ ];
                  description = ''
                    Entity IDs of individual lights in the room to add tiles for.
                    Lights in the floor plan don't need to be included.
                  '';
                };

                floorPlan = {
                  enable = mkEnableOption "floor plan lighting card";

                  mkFloorPlanLight = mkOption {
                    type = with types; functionTo (functionTo (functionTo attrs));
                    readOnly = true;
                    default = name: leftPos: topPos: {
                      inherit name leftPos topPos;
                    };
                  };

                  lights = mkOption {
                    description = "List of lights to create buttons for above the floorplan";
                    type = types.listOf (
                      types.submodule {
                        options = {
                          name = mkOption {
                            type = types.str;
                            example = "lounge_spot_ceiling_1";
                            description = "Light entity ID";
                          };

                          leftPos = mkOption {
                            type = types.int;
                          };

                          topPos = mkOption {
                            type = types.int;
                          };
                        };
                      }
                    );
                  };
                };

                wakeUpLights = {
                  enable = mkEnableOption ''
                    automatically turning on the lights 1 hour before the
                    alarm/wake-up time. Wake-up time will use the device's
                    next alarm if sleepTracking.useAlarm is enabled for the
                    room.
                  '';

                  lights = mkOption {
                    type = with types; listOf str;
                    default = [ ];
                    example = [ "light.joshua_spot_ceiling_3" ];
                    description = ''
                      Entity ids of lights to turn on for wake-up. When empty all
                      lights in the room are turned on.
                    '';
                  };
                };

                adaptiveLighting = {
                  enable = mkEnableOption "adaptive lighting";

                  lights = mkOption {
                    type = with types; nullOr (listOf str);
                    default = null;
                    description = ''
                      Lights that adaptive lighting controls. When null adaptive
                      lighting controls all lights in the room as a group. This is
                      preferred as it results in less zigbee network traffic.
                      Must be set for lights that are individually turned off to
                      stay off.
                    '';
                  };

                  takeOverControl =
                    mkEnableOption ''
                      allowing manual controls to override adaptive lighting. This
                      should only be enabled if really necessary as it has a
                      performance impact. It's required for sleep mode disabled
                      lights to stay off when controlling lights as a group.
                    ''
                    // {
                      default =
                        config.lighting.adaptiveLighting.lights == null
                        && config.lighting.adaptiveLighting.sleepMode.disabledLights != [ ];
                    };

                  minBrightness = mkOption {
                    type = types.int;
                    default = 20;
                  };

                  sleepMode = {
                    automate = mkEnableOption ''
                      automated sleep mode. Sleep mode enables 1 hour after sleep
                      time (or earlier if phone is plugged in time t satisfies
                      `sleep_time - 30mins <= t < wake_up_time - 1hour`). Sleep
                      mode always disables 1 hour before wake-up time.
                    '';

                    disabledLights = mkOption {
                      type = with types; listOf str;
                      default = [ ];
                      example = [ "light.joshua_bulb_ceiling" ];
                      description = "Entity ids of lights to turn off when sleep mode is enabled";
                    };

                    color = mkOption {
                      type = with types; nullOr (listOf int);
                      default = null;
                      example = [
                        255
                        0
                        0
                      ];
                      description = "Sleep mode rgb color. Leave null to use color temp";
                    };
                  };
                };

                automatedToggle = {
                  enable = mkEnableOption ''
                    automaticlly toggle the lights based on luminence and,
                    optionally, presence
                  '';

                  luminence = {
                    sensor = mkOption {
                      type = types.str;
                      default = "smoothed_solar_power";
                      description = ''
                        Entity ID of luminence sensor used to decide when lights should turn ON. This
                        can be a physical sensor inside the room. Turning lights OFF is always driven
                        by `sensor.smoothed_solar_power` rather than this sensor, because a sensor
                        inside the room sees the room's own lights and would otherwise turn them
                        straight back off after they turn on.
                      '';
                    };

                    threshold = mkOption {
                      type = types.float;
                      description = ''
                        Value of `luminence.sensor` below which lights will turn on.
                      '';
                    };
                  };

                  presenceTriggers = mkOption {
                    type = with types; listOf attrs;
                    default = [ ];
                    example = singleton {
                      platform = "state";
                      entity_id = "binary_sensor.ncase_m1_active";
                      from = null;
                    };
                    description = ''
                      Triggers that signify a change to presence in the room.
                      This can be presence enabling or disabling. Must be used
                      in conjunction with `presenceConditions` and
                      `absenceConditions` to have an effect.
                    '';
                  };

                  presenceConditions = mkOption {
                    type = with types; listOf attrs;
                    default = [ ];
                    example = [
                      {
                        condition = "state";
                        entity_id = "binary_sensor.ncase_m1_active";
                        state = "on";
                      }
                    ];
                    description = ''
                      Conditions for room presence that signifies lights should be
                      turned on.
                    '';
                  };

                  absenceConditions = mkOption {
                    type = with types; listOf attrs;
                    default = [ ];
                    example = [
                      {
                        condition = "state";
                        entity_id = "binary_sensor.ncase_m1_active";
                        state = "off";
                      }
                    ];
                    description = ''
                      Conditions for room absence that signifies lights should
                      be turned off.
                    '';
                  };

                  offDelay = mkOption {
                    type = types.nullOr types.int;
                    default = null;
                    description = ''
                      Delay lighting switch off this many seconds after
                      presence is no longer detected. Useful for less accurate
                      presence sensors which may trigger before leaving the
                      room.
                    '';
                  };
                };
              };
            };
          };

          config.lovelace.sections = optional config.lighting.enable {
            title = "Lighting";
            priority = 1;
            type = "grid";
            cards =
              let
                inherit (config.lighting)
                  floorPlan
                  individualLights
                  adaptiveLighting
                  wakeUpLights
                  basicLights
                  automatedToggle
                  ;
              in
              [
                {
                  type = "button";
                  name = "Toggle";
                  entity = "light.${name}_lights";
                  layout_options = {
                    grid_columns = 1;
                    grid_rows = if basicLights then 2 else 3;
                  };
                }
                {
                  type = "tile";
                  entity = "light.${name}_lights";
                  name = "All Lights";
                  layout_options = {
                    grid_columns = 3;
                    grid_rows = if basicLights then 2 else 3;
                  };
                  features = [
                    { type = "light-brightness"; }
                  ]
                  ++ optional (!basicLights) { type = "light-color-temp"; };
                }
              ]
              ++ optional automatedToggle.enable {
                name = "Automated Toggle";
                type = "tile";
                entity = "input_boolean.${name}_automated_lights_toggle";
                layout_options = {
                  grid_columns = 4;
                  grid_rows = 1;
                };
              }
              ++ optional floorPlan.enable {
                image = "media-source://media_source/local/${name}_floorplan.png";
                type = "picture-elements";
                elements = map (light: {
                  entity = "light.${light.name}";
                  type = "state-icon";
                  tap_action.action = "toggle";
                  hold_action.action = "more-info";
                  style = {
                    background = "rgba(0, 0, 0, 0.8)";
                    border-radius = "50%";
                    left = "${toString light.leftPos}%";
                    top = "${toString light.topPos}%";
                  };
                }) floorPlan.lights;
              }
              ++ map (light: {
                type = "tile";
                entity = "light.${light}";
                visibility = singleton {
                  condition = "state";
                  entity = "light.${light}";
                  state_not = "unavailable";
                };
              }) individualLights
              ++ optionals adaptiveLighting.enable [
                {
                  name = "Adaptive Lighting";
                  type = "tile";
                  entity = "switch.adaptive_lighting_${name}_adaptive_lighting";
                  layout_options = {
                    grid_columns = 4;
                    grid_rows = 1;
                  };
                }
                {
                  name = "Sleep Mode";
                  type = "tile";
                  entity = "switch.adaptive_lighting_sleep_mode_${name}_adaptive_lighting";
                  layout_options = {
                    grid_columns = if (!wakeUpLights.enable) then 4 else 2;
                    grid_rows = 1;
                  };
                }
              ]
              ++ optional wakeUpLights.enable {
                name = "Wake Up Lights";
                type = "tile";
                entity = "input_boolean.${name}_wake_up_lights";
                layout_options = {
                  grid_columns = if (!adaptiveLighting.enable) then 4 else 2;
                  grid_rows = 1;
                };
              };
          };
        }
      )
    );
  };

  asserts = [
    (all (x: x == true) (
      mapAttrsToList (
        _: roomCfg: roomCfg.lighting.wakeUpLights.enable -> roomCfg.sleepTracking.enable
      ) cfg.rooms
    ))
    "Home Assistant wake up lights require sleep tracking to be enabled"
  ];

  services.home-assistant.config = mkMerge (
    mapAttrsToList (
      room: roomCfg:
      let
        inherit (roomCfg) formattedRoomName;
        inherit (roomCfg.sleepTracking)
          useAlarm
          wakeUpTimestamp
          sleepTimestamp
          sleepDuration
          ;
        cfg' = roomCfg.lighting;
      in
      mkIf cfg'.enable (mkMerge [
        (mkIf cfg'.wakeUpLights.enable {
          automation =
            singleton {
              alias = "${formattedRoomName} Wake Up Lights";
              trace.stored_traces = 5;
              mode = "single";
              trigger = singleton {
                platform = "template";
                value_template = "{{ (now().timestamp() + 60*60) | round(0) == ${wakeUpTimestamp} }}";
              };
              condition = singleton {
                condition = "state";
                entity_id = "input_boolean.${room}_wake_up_lights";
                state = "on";
              };
              action = singleton {
                action = "light.turn_on";
                target.entity_id =
                  if cfg'.wakeUpLights.lights == [ ] then "light.${room}_lights" else cfg'.wakeUpLights.lights;
              };
            }
            ++ optional cfg'.adaptiveLighting.enable {
              alias = "${formattedRoomName} Lighting Sun Times";
              trace.stored_traces = 5;
              mode = "single";
              trigger = [
                {
                  platform = "homeassistant";
                  event = "start";
                }
                {
                  platform = "state";
                  entity_id = [ "input_number.${room}_sleep_duration" ];
                  from = null;
                }
              ]
              ++ (
                if (!useAlarm) then
                  singleton {
                    platform = "state";
                    entity_id = [ "input_datetime.${room}_wake_up_time" ];
                    from = null;
                  }
                else
                  [
                    {
                      platform = "state";
                      entity_id = [ "sensor.${roomCfg.deviceId}_next_alarm" ];
                      from = null;
                    }
                    {
                      platform = "state";
                      entity_id = [ "sensor.${roomCfg.deviceId}_next_alarm" ];
                      to = "unavailable";
                      for.minutes = 5;
                    }
                  ]
              );
              action =
                let
                  unavailableConditions =
                    addFor:
                    singleton {
                      condition = "state";
                      entity_id = "input_number.${room}_sleep_duration";
                      state = "unavailable";
                    }
                    ++ singleton (
                      if useAlarm then
                        {
                          condition = "state";
                          entity_id = "sensor.${roomCfg.deviceId}_next_alarm";
                          state = "unavailable";
                          # Alarm has to be unavailable for 5 minutes for it to be considered unavailable
                          # and for adaptive lighting to be reset to default. This is because when the
                          # alarm goes off the next alarm entity becomes unavailable for a few seconds.
                          # This resets adaptive lighting and potentially potentially flashbangs you when
                          # waking up.
                          for = mkIf addFor { minutes = 5; };
                        }
                      else
                        {
                          condition = "state";
                          entity_id = "input_datetime.${room}_wake_up_time";
                          state = "unavailable";
                        }
                    );
                in
                singleton {
                  choose = [
                    {
                      conditions = singleton {
                        condition = "not";
                        conditions = unavailableConditions false;
                      };
                      sequence = singleton {
                        action = "adaptive_lighting.change_switch_settings";
                        data = {
                          entity_id = "switch.adaptive_lighting_${room}_adaptive_lighting";
                          use_defaults = "current";
                          sunrise_time = "{{ ${wakeUpTimestamp} | timestamp_custom('%H:%M:%S') }}";
                          # Set sunset 1.5 hours before sleep time so that lights
                          # will reach minimum brightness at sleep time
                          sunset_time = "{{ (${sleepTimestamp} - 1.5*60*60) | timestamp_custom('%H:%M:%S') }}";
                        };
                      };
                    }
                    {
                      conditions = singleton {
                        condition = "or";
                        conditions = unavailableConditions true;
                      };
                      sequence = singleton {
                        action = "adaptive_lighting.change_switch_settings";
                        data = {
                          entity_id = "switch.adaptive_lighting_${room}_adaptive_lighting";
                          use_defaults = "configuration";
                        };
                      };
                    }
                  ];
                };
            };

          input_boolean."${room}_wake_up_lights" = {
            name = "${formattedRoomName} Wake Up Lights";
            icon = "mdi:weather-sunset-up";
          };
        })

        (mkIf cfg'.adaptiveLighting.enable {
          adaptive_lighting = singleton {
            name = "${formattedRoomName} Adaptive Lighting";
            # expand_light_groups (on by default) does not work with Zigbee2MQTT groups
            lights =
              if cfg'.adaptiveLighting.lights == null then
                [ "light.${room}_lights" ]
              else
                cfg'.adaptiveLighting.lights;
            min_brightness = cfg'.adaptiveLighting.minBrightness;
            max_color_temp = 4500;
            sleep_brightness = 5;
            sunrise_time = "07:00:00";
            sunset_time = "22:30:00";
            brightness_mode = "tanh";
            brightness_mode_time_dark = 3600;
            brightness_mode_time_light = 900;
            take_over_control = cfg'.adaptiveLighting.takeOverControl;
            skip_redundant_commands = true;
            sleep_rgb_or_color_temp =
              if (cfg'.adaptiveLighting.sleepMode.color == null) then "color_temp" else "rgb_color";
            sleep_color_temp = mkIf (cfg'.adaptiveLighting.sleepMode.color == null) 1000;
            sleep_rgb_color = mkIf (
              cfg'.adaptiveLighting.sleepMode.color != null
            ) cfg'.adaptiveLighting.sleepMode.color;
          };

          automation =
            optional (cfg'.adaptiveLighting.sleepMode.disabledLights != [ ]) {
              alias = "${formattedRoomName} Sleep Mode Lights Toggle";
              trace.stored_traces = 5;
              mode = "single";
              trigger = [
                {
                  platform = "state";
                  entity_id = [ "switch.adaptive_lighting_sleep_mode_${room}_adaptive_lighting" ];
                  from = null;
                }
                {
                  platform = "state";
                  entity_id = [ "light.${room}_lights" ];
                  to = "on";
                  id = "lights_on";
                }
              ];
              condition = singleton {
                condition = "state";
                entity_id = "switch.adaptive_lighting_${room}_adaptive_lighting";
                state = "on";
              };
              action = [
                { delay.seconds = 2; }
                {
                  choose = [
                    {
                      conditions = singleton {
                        condition = "state";
                        entity_id = "switch.adaptive_lighting_sleep_mode_${room}_adaptive_lighting";
                        state = "on";
                      };
                      sequence = singleton {
                        action = "light.turn_off";
                        target.entity_id = cfg'.adaptiveLighting.sleepMode.disabledLights;
                      };
                    }
                    {
                      conditions = singleton {
                        condition = "and";
                        conditions = [
                          {
                            condition = "state";
                            entity_id = "switch.adaptive_lighting_sleep_mode_${room}_adaptive_lighting";
                            state = "off";
                          }
                          {
                            condition = "state";
                            entity_id = "light.${room}_lights";
                            state = "on";
                          }
                          {
                            condition = "not";
                            conditions = singleton {
                              condition = "trigger";
                              id = [ "lights_on" ];
                            };
                          }
                        ];
                      };
                      sequence = singleton {
                        action = "light.turn_on";
                        target.entity_id = cfg'.adaptiveLighting.sleepMode.disabledLights;
                      };
                    }
                  ];
                }
              ];
            }
            ++ optional (cfg'.adaptiveLighting.sleepMode.automate && cfg'.wakeUpLights.enable) {
              alias = "${formattedRoomName} Sleep Mode Toggle";
              trace.stored_traces = 5;
              mode = "single";
              trigger = [
                {
                  platform = "state";
                  entity_id = [ "binary_sensor.${roomCfg.deviceId}_is_charging" ];
                  from = "off";
                  to = "on";
                }
                {
                  # 1 hour before wake-up time (1 min earlier to run before wake-up lights)
                  platform = "template";
                  value_template = "{{ (now().timestamp() + 61*60) | round(0) == ${wakeUpTimestamp} }}";
                }
                {
                  # 1 hour after sleep time
                  platform = "template";
                  value_template = "{{ (now().timestamp() - 60*60) | round(0) == ${sleepTimestamp} }}";
                }
                {
                  platform = "state";
                  entity_id = [ "input_number.${room}_sleep_duration" ];
                  from = null;
                }
              ]
              ++ singleton (
                if useAlarm then
                  {
                    platform = "state";
                    entity_id = [ "sensor.${roomCfg.deviceId}_next_alarm" ];
                    from = null;
                  }
                else
                  {
                    platform = "state";
                    entity_id = [ "input_datetime.${room}_wake_up_time" ];
                    from = null;
                  }
              );
              condition = singleton {
                condition = "state";
                entity_id = "switch.adaptive_lighting_${room}_adaptive_lighting";
                state = "on";
              };
              action = singleton {
                choose =
                  let
                    timeToWake = "(${wakeUpTimestamp} - (now().timestamp() | round(0)))";
                  in
                  [
                    {
                      conditions = singleton {
                        condition = "template";
                        value_template = "{{ (${wakeUpTimestamp} != 0) and (${timeToWake} <= ((${sleepDuration} + 0.5)*60*60) + 60) and (${timeToWake} > 61*60) }}";
                      };
                      sequence = singleton {
                        action = "switch.turn_on";
                        target.entity_id = "switch.adaptive_lighting_sleep_mode_${room}_adaptive_lighting";
                      };
                    }
                    {
                      conditions = singleton {
                        condition = "template";
                        value_template = "{{ (${wakeUpTimestamp} == 0) or (${timeToWake} > ((${sleepDuration} + 0.5)*60*60) + 60) or (${timeToWake} <= 61*60) }}";
                      };
                      sequence = singleton {
                        action = "switch.turn_off";
                        target.entity_id = "switch.adaptive_lighting_sleep_mode_${room}_adaptive_lighting";
                      };
                    }
                  ];
              };
            };
        })

        (
          let
            inherit (cfg'.automatedToggle)
              luminence
              absenceConditions
              presenceConditions
              presenceTriggers
              ;
            hasBlinds = roomCfg.blinds.entities != [ ];
            upperSolarThreshold = 2; # lights turn off above this power gen
          in
          mkIf cfg'.automatedToggle.enable {
            automation = [
              {
                alias = "${formattedRoomName} Lights Toggle";
                trace.stored_traces = 5;
                mode = "queued";
                triggers = [
                  {
                    platform = "numeric_state";
                    entity_id = [ "sensor.smoothed_solar_power" ];
                    above = upperSolarThreshold;
                    id = "luminence";
                  }
                  {
                    platform = "numeric_state";
                    entity_id = [ "sensor.${luminence.sensor}" ];
                    below = luminence.threshold;
                    id = "luminence";
                  }
                ]
                ++ optional hasBlinds {
                  platform = "state";
                  entity_id = [ "cover.${room}_blinds" ];
                  to = "open";
                  id = "luminence";
                }
                ++ presenceTriggers;
                conditions = singleton {
                  condition = "state";
                  entity_id = "input_boolean.${room}_automated_lights_toggle";
                  state = "on";
                };
                actions =
                  let
                    # `luminence.sensor` is below the lower threshold, i.e. the
                    # room is dark enough that lights should be on.
                    darkCondition = singleton {
                      condition = "numeric_state";
                      entity_id = "sensor.${luminence.sensor}";
                      below = luminence.threshold;
                    };

                    # Solar power is above the upper threshold, i.e. it's
                    # bright enough outside that lights should be off. If the
                    # room has blinds they must also be open.
                    brightCondition =
                      singleton {
                        condition = "numeric_state";
                        entity_id = "sensor.smoothed_solar_power";
                        above = upperSolarThreshold;
                      }
                      ++ optional hasBlinds {
                        condition = "state";
                        entity_id = "cover.${room}_blinds";
                        state = "open";
                      };

                    triggeredByLuminence =
                      yes:
                      singleton (
                        if yes then
                          {
                            condition = "trigger";
                            id = [ "luminence" ];
                          }
                        else
                          {
                            condition = "not";
                            conditions = singleton {
                              condition = "trigger";
                              id = [ "luminence" ];
                            };
                          }
                      );

                    timeToWake = "(${wakeUpTimestamp} - (now().timestamp() | round(0)))";
                    isSleeping =
                      yes:
                      singleton {
                        condition = "template";
                        value_template = "{{ ${wakeUpTimestamp} != 0 and ${
                          if yes then
                            # 30 minute grace period after wake-up to account for lie-ins
                            "${timeToWake} <= ${sleepDuration}*60*60 or ${timeToWake} >= 23.5*60*60"
                          else
                            "${timeToWake} > ${sleepDuration}*60*60"
                        } }}";
                      };
                  in
                  singleton {
                    "if" =
                      presenceConditions
                      ++ darkCondition
                      # If the room has sleep tracking we can add an additional check to ensure that
                      # lights do not turn on whilst sleeping even if presence conditions are met
                      ++ optional roomCfg.sleepTracking.enable {
                        condition = "or";
                        conditions = triggeredByLuminence false ++ isSleeping false;
                      };
                    "then" = singleton {
                      action = "light.turn_on";
                      target.entity_id = "light.${room}_lights";
                    };
                    "else" =
                      optional (cfg'.automatedToggle.offDelay != null) {
                        delay.seconds = cfg'.automatedToggle.offDelay;
                      }
                      # Do not turn off the lights if the user is sleeping and trigger was luminence
                      # change. Useful for rooms that rely on solar power gen for luminence
                      # detection.
                      ++ optional roomCfg.sleepTracking.enable {
                        condition = "not";
                        conditions = singleton {
                          condition = "and";
                          conditions = triggeredByLuminence true ++ isSleeping true;
                        };
                      }
                      ++ singleton {
                        "if" = singleton {
                          condition = "or";
                          conditions = [
                            {
                              condition = "and";
                              conditions = absenceConditions;
                            }
                            {
                              condition = "and";
                              conditions = triggeredByLuminence true ++ brightCondition;
                            }
                          ];
                        };
                        "then" = singleton {
                          action = "light.turn_off";
                          target.entity_id = "light.${room}_lights";
                        };
                      };
                  };
              }
            ];

            input_boolean."${room}_automated_lights_toggle" = {
              name = "${formattedRoomName} Automated Lights Toggle";
              icon = "mdi:lightbulb-auto";
            };
          }
        )

        (mkIf (cfg'.wallSwitch.topic != null) {
          automation = singleton {
            alias = "${formattedRoomName} Wall Switch";
            mode = "single";
            triggers = singleton {
              trigger = "mqtt";
              topic = "zigbee2mqtt/${cfg'.wallSwitch.topic}";
              value_template = "{{ value_json.action }}";
              payload = "left_press";
            };
            actions = [
              # wait for a second flick
              {
                wait_for_trigger = singleton {
                  trigger = "mqtt";
                  topic = "zigbee2mqtt/${cfg'.wallSwitch.topic}";
                  value_template = "{{ value_json.action }}";
                  payload = "left_press";
                };
                timeout.milliseconds = 350;
                continue_on_timeout = true;
              }
              {
                "if" = singleton {
                  condition = "template";
                  value_template = "{{ wait.trigger is none }}";
                };
                "then" = [
                  {
                    event = "${room}_wall_switch_flick";
                    event_data.flicks = 1;
                  }
                  {
                    action = "light.toggle";
                    target.entity_id = "light.${room}_lights";
                  }
                  { stop = "single flick"; }
                ];
              }
              # got a second flick wait for a third
              {
                wait_for_trigger = singleton {
                  trigger = "mqtt";
                  topic = "zigbee2mqtt/${cfg'.wallSwitch.topic}";
                  value_template = "{{ value_json.action }}";
                  payload = "left_press";
                };
                timeout.milliseconds = 350;
                continue_on_timeout = true;
              }
              {
                "if" = singleton {
                  condition = "template";
                  value_template = "{{ wait.trigger is none }}";
                };
                "then" = [
                  {
                    event = "${room}_wall_switch_flick";
                    event_data.flicks = 2;
                  }
                  { stop = "double flick"; }
                ];
              }
              {
                event = "${room}_wall_switch_flick";
                event_data.flicks = 3;
              }
            ];
          };
        })
      ])
    ) cfg.rooms
  );
}
