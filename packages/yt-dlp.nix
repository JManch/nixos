# yt-dlp gets frequently updated and often breaks if not up-to-date
{
  yt-dlp,
  pins,
  ...
}:
yt-dlp.overrideAttrs (
  final: _: {
    inherit (pins._meta.yt-dlp) version;
    src = pins.yt-dlp;
  }
)
