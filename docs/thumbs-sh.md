# contents/code/thumbs.sh
**Purpose:** Keeps the thumbnail cache for custom icons. Full-resolution images live in `icons/original/` (written by the cropper) or straight in `icons/` (placed by hand). The widget shows a thumbnail from `icons/<size>/` at the resolution chosen in settings.
**How to run:** `sh contents/code/thumbs.sh ~/.local/share/battery-plus/icons 512 [--apply]`.
- `--apply` runs when the user changes Icon resolution (or turns custom images on) and presses Apply (main.qml `applyIconResolution()`). It removes all other size folders and rebuilds the chosen one from scratch. Original (0) removes them all.
- Without `--apply`, it runs on every icon check (about every 5 s). It only updates an existing `<size>/` folder (new, changed or removed images) and never creates one.
**Dependencies:** ffmpeg. Without it the script exits quietly and the widget uses the originals.
## Behaviour
- Sources are png, jpg, jpeg, bmp and avif (any case) in `original/` and in the top folder. When both have the same name, `original/` wins.
- An image already within the size (both sides ≤ size) gets no thumbnail, and the widget uses the original. So with 8192 chosen, only images larger than 8192 get a thumbnail. Note: such images are re-checked with ffprobe on each routine run, a few ms each.
- Output is `<size>/<name>.png`, fitted inside size×size with the aspect ratio kept and never enlarged (`scale=min(iw,S):min(ih,S):force_original_aspect_ratio=decrease`, lanczos). Transparency is kept.
- A thumbnail is rebuilt only when missing or older than its source (`-nt`), so a run with nothing to do takes about 10 ms. It's written to a temp file, then moved, so the widget never reads half a file.
- Thumbnails whose source is gone are removed.
- svg, gif and webp aren't thumbnailed (vector, or possibly animated). The widget uses them as they are.
- Size 0 (Original) does nothing. A non-number size prints `ERROR: size must be a number`.
## Data flow
original images → `icons/<size>/*.png` → main.qml `customIconFor()`.
## Change history
- 2026-12-21 (v1.53): `--apply` mode. Folders are made only on Apply, other sizes are removed, and images within the size are no longer copied.
- 2026-12-21 (v1.53): created.
