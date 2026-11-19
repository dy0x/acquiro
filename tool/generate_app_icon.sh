#!/usr/bin/env bash
# Regenerates the iOS app icons (production and dev flavor, each in light,
# dark, and tinted appearances) and assets/images/app_icon.png.
# Writes the SVG sources to tool/app_icon/ and the PNGs to the asset catalog.
# Requires rsvg-convert and ImageMagick: brew install librsvg imagemagick
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
src="$root/tool/app_icon"
icons="$root/ios/Runner/Assets.xcassets"
mkdir -p "$src"

cream='#F6F1E7'
navy='#13213F'
gold='#C9A24D'
gold_on_cream='#A97A26'
amber='#F2B040'

# The mark: 文 (writing, language) with a cross in place of its top dot.
# Usage: mark BACKGROUND|none GLYPH CROSS [TRANSFORM] [OVERLAY]
mark() {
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

# The dev flavor shrinks the mark and adds a DEV band along the bottom.
dev_shrink='translate(11 -2.6) scale(0.78)'
dev_band() {
  echo "<rect y=\"75\" width=\"100\" height=\"25\" fill=\"$1\"/><text x=\"50\" y=\"94\" text-anchor=\"middle\" font-family=\"Helvetica Neue, Arial, sans-serif\" font-weight=\"800\" font-size=\"17\" letter-spacing=\"1\" fill=\"#000\">DEV</text>"
}

# Light icons are opaque on cream (App Store icons must not have alpha).
# Dark icons are transparent so iOS supplies the dark backdrop.
# Tinted icons are greyscale on transparent; iOS tints them by luminance.
mark "$cream" "$navy" "$gold_on_cream" > "$src/light.svg"
mark none "$cream" "$gold" > "$src/dark.svg"
mark none '#FFFFFF' '#8C8C8C' > "$src/tinted.svg"
mark "$cream" "$navy" "$gold_on_cream" "$dev_shrink" "$(dev_band "$amber")" > "$src/dev.svg"
mark none "$cream" "$gold" "$dev_shrink" "$(dev_band "$amber")" > "$src/dev-dark.svg"
mark none '#FFFFFF' '#8C8C8C' "$dev_shrink" "$(dev_band '#BFBFBF')" > "$src/dev-tinted.svg"

opaque() { rsvg-convert "$1" | magick - -background "$cream" -alpha remove -alpha off "PNG24:$2"; }
transparent() { rsvg-convert "$1" -o "$2"; }

app="$icons/AppIcon.appiconset"
opaque "$src/light.svg" "$app/Icon-App-1024x1024@1x.png"
transparent "$src/dark.svg" "$app/Icon-App-1024x1024@1x-dark.png"
transparent "$src/tinted.svg" "$app/Icon-App-1024x1024@1x-tinted.png"
cp "$app/Icon-App-1024x1024@1x.png" "$root/assets/images/app_icon.png"

dev="$icons/AppIconDev.appiconset"
opaque "$src/dev.svg" "$dev/Dev.png"
transparent "$src/dev-dark.svg" "$dev/Dev-dark.png"
transparent "$src/dev-tinted.svg" "$dev/Dev-tinted.png"

echo "App icons regenerated."
