#!/bin/sh
# Tests for contents/code/thumbs.sh (thumbnail cache). Needs ffmpeg.
# Run: sh .test/test_thumbs.sh   (exit code 0 = all passed)
here=$(cd "$(dirname "$0")/.." && pwd)
script="$here/contents/code/thumbs.sh"
work=$(mktemp -d) || exit 1
trap 'rm -rf "$work"' EXIT
fail=0
ok()  { echo "ok - $1"; }
bad() { echo "FAIL - $1"; fail=1; }
size_of() { ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "$1"; }

command -v ffmpeg >/dev/null || { echo "skip: ffmpeg not installed"; exit 0; }
mkdir -p "$work/original"
ffmpeg -loglevel error -f lavfi -i "color=red@0.5:s=2000x1000,format=rgba" -frames:v 1 "$work/original/big.png"
ffmpeg -loglevel error -f lavfi -i "color=blue:s=300x200" -frames:v 1 "$work/small.png"
ffmpeg -loglevel error -f lavfi -i "color=green:s=100x100" -frames:v 1 "$work/both.png"
ffmpeg -loglevel error -f lavfi -i "color=green:s=1000x1000" -frames:v 1 "$work/original/both.png"

sh "$script" "$work" 512
[ ! -d "$work/512" ] && ok "routine run does not create a size folder" || bad "folder created without apply"
sh "$script" "$work" 512 --apply
[ "$(size_of "$work/512/big.png")" = "512x256" ] && ok "large image fitted inside 512 (aspect kept)" || bad "big: $(size_of "$work/512/big.png")"
[ ! -f "$work/512/small.png" ] && ok "image already within the size: no copy (original used)" || bad "small copied: $(size_of "$work/512/small.png")"
[ "$(size_of "$work/512/both.png")" = "512x512" ] && ok "original/ wins over the top folder" || bad "both: $(size_of "$work/512/both.png")"
case "$(ffprobe -v error -show_entries stream=pix_fmt -of csv=p=0 "$work/512/big.png")" in
    *a*) ok "transparency kept" ;; *) bad "alpha lost" ;; esac

before=$(stat -c %Y "$work/512/big.png"); sleep 1
sh "$script" "$work" 512
[ "$(stat -c %Y "$work/512/big.png")" = "$before" ] && ok "up-to-date thumbnail not rebuilt" || bad "rebuilt needlessly"

touch "$work/original/big.png"; sh "$script" "$work" 512
[ "$(stat -c %Y "$work/512/big.png")" != "$before" ] && ok "changed original rebuilds thumbnail" || bad "not rebuilt after change"

ffmpeg -loglevel error -y -f lavfi -i "color=blue:s=900x600" -frames:v 1 "$work/later.png"
sh "$script" "$work" 512
[ "$(size_of "$work/512/later.png")" = "512x341" ] && ok "routine run adds a new image to the applied folder" || bad "later: $(size_of "$work/512/later.png")"
rm "$work/later.png"; sh "$script" "$work" 512
[ ! -f "$work/512/later.png" ] && ok "thumbnail of a removed image is deleted" || bad "stale thumbnail kept"

sh "$script" "$work" 64 --apply
[ "$(size_of "$work/64/big.png")" = "64x32" ] && ok "new size gets its own folder" || bad "64: $(size_of "$work/64/big.png")"
[ ! -d "$work/512" ] && ok "applying a size removes the other size folders" || bad "512 folder kept"
[ -f "$work/original/big.png" ] && ok "originals untouched" || bad "original removed"
sh "$script" "$work" 8192 --apply
[ -z "$(ls -A "$work/8192")" ] && ok "8192 with smaller images: no copies, originals used" || bad "8192 not empty"
sh "$script" "$work" 0 --apply
[ ! -d "$work/8192" ] && [ ! -d "$work/64" ] && ok "Original removes all size folders" || bad "size folders left"

out=$(sh "$script" "$work" abc); [ "$out" = "ERROR: size must be a number" ] && ok "bad size rejected" || bad "bad size: $out"
sh "$script" "$work" 0 && [ ! -d "$work/0" ] && ok "size 0 (original) makes nothing" || bad "size 0"
mkdir "$work/keep"; sh "$script" "$work" 512 --apply; [ -d "$work/keep" ] && ok "folders that aren't sizes are left alone" || bad "other folder removed"

[ $fail -eq 0 ] && echo "all thumbs tests passed"
exit $fail
