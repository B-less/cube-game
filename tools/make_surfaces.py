"""Real surfaces for the Breakfield, from CC0 photos (assets/real/SOURCES.md says which).
    python3 tools/make_surfaces.py <folder with the unpacked photos>
Writes assets/real/surfaces.webp (colour) and relief.webp (x and y of the normal, roughness),
one square under the other. The number of a layer is its place in LAYERS.
"""
import sys, os
import cv2, numpy as np
SRC = sys.argv[1]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "real")
N = 1024
P1, P3 = "open/photorealistic-texture-pack-1/512x512/", "open/photorealistic-texture-pack-3/512x512/"
DECAY, METAL = "open/urban-decay-textures-1/", "open/50-2k-metal-textures/1k/"
# name, file, crop (x, y, size) or None, seamless already, mean colour or None, contrast, saturation, relief, roughness
LAYERS = [
    ("dirt", "raw/dirt-ground-seamless-free/dirt_2_1.png", None, True, (.36, .32, .27), 1.15, .9, 2.2, .93),
    ("mud", "raw/dirt-ground-seamless-free/muddy_ground.jpg", None, False, (.27, .22, .18), .85, .50, 3.0, .88),
    ("gravel", "open/ground-texture-set/ground/gravel1.png", None, True, (.38, .36, .33), 1.0, 1, 3.4, .9),
    ("rock", "open/weathered-rock-pack/rock_weathered_10.png", None, True, (.40, .36, .31), 1.1, .45, 3.0, .9),
    ("concrete", P3 + "Concrete/PTP-Concrete_08-512x512.png", None, True, (.45, .435, .41), 1.25, .8, 1.5, .87),
    ("brick", DECAY + "IMGP5479.jpg", (500, 500, 1500), False, (.38, .30, .25), 1.0, .8, 2.6, .9),
    ("rust", P1 + "Metal/Photoreal_Metal_06-512x512.png", None, True, (.33, .25, .20), .95, .72, 1.6, .72),
    ("sack", "open/4k-seamless-textures-public-domain/4KSeamlessTextures/4KClothSeamless2.jpg", (300, 300, 2048), False, (.50, .44, .34), 1.0, 1.1, 2.4, .97),
    ("steel", METAL + "tex-02.jpg", None, False, (.55, .55, .54), 1.2, .7, 3.0, .62),
    ("asphalt", "open/real-asphalt-texture-pack/ground_asphalt_old_04.png", None, True, (.27, .265, .26), 1.0, .5, 2.2, .92),
    ("gunmetal", METAL + "tex-01.jpg", None, False, (.30, .30, .31), 1.5, .25, 1.0, .46),
    ("wood", P1 + "Wood/Photoreal_Wood_06-512x512.png", None, True, (.33, .19, .10), 1.7, 1.1, 1.2, .55),
]


def seamless(a, edge=.22):
    """Fade into a copy that is shifted by half, so left meets right and top meets bottom."""
    for axis in (0, 1):
        n = a.shape[axis]; w = int(n * edge)
        k = np.minimum(np.arange(n), np.arange(n)[::-1]) / w
        k = np.clip(k, 0, 1); k = k * k * (3 - 2 * k)
        k = k.reshape((-1, 1, 1) if axis == 0 else (1, -1, 1))
        a = a * k + np.roll(a, n // 2, axis) * (1 - k)
    return a


def wide(a, s):
    p = int(s * 3)
    b = cv2.GaussianBlur(np.pad(a, ((p, p), (p, p)) + ((0, 0),) * (a.ndim - 2), "wrap"), (0, 0), s)
    return b[p:-p, p:-p]


colour, relief = [], []
for name, file, crop, ready, mean, contrast, sat, bump, rough in LAYERS:
    a = cv2.imread(os.path.join(SRC, file)).astype(np.float32)[..., ::-1] / 255
    if crop: x, y, s = crop; a = a[y:y + s, x:x + s]
    a = cv2.resize(a, (N, N), interpolation=cv2.INTER_AREA if a.shape[0] > N else cv2.INTER_LANCZOS4)
    a = np.clip(a, 0, 1)
    low = wide(a, N / 7)
    a = a / np.maximum(low, .02) * low.mean((0, 1)) * .75 + a * .25 # even light, so repeats do not show
    if not ready: a = seamless(a)
    grey = a.mean(2, keepdims=True)
    a = grey + (a - grey) * sat
    a = (a / a.mean((0, 1))) ** contrast * np.array(mean)
    a *= np.array(mean) / a.mean((0, 1))
    h = a.mean(2) / np.mean(mean)
    dx = dy = 0
    for s, k in ((.8, 1.0), (2.2, 1.3), (6, 1.5)): # fine grain and the bigger lumps
        b = wide(h, s)
        dx = dx + (np.roll(b, -1, 1) - np.roll(b, 1, 1)) * k * s ** .5
        dy = dy + (np.roll(b, -1, 0) - np.roll(b, 1, 0)) * k * s ** .5
    n = np.stack([-dx * bump, dy * bump, np.ones_like(h)], 2)
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    r = np.clip(rough + (.9 - np.clip(h, .4, 1.6)) * .12, .3, 1)
    colour.append(a); relief.append(np.dstack([n[..., 0] * .5 + .5, n[..., 1] * .5 + .5, r]))
    print(name, a.mean((0, 1)).round(2), "slope", np.abs(n[..., :2]).mean().round(3))
to8 = lambda a: (np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)[..., ::-1]
cv2.imwrite(OUT + "/surfaces.webp", to8(np.vstack(colour)), [cv2.IMWRITE_WEBP_QUALITY, 88])
half = np.vstack([cv2.resize(r.astype(np.float32), (512, 512), interpolation=cv2.INTER_AREA) for r in relief])
cv2.imwrite(OUT + "/relief.webp", to8(half), [cv2.IMWRITE_WEBP_QUALITY, 92])
