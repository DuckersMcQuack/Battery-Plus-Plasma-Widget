#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 duckers
# SPDX-License-Identifier: GPL-3.0-or-later
"""Battery Plus: turn a product photo into an animated icon with "live" RGB lighting.

Finds thin, bright, saturated light strips (RGB diffusers) automatically, removes a
plain light background, and renders a looping rainbow wave that flows along each
strip with diffuser-like blending. Output: animated WebP with transparency.

Usage: rgb-live.py <input image> <output.webp> [height=320]
Needs: python-numpy, python-scipy, python-pillow, python-scikit-image
"""
import sys

try:
    import numpy as np
    from PIL import Image
    from scipy import ndimage as ndi
    from skimage.graph import MCP_Geometric
    from skimage.morphology import skeletonize
except ImportError as e:
    print("ERROR: missing Python package (%s). On Arch/CachyOS: "
          "sudo pacman -S python-numpy python-scipy python-pillow python-scikit-image" % e.name)
    sys.exit(1)

src, out = sys.argv[1], sys.argv[2]
H_OUT = int(sys.argv[3]) if len(sys.argv) > 3 else 320
FRAMES, FPS = 120, 30            # 4 s loop
SPAN = 0.45                      # how much of the rainbow is visible along one strip


def remove_background(a):
    """Plain light/uniform background connected to the border -> transparent."""
    rgb = a[..., :3]
    border = np.concatenate([rgb[0], rgb[-1], rgb[:, 0], rgb[:, -1]])
    bgc = np.median(border, axis=0)
    dist = np.sqrt(((rgb - bgc) ** 2).sum(2))
    cand = dist < 28
    # soft drop shadows: colourless, smooth gradients that fade into the background.
    # Product edges are sharp, so the fill stops there.
    gray = rgb.mean(2)
    grad = np.hypot(ndi.sobel(gray, 0), ndi.sobel(gray, 1)) / 8.0
    sat_ = rgb.max(2) - rgb.min(2)
    shadow = (sat_ < 18) & (gray > 95) & (ndi.maximum_filter(grad, size=3) < 14)
    # drop shadows sit under the product: only the lower part of the object, so
    # silver/white highlights on the product itself are kept
    obj_rows = np.where((dist >= 28).any(1))[0]
    if len(obj_rows):
        top, bottom = obj_rows.min(), obj_rows.max()
        shadow[: int(top + 0.78 * (bottom - top))] = False
    cand = cand | shadow
    lab, _ = ndi.label(cand)
    edge = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    bg = np.isin(lab, edge[edge > 0])
    # second pass in the shadow zone: take the rest of the shadow right up to the
    # product's (dark) underside, ignoring the sharp edge where they meet
    if len(obj_rows):
        zone = np.zeros_like(bg); zone[int(top + 0.78 * (bottom - top)):] = True
        light = zone & (sat_ < 25) & (gray > 95)
        lab3, _ = ndi.label(bg | light)
        keep = np.unique(lab3[bg])
        bg |= np.isin(lab3, keep[keep > 0]) & light
        # dark core of the shadow: walk up each column from the bottom while the
        # colourless shadow keeps getting darker smoothly; stop at the near-black
        # product or at any sharp change
        z0 = int(top + 0.78 * (bottom - top))
        for x in range(bg.shape[1]):
            y = bg.shape[0] - 1
            while y > z0 and bg[y, x]:
                y -= 1
            prev = gray[y + 1, x] if y + 1 < bg.shape[0] else 255.0
            while y > z0:
                gv = gray[y, x]
                if sat_[y, x] > 25 or gv < 22 or abs(gv - prev) > 30 or gv > prev + 6:
                    break
                bg[y, x] = True
                prev = gv
                y -= 1
    # background-coloured areas enclosed by the product (inside a headband loop etc.)
    h_, w_ = cand.shape
    enc_lab, ne = ndi.label(cand & ~bg)
    if ne:
        areas = ndi.sum(np.ones_like(cand), enc_lab, range(1, ne + 1))
        bg |= np.isin(enc_lab, [i + 1 for i, s in enumerate(areas) if s > 0.0015 * h_ * w_])
    fg = ~bg
    fg = ndi.binary_opening(fg, iterations=1)
    lab2, n = ndi.label(fg)
    if n:
        sizes = ndi.sum(fg, lab2, range(1, n + 1))
        fg = np.isin(lab2, [i + 1 for i, s in enumerate(sizes) if s > 0.02 * sizes.max()])
    fg = ndi.binary_erosion(fg, iterations=1)
    alpha = np.clip((ndi.gaussian_filter(fg.astype(np.float32), 1.0) - 0.25) / 0.6, 0, 1)
    # un-mix the background colour from soft edge pixels
    a_ = np.maximum(alpha, 1e-3)[..., None]
    clean = np.clip((rgb - (1 - a_) * bgc) / a_, 0, 255)
    rgb = np.where((alpha < 0.999)[..., None], np.minimum(clean, np.maximum(rgb, 0)), rgb)
    return np.dstack([rgb, alpha * 255])


im = Image.open(src).convert("RGBA")
a = np.array(im).astype(np.float32)
if a[..., 3].min() > 250:                       # no transparency yet
    a = remove_background(a)
# crop to the product, then scale
ys, xs = np.where(a[..., 3] > 8)
a = a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
img = Image.fromarray(a.astype(np.uint8), "RGBA")
img = img.resize((max(1, round(img.width * H_OUT / img.height)), H_OUT), Image.LANCZOS)
a = np.array(img).astype(np.float32)
rgb, al = a[..., :3], a[..., 3]
mx, mn = rgb.max(2), rgb.min(2)
h, w = mx.shape

# ---------- find light strips ----------
core = ((mx - mn) > 55) & (mx > 115) & (al > 200)
core = ndi.binary_opening(core, iterations=1)
lab, n = ndi.label(ndi.binary_dilation(core, iterations=2))   # join LEDs of one strip
strips = []
for i in range(1, n + 1):
    comp = (lab == i) & ndi.binary_dilation(core, iterations=2)
    area = comp.sum()
    if area < 0.0006 * h * w:
        continue
    skel = skeletonize(comp).sum()
    width = area / max(1, skel)                 # average thickness
    if width > 0.06 * H_OUT:                    # big coloured surface, not a light strip
        continue
    strips.append(comp)
if not strips:
    print("ERROR: no RGB light strips found in this image")
    sys.exit(2)

strip = np.zeros((h, w), bool)
for s in strips:
    strip |= s
near = ndi.binary_dilation(strip, iterations=5)
strip = ndi.binary_fill_holes(ndi.binary_closing(strip | (near & (mx > 110) & (al > 200)), iterations=2)) & (al > 200)
# white-hot highlights touching the strip (overexposed LEDs in the photo) belong to it too
hot = ndi.binary_dilation(strip, iterations=max(2, round(0.03 * H_OUT))) & (mn > 185) & (mx > 215) & (al > 240) & ~strip
lab_h, nh = ndi.label(hot)
if nh:
    touching = np.unique(lab_h[ndi.binary_dilation(strip, iterations=1) & hot])
    strip |= np.isin(lab_h, touching[touching > 0])
    strip = ndi.binary_closing(strip, iterations=1) & (al > 200)

# ---------- position along each strip ----------
# Pieces of one strip (separate LEDs, gaps in the photo) are grouped and bridged,
# so the colour flows continuously along the whole strip.
GAP = max(2, round(0.02 * H_OUT))
groups, ng = ndi.label(ndi.binary_dilation(strip, iterations=GAP))
t = np.full((h, w), np.nan, np.float32)
for k in range(1, ng + 1):
    reg = groups == k
    comp = reg & strip
    if not comp.any():
        continue
    cost = np.where(comp, 1.0, np.where(reg, 4.0, np.inf))   # crossing a gap costs more
    cy, cx = np.where(comp)
    d0, _ = MCP_Geometric(cost).find_costs([(cy[0], cx[0])])
    d0 = np.where(comp, d0, -1)
    end = np.unravel_index(np.argmax(d0), d0.shape)          # one end of the strip
    d, _ = MCP_Geometric(cost).find_costs([end])
    d = np.where(comp, d, np.nan)
    t[comp] = (d / max(1e-6, np.nanmax(d)))[comp] + 0.23 * (k - 1)
# diffuser: smooth the POSITION (not the colours) so every pixel moves around the
# colour wheel at exactly the same speed -> no stalls or jumps in the animation
DIFFUSE = 0.035 * H_OUT
valid = ~np.isnan(t)
num = ndi.gaussian_filter(np.where(valid, t, 0), DIFFUSE)
den = ndi.gaussian_filter(valid.astype(np.float32), DIFFUSE)
t = np.where(valid, num / np.maximum(den, 1e-6), np.nan)
idx = ndi.distance_transform_edt(~valid, return_distances=False, return_indices=True)
t_full = t[idx[0], idx[1]]

# ---------- recolour = hue swap only ----------
# Every pixel keeps the photo's own saturation and brightness; only its HUE is
# replaced by the animated colour. So the light keeps exactly the shape, glow and
# fall-off it has in the photo, and grey/black parts stay grey/black (they have no
# colour to swap) -> colour can't bleed anywhere new.
# Exception: inside the detected strip core, washed-out/colourless LED spots get
# their saturation raised so they show colour instead of grey.
V = mx / 255.0
S0 = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
core = ndi.binary_erosion(strip, iterations=1) & (mx > 80)
core_soft = np.clip(ndi.gaussian_filter(core.astype(np.float32), 0.8) * 1.5, 0, 1)
S1 = np.maximum(S0, 0.88 * core_soft)
# even out over-exposed hot spots along the strip (keeps the photo's shading)
Ls = ndi.gaussian_filter(V * strip, 6) / np.maximum(ndi.gaussian_filter(strip.astype(np.float32), 6), 1e-3)
V1 = np.where(core_soft > 0, (1 - core_soft) * V + core_soft * np.minimum(V, np.clip(Ls, 0, 1) * 1.12), V)
# only near the lights (so other coloured parts of the product keep their colour)
near_px = max(4, round(0.03 * H_OUT))
region = ndi.binary_dilation(strip, iterations=near_px) & (al > 0)
region_soft = np.clip(ndi.gaussian_filter(region.astype(np.float32), 1.5) * 1.3, 0, 1)


def hue_rgb(hh):
    """vectorised HSV(h,1,1) -> RGB, exact and uniform in hue"""
    h6 = (hh % 1.0) * 6.0
    r = np.clip(np.abs(h6 - 3) - 1, 0, 1)
    g = np.clip(2 - np.abs(h6 - 2), 0, 1)
    b = np.clip(2 - np.abs(h6 - 4), 0, 1)
    return np.dstack([r, g, b])


frames = []
for f in range(FRAMES):
    phase = f / FRAMES
    pure = hue_rgb(t_full * SPAN - phase)
    # HSV -> RGB with the photo's own S and V
    new = V1[..., None] * ((1 - S1[..., None]) + S1[..., None] * pure) * 255
    wgt = region_soft[..., None]
    col = rgb * (1 - wgt) + new * wgt
    frames.append(Image.fromarray(np.dstack([np.clip(col, 0, 255), al]).astype(np.uint8), "RGBA"))

frames[0].save(out, save_all=True, append_images=frames[1:], duration=int(1000 / FPS),
               loop=0, lossless=False, quality=95, method=4)
print("OK %d strip(s), %dx%d, %d frames" % (ng, w, h, FRAMES))
