# contents/code/add-icon.sh
**Purpose:** Crops an image to its non-transparent bounding box (along the long axis) and saves it as a PNG icon. It removes older icons with the same base name.
**How to run:** `sh contents/code/add-icon.sh in.png ~/.local/share/battery-plus/icons/<name>.png` and it prints `OK` or `ERROR: ...`.
**Dependencies:** ffmpeg.
**Data flow:** input image → cropped PNG in the icon dir.
**AVIF:** AVIF input is first converted to a temporary PNG, because ffmpeg keeps AVIF transparency in a separate stream that `alphaextract` can't see. Needs ffmpeg with AV1 decoding (dav1d or libaom).
**Quirks:** Images without alpha are copied as they are (first frame only).
## Change history
- 2026-12-21 (v1.53): AVIF support (convert to a temp PNG, then crop).
- 2026-12-18: documented.
