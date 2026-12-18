# contents/code/rgb-live.py
**Purpose:** Turns a product photo into a looping animated WebP where the RGB light strips cycle through a rainbow. Only the hue is changed.
**How to run:** `python3 contents/code/rgb-live.py photo.jpg out.webp [height=320]`
**Dependencies:** numpy, scipy (ndimage), Pillow, scikit-image (MCP_Geometric, skeletonize).
## Functions / stages
- `remove_background(a)`: removes the plain border-connected background, drop shadows and enclosed holes, then un-mixes the edges.
- Strip detection: saturated, bright, thin components (thickness < 6% of the height). Exits with code 2 if none are found.
- Position along each strip: geodesic distance with MCP across bridged gaps, then gaussian-smoothed.
- `hue_rgb(hh)`: vectorised HSV(h,1,1) to RGB conversion. Renders 120 frames at 30 fps.
**Data flow:** image → `out.webp`. Prints `OK n strip(s), WxH, frames`.
**Quirks:** Runs as a top-level script (no `main()`), so it is not unit-tested.
## Change history
- 2026-12-18: documented.
