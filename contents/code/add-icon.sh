#!/bin/sh
# SPDX-FileCopyrightText: 2026 duckers
# SPDX-License-Identifier: GPL-3.0-or-later
# Battery Plus: crop an image to its visible (non-transparent) area and save it as a custom icon.
# Usage: add-icon.sh <input image> <output .png>
in="$1"; out="$2"
command -v ffmpeg >/dev/null 2>&1 || { echo "ERROR: ffmpeg is not installed"; exit 1; }
[ -f "$in" ] || { echo "ERROR: file not found: $in"; exit 1; }
base="${out%.*}"
mkdir -p "$(dirname "$out")"

# AVIF keeps its transparency in a separate stream, which the crop detection below
# can't see. Convert it to a temporary PNG first (ffmpeg merges the alpha there).
case "$in" in
    *.[Aa][Vv][Ii][Ff])
        tmp=$(mktemp --suffix=.png) || { echo "ERROR: could not create a temporary file"; exit 1; }
        trap 'rm -f "$tmp"' EXIT
        ffmpeg -hide_banner -loglevel error -y -i "$in" -frames:v 1 "$tmp" \
            || { echo "ERROR: ffmpeg could not read the AVIF image (needs AV1 support, e.g. dav1d)"; exit 1; }
        in="$tmp" ;;
esac

# bounding box of non-transparent pixels (empty if the image has no transparency)
crop=$(ffmpeg -hide_banner -i "$in" -vf 'alphaextract,bbox=min_val=0' -f null - 2>&1 \
       | grep -oE 'crop=[0-9:]+' | head -1 | cut -d= -f2)

# replace any earlier icon for this device, whatever its format
rm -f "$base.svg" "$base.png" "$base.jpg" "$base.jpeg" "$base.webp"

if [ -n "$crop" ]; then
    IFS=: read -r w h x y <<EOT
$crop
EOT
    ffmpeg -hide_banner -loglevel error -y -i "$in" \
        -vf "crop='if(gte(iw,ih),$w,iw)':'if(gt(ih,iw),$h,ih)':'if(gte(iw,ih),$x,0)':'if(gt(ih,iw),$y,0)':exact=1" \
        -frames:v 1 "$out" || { echo "ERROR: ffmpeg could not crop the image"; exit 1; }
else
    ffmpeg -hide_banner -loglevel error -y -i "$in" -frames:v 1 "$out" \
        || { echo "ERROR: ffmpeg could not read the image"; exit 1; }
fi
echo "OK"
