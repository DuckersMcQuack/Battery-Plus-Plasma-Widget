#!/bin/sh
# SPDX-FileCopyrightText: 2026 duckers
# SPDX-License-Identifier: GPL-3.0-or-later
# Battery Plus: thumbnail cache for custom icons.
# Usage: thumbs.sh <icon dir> <size> [--apply]
#   --apply  the user chose this resolution and pressed Apply: create <size>/, fill it
#            and remove the other size folders (size 0 = Original removes them all).
#   without  routine check: only keeps an existing <size>/ up to date; never creates it.
#
# Sources: <icon dir>/original/<name>.<ext> (full resolution, written by the cropper)
#          and images dropped straight into <icon dir> (older setups). original/ wins.
# Output:  <icon dir>/<size>/<name>.png, fitted inside <size>x<size>, aspect kept,
#          never enlarged. An image already within <size> gets no thumbnail: the widget
#          then uses the original. Made only when missing or older than its source, so a run
#          with nothing to do costs a few file checks. Thumbnails whose source is gone
#          are removed. svg/gif/webp are not thumbnailed (vector or possibly animated):
#          the widget uses them as they are.
dir="$1"; size="$2"; apply="$3"
case "$size" in ''|*[!0-9]*) echo "ERROR: size must be a number"; exit 1 ;; esac
[ -n "$dir" ] && [ -d "$dir" ] || exit 0
sizes="64 128 256 512 1024 2048 4096 8192"

if [ "$apply" = "--apply" ]; then
    # keep only the chosen resolution's folder (they are a cache)
    for s in $sizes; do [ "$s" = "$size" ] || rm -rf "${dir:?}/$s"; done
    [ "$size" -gt 0 ] || exit 0
    # rebuild the chosen folder from scratch, so every image is checked again
    rm -rf "${dir:?}/$size"
    mkdir -p "$dir/$size"
else
    [ "$size" -gt 0 ] && [ -d "$dir/$size" ] || exit 0
fi
command -v ffmpeg >/dev/null 2>&1 || exit 0
out="$dir/$size"

# source file for a name: original/ first, then the top-level folder
source_for() {
    for d in "$dir/original" "$dir"; do
        for e in png jpg jpeg bmp avif PNG JPG JPEG BMP AVIF; do
            [ -f "$d/$1.$e" ] && { printf '%s\n' "$d/$1.$e"; return 0; }
        done
    done
    return 1
}

# every name that has a still-image source
names=$(for f in "$dir"/original/* "$dir"/*; do
            [ -f "$f" ] || continue
            case "$f" in *.[Pp][Nn][Gg]|*.[Jj][Pp][Gg]|*.[Jj][Pp][Ee][Gg]|*.[Bb][Mm][Pp]|*.[Aa][Vv][Ii][Ff]) ;; *) continue ;; esac
            b=${f##*/}; printf '%s\n' "${b%.*}"
        done | sort -u)

printf '%s\n' "$names" | while IFS= read -r n; do
    [ -n "$n" ] || continue
    src=$(source_for "$n") || continue
    t="$out/$n.png"
    if [ ! -f "$t" ] || [ "$src" -nt "$t" ]; then
        # already within this size: no copy, the widget uses the original
        wh=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "$src" 2>/dev/null)
        w=${wh%x*}; h=${wh#*x}
        case "$w$h" in ''|*[!0-9]*) ;; *)
            if [ "$w" -le "$size" ] && [ "$h" -le "$size" ]; then rm -f "$t"; continue; fi ;;
        esac
        ffmpeg -hide_banner -loglevel error -y -i "$src" -frames:v 1 \
            -vf "scale='min(iw,$size)':'min(ih,$size)':force_original_aspect_ratio=decrease:flags=lanczos" \
            "$t.tmp.png" && mv -f "$t.tmp.png" "$t"
    fi
done

# drop thumbnails whose source no longer exists
for t in "$out"/*.png; do
    [ -f "$t" ] || continue
    n=${t##*/}; n=${n%.png}
    source_for "$n" >/dev/null || rm -f "$t"
done
exit 0
