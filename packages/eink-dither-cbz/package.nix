{
  zip,
  unzip,
  findutils,
  imagemagick,
  oxipng,
  parallel,
  writeShellApplication,
}:
writeShellApplication {
  name = "eink-dither-cbz";

  runtimeInputs = [
    zip
    unzip
    imagemagick
    oxipng
    parallel
    findutils
  ];

  text = ''
    usage() {
      echo "Usage: $0 [--manta] input.cbz..."
      echo
      echo "  --manta  Compensate for the Supernote Manta's tone curve (eink_darker_level=2)"
    }

    MANTA=0
    files=()
    for arg in "$@"; do
      case "$arg" in
        --manta) MANTA=1 ;;
        -h|--help) usage; exit 0 ;;
        -*) echo "Unknown option: $arg" >&2; usage >&2; exit 1 ;;
        *) files+=("$arg") ;;
      esac
    done

    if [[ ''${#files[@]} -eq 0 ]]; then
      usage
      exit 1
    fi

    echo "Assuming images are already resized to the device resolution so use this script AFTER processing with KCC"

    # The Manta's display tone curve only shows 11 of the standard 16 levels.
    # These inputs map to panel levels 0..15. Dither to the standard palette
    # first, then swap each level k for MANTA_LEVELS[k].
    MANTA_LEVELS=(0 82 94 104 114 126 136 146 158 170 182 192 200 210 220 255)
    MANTA_CLUT=""
    MANTA_ALLOWED=""
    tmpdir=$(mktemp -d)
    trap 'rm -rf "$tmpdir"' EXIT
    if [[ $MANTA -eq 1 ]]; then
      MANTA_CLUT="$tmpdir/manta_clut.pgm"
      {
        printf 'P2\n256 1\n255\n'
        for i in $(seq 0 255); do
          printf '%d\n' "''${MANTA_LEVELS[$(( (i + 8) / 17 ))]}"
        done
      } > "$MANTA_CLUT"
      for v in "''${MANTA_LEVELS[@]}"; do
        MANTA_ALLOWED+=$(printf '#%02X%02X%02X ' "$v" "$v" "$v")
      done
      echo "Manta mode: dithering to 16 levels, then remapping to the Manta-corrected values"
    fi
    export MANTA MANTA_CLUT MANTA_ALLOWED

    process_cbz() {
      set -euo pipefail # parallel runs this in a fresh shell
      input_cbz=$(realpath "$1")
      basename=$(basename "$input_cbz" .cbz)
      workdir=$(mktemp -d)
      if [[ $MANTA -eq 1 ]]; then
        output_cbz="$(dirname "$input_cbz")/''${basename}_dithered_manta.cbz"
      else
        output_cbz="$(dirname "$input_cbz")/''${basename}_dithered.cbz"
      fi

      echo "Processing $input_cbz"

      unzip -q "$input_cbz" -d "$workdir"

      # The leading -colorspace sRGB stops greyscale inputs being treated as
      # linear and brightened. Lossless PNG output as JPEG would smear the
      # dither pattern. Manta values aren't multiples of 17 so are stored as a
      # 4-bit palette instead of 4-bit grey. oxipng then shrinks losslessly.
      find "$workdir" -type f \( -iname "*.png" -o -iname "*.jpg" -o -iname "*.jpeg" \) | while IFS= read -r file; do
        out="''${file%.*}.png"
        if [[ $MANTA -eq 1 ]]; then
          magick "$file" \
            -colorspace sRGB \
            -grayscale Rec709Luminance \
            -colorspace sRGB \
            -dither FloydSteinberg \
            -remap "${./eink_cmap.gif}" \
            -interpolate Integer \
            "$MANTA_CLUT" -clut \
            -define png:color-type=3 \
            -define png:bit-depth=4 \
            "$out.tmp.png"
          oxipng -q -o 2 --strip safe "$out.tmp.png"

          while IFS= read -r colour; do
            if [[ " $MANTA_ALLOWED" != *" $colour "* ]]; then
              echo "ERROR: $file produced unexpected grey $colour" >&2
              exit 1
            fi
          done < <(magick "$out.tmp.png" -depth 8 -unique-colors -format %c histogram:info:- | grep -o '#[0-9A-F]\{6\}')
        else
          magick "$file" \
            -colorspace sRGB \
            -grayscale Rec709Luminance \
            -colorspace sRGB \
            -dither FloydSteinberg \
            -remap "${./eink_cmap.gif}" \
            -type Grayscale \
            -depth 4 \
            "$out.tmp.png"
          oxipng -q -o 2 --strip safe "$out.tmp.png"
        fi
        rm "$file"
        mv "$out.tmp.png" "$out"
      done

      (cd "$workdir" && zip -qr "$output_cbz" ./*)
      rm -rf "$workdir"

      echo "Processed CBZ created: $output_cbz"
    }

    export -f process_cbz
    parallel --will-cite --halt now,fail=1 process_cbz ::: "''${files[@]}"
  '';
}
