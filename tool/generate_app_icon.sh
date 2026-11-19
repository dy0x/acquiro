#!/usr/bin/env bash
# Regenerates the iOS app icon (light, dark, tinted) and the dev-flavor icon from vector source.
# Requires rsvg-convert (librsvg) and ImageMagick: brew install librsvg imagemagick
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
src="$root/tool/app_icon"
out="$root/ios/Runner/Assets.xcassets/AppIcon.appiconset"
mkdir -p "$src"

# The mark: 文 (writing, language) with a cross in place of its top dot.
# $1 background (or "none"), $2 glyph colour, $3 cross colour,
# optional $4 group transform and $5 extra markup drawn on top.
svg() {
  local bg=""
  [[ "$1" != none ]] && bg="<rect width=\"100\" height=\"100\" fill=\"$1\"/>"
  cat <<EOF
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="1024" height="1024">
  $bg
  <g transform="${4:-}">
  <rect x="47.3" y="11" width="5.4" height="22" rx="1" fill="$3"/>
  <rect x="42" y="16.5" width="16" height="5" rx="1" fill="$3"/>
  <rect x="17" y="38" width="66" height="6.5" rx="1.5" fill="$2"/>
  <path d="M63 46 C57 64 45 77 20 87" stroke="$2" stroke-width="7" fill="none" stroke-linecap="round"/>
  <path d="M35 47 C42 64 56 78 84 86" stroke="$2" stroke-width="8.5" fill="none" stroke-linecap="round"/>
  </g>
  ${5:-}
</svg>
EOF
}

# Light: navy on cream, opaque (App Store icons must not have alpha).
svg '#F6F1E7' '#13213F' '#A97A26' > "$src/light.svg"
# Dark: cream and gold on a transparent background; iOS supplies the dark backdrop.
svg none '#F6F1E7' '#C9A24D' > "$src/dark.svg"
# Tinted: greyscale on transparent; iOS applies the tint by luminance.
svg none '#FFFFFF' '#8C8C8C' > "$src/tinted.svg"

# Dev flavor: the mark shrunk above a DEV band, in all three appearances.
dev_t='translate(11 -2.6) scale(0.78)'
band() { echo "<rect y=\"75\" width=\"100\" height=\"25\" fill=\"$1\"/><text x=\"50\" y=\"94\" text-anchor=\"middle\" font-family=\"Helvetica Neue, Arial, sans-serif\" font-weight=\"800\" font-size=\"17\" letter-spacing=\"1\" fill=\"$2\">DEV</text>"; }
svg '#F6F1E7' '#13213F' '#A97A26' "$dev_t" "$(band '#F2B040' '#000')" > "$src/dev.svg"
svg none '#F6F1E7' '#C9A24D' "$dev_t" "$(band '#F2B040' '#000')" > "$src/dev-dark.svg"
svg none '#FFFFFF' '#8C8C8C' "$dev_t" "$(band '#BFBFBF' '#000')" > "$src/dev-tinted.svg"

dev_out="$root/ios/Runner/Assets.xcassets/AppIconDev.appiconset"
rsvg-convert "$src/dev.svg" | magick - -background '#F6F1E7' -alpha remove -alpha off "PNG24:$dev_out/Dev.png"
rsvg-convert "$src/dev-dark.svg" -o "$dev_out/Dev-dark.png"
rsvg-convert "$src/dev-tinted.svg" -o "$dev_out/Dev-tinted.png"
rsvg-convert "$src/light.svg" | magick - -background '#F6F1E7' -alpha remove -alpha off "PNG24:$out/Icon-App-1024x1024@1x.png"
rsvg-convert "$src/dark.svg" -o "$out/Icon-App-1024x1024@1x-dark.png"
rsvg-convert "$src/tinted.svg" -o "$out/Icon-App-1024x1024@1x-tinted.png"
cp "$out/Icon-App-1024x1024@1x.png" "$root/assets/images/app_icon.png"
echo "App icon regenerated."
