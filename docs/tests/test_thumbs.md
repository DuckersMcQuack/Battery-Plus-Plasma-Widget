# .test/test_thumbs.sh
**Covers:** thumbs.sh: a routine run creates no folder; `--apply` fills one; fits large images inside the size; makes no copy of images already within the size; prefers original/ over the top folder, keeps alpha, skips up-to-date thumbnails, rebuilds changed ones, deletes stale ones, adds new images to the applied folder on routine runs, removes the other size folders on apply (Original removes all), leaves originals and other folders alone, rejects a bad size, and does nothing for size 0 (17 checks).
**Run:** `sh .test/test_thumbs.sh` (needs ffmpeg/ffprobe; skipped without ffmpeg). Works in a temp dir that is deleted afterwards.
**Pass:** each check prints `ok - …`, then `all thumbs tests passed`, exit 0. **Fail:** `FAIL - …` lines and exit 1.
