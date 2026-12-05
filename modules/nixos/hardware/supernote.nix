{
  lib,
  cfg,
  pkgs,
}:
let
  supernoteScreencast = pkgs.writeShellApplication {
    name = "supernote-screencast";
    runtimeInputs = with pkgs; [
      android-tools
      curl
      coreutils
      xdg-utils
    ];
    text = ''
      port="''${SUPERNOTE_PORT:-${toString cfg.localPort}}"
      # Port on the device's loopback interface, isolated from the host
      device_port=8080
      url="http://localhost:$port"
      service="com.ratta.supernote.screencast/.service.StreamService"

      usage() {
        cat <<EOF
      Usage: supernote-screencast <command>

      Commands:
        view          Start the stream, open it in the browser and keep it alive
                      (restarts if the device stops it). Ctrl-C to stop.
        shot [FILE]   Save the current screen (with live strokes) as a PNG.
                      Defaults to ~/Pictures/Supernote/supernote-<timestamp>.png
        start         Start the stream and forward it to $url
        stop          Stop the stream and remove the port forward
        status        Show whether the stream is reachable
      EOF
      }

      is_up() {
        curl -s -o /dev/null --max-time 2 "$url/"
      }

      start() {
        if is_up; then return 0; fi
        adb wait-for-device
        adb shell am start-foreground-service -n "$service" \
          --es EXTRA_HOST 127.0.0.1 --ei EXTRA_PORT "$device_port" >/dev/null
        adb forward "tcp:$port" "tcp:$device_port" >/dev/null
        for _ in $(seq 20); do
          if is_up; then return 0; fi
          sleep 0.25
        done
        echo "Stream did not come up at $url" >&2
        return 1
      }

      stop() {
        adb shell am stopservice -n "$service" >/dev/null 2>&1 || true
        adb forward --remove "tcp:$port" >/dev/null 2>&1 || true
      }

      # Read a single frame from the multipart stream using its Content-Length
      shot() {
        local out="''${1:-}"
        if [[ -z $out ]]; then
          local dir="''${XDG_PICTURES_DIR:-$HOME/Pictures}/Supernote"
          mkdir -p "$dir"
          out="$dir/supernote-$(date +%Y%m%d-%H%M%S).png"
        fi

        local started=false
        if ! is_up; then
          start
          started=true
        fi

        # Right after the server starts it sends its logo (a WebP) as a
        # placeholder frame so skip frames until we get a PNG
        local len line magic got=false
        exec 3< <(curl -sN --max-time 15 "$url/screencast.mjpeg")
        for _ in $(seq 10); do
          len=""
          while IFS= read -r line <&3; do
            line="''${line%$'\r'}"
            if [[ ''${line,,} == content-length:* ]]; then
              len="''${line#*: }"
            elif [[ -z $line && -n $len ]]; then
              break
            fi
          done
          [[ -z $len ]] && break
          head -c "$len" <&3 >"$out"
          magic=$(head -c 4 "$out" | od -An -tx1 | tr -d ' \n')
          if [[ $magic == "89504e47" ]]; then
            got=true
            break
          fi
        done
        exec 3<&-

        if $started; then stop; fi
        if ! $got; then
          rm -f "$out"
          echo "Failed to read a frame from the stream" >&2
          return 1
        fi
        echo "$out"
      }

      view() {
        start
        echo "Streaming at $url (Ctrl-C to stop)"
        xdg-open "$url/" >/dev/null 2>&1 &
        trap 'stop; exit 0' INT TERM
        while true; do
          sleep 3
          if ! is_up; then
            echo "Stream went down, restarting..."
            start || true
          fi
        done
      }

      case "''${1:-}" in
        view) view ;;
        shot) shot "''${2:-}" ;;
        start) start && echo "Streaming at $url" ;;
        stop) stop ;;
        status) if is_up; then echo "up ($url)"; else echo "down"; exit 1; fi ;;
        *) usage; exit 1 ;;
      esac
    '';
  };
in
{
  opts.localPort = lib.mkOption {
    type = lib.types.port;
    default = 28080;
    description = "Local port the Supernote screencast stream is forwarded to over ADB";
  };

  requirements = [ "programs.adb" ];
  ns.userPackages = [ supernoteScreencast ];
}
