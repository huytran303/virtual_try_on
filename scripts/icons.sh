#!/bin/sh
# Regenerates every iOS and Android launcher icon from one source image.
# Usage: scripts/icons.sh [source.svg|source.png]   (square, 1024px or larger)
set -e
cd "$(dirname "$0")/.."
src=${1:-scripts/icon.svg}
tmp=$(mktemp -d)
case $src in
  *.svg) rsvg-convert -w 1024 -h 1024 "$src" -o "$tmp/src.png" ;;
  *) cp "$src" "$tmp/src.png" ;;
esac
# JPEG round trip drops the alpha channel, which iOS icons must not have.
sips -s format jpeg -s formatOptions 100 "$tmp/src.png" --out "$tmp/src.jpg" >/dev/null
sips -s format png "$tmp/src.jpg" --out "$tmp/master.png" >/dev/null
for icon in ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png android/app/src/main/res/mipmap-*/ic_launcher.png; do
  size=$(sips -g pixelWidth "$icon" | awk '/pixelWidth/ {print $2}')
  sips -z "$size" "$size" "$tmp/master.png" --out "$icon" >/dev/null
done
rm -r "$tmp"
