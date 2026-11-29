{
  zip,
  unzip,
  findutils,
  imagemagick,
  parallel,
  writeShellApplication,
}:
writeShellApplication {
  name = "eink-dither-cbz";

  runtimeInputs = [
    zip
    unzip
    imagemagick
    parallel
    findutils
  ];

  text = ''
    echo "Assuming images are already resized to the device resolution so use this script AFTER processing with KCC"

    if [[ $# -eq 0 ]]; then
      echo "Usage: $0 input.cbz..."
      exit 1
    fi

    process_cbz() {
      input_cbz=$(realpath "$1")
      basename=$(basename "$input_cbz" .cbz)
      workdir=$(mktemp -d)
      output_cbz="$(dirname "$input_cbz")/''${basename}_dithered.cbz"

      echo "Processing $input_cbz"

      unzip -q "$input_cbz" -d "$workdir"

      # Dither to the 16 grey levels of an e-ink panel. Output is a lossless
      # 4-bit greyscale PNG since JPEG compression would smear the dither
      # pattern (the palette levels are multiples of 17 so 4-bit is exact).
      find "$workdir" -type f \( -iname "*.png" -o -iname "*.jpg" -o -iname "*.jpeg" \) | while IFS= read -r file; do
        out="''${file%.*}.png"
        magick "$file" \
          -grayscale Rec709Luminance \
          -colorspace sRGB \
          -dither FloydSteinberg \
          -remap "${./eink_cmap.gif}" \
          -type Grayscale \
          -depth 4 \
          "$out.tmp.png"
        rm "$file"
        mv "$out.tmp.png" "$out"
      done

      (cd "$workdir" && zip -qr "$output_cbz" ./*)
      rm -rf "$workdir"

      echo "Processed CBZ created: $output_cbz"
    }

    export -f process_cbz
    parallel --will-cite process_cbz ::: "$@"
  '';
}
