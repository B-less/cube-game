"""An overcast evening full of smoke, with the low sun behind it.   python3 tools/make_sky.py
Writes assets/real/sky.webp: all round (u), from the horizon to straight up (v). The sun is at u = .5.
"""
import os, cv2, numpy as np
from scipy.ndimage import map_coordinates
W, H = 2048, 640
rng = np.random.default_rng(5)
SUN = np.array([0, np.sin(np.radians(24)), np.cos(np.radians(24))])


def field(n, power):
    """Endless cloud noise, n by n."""
    f = np.fft.fftfreq(n)[:, None] ** 2 + np.fft.fftfreq(n)[None] ** 2
    f[0, 0] = 1
    a = np.fft.ifft2(np.fft.fft2(rng.normal(size=(n, n))) / f ** (power / 2)).real
    return (a - a.mean()) / a.std()


N = 2048
big, fine = field(N, 1.75), field(N, 1.35)
take = lambda a, x, y: map_coordinates(a, [(y * N) % N, (x * N) % N], order=1, mode="wrap")
v, u = np.mgrid[0:H, 0:W]
el = (1 - (v + .5) / H) ** 1.35 * np.pi / 2 # more pixels near the horizon
az = ((u + .5) / W - .5) * 2 * np.pi
D = np.stack([np.sin(az) * np.cos(el), np.sin(el), np.cos(az) * np.cos(el)], 2)
near = np.clip(D @ SUN, -1, 1)


def cloud(high, size, cover, sharp, warp):
    k = high / (D[..., 1] + .045)
    x, y = D[..., 0] * k * size, D[..., 2] * k * size
    def dens(x, y):
        wx, wy = take(fine, x * .7 + .3, y * .7) * warp, take(fine, x * .7, y * .7 + .6) * warp
        return np.clip((take(big, x + wx, y + wy) + .33 * take(fine, x * 3.1, y * 3.1) + cover) * sharp, 0, 1)
    d = dens(x, y); shade = np.zeros_like(d)
    for i in range(1, 9): shade += dens(x + SUN[0] * i * .0035, y + SUN[2] * i * .0035) # thickness on the way to the sun
    return d, np.exp(-shade * .36)


h = np.sin(el)[..., None]
glow = lambda p: np.maximum(near, 0)[..., None] ** p
low, top = np.array([.62, .50, .39]), np.array([.235, .27, .33])
sky = low + (top - low) * (1 - np.exp(-h * 4.2))
sky = sky + np.array([1.0, .62, .30]) * (glow(6) * .34 + glow(60) * .55) + np.array([1, .85, .6]) * glow(900) * 2.2
for high, size, cover, sharp, warp, dark, lit in ((1.0, .085, .34, .75, .010, (.20, .205, .225), (.88, .70, .53)), (.62, .115, -.28, .85, .014, (.115, .108, .112), (.72, .50, .34))):
    d, light = cloud(high, size, cover, sharp, warp)
    edge = (1 - d) ** 1.5
    c = np.array(dark) + (np.array(lit) - dark) * (light * (.35 + .65 * np.maximum(near, 0) ** 1.5))[..., None]
    c = c + np.array([1.0, .66, .36]) * (edge * light * np.maximum(near, 0) ** 14)[..., None] * 1.5 # silver lining
    a = (d * np.clip((h[..., 0] - .015) / .10, 0, 1) * .93)[..., None]
    sky = sky * (1 - a) + c * a
haze = np.exp(-h * 13) # smoke lies on the horizon
sky = sky * (1 - haze * .8) + (np.array([.50, .405, .325]) + np.array([.55, .34, .16]) * glow(5)) * haze * .8
out = np.clip(sky / 2.0, 0, 1) ** (1 / 2.2) # halved, so the sun may be brighter than white
out += (rng.random(out.shape) - .5) / 255
p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "real", "sky.webp")
cv2.imwrite(p, (np.clip(out, 0, 1) * 255 + .5).astype(np.uint8)[..., ::-1], [cv2.IMWRITE_WEBP_QUALITY, 92])
cv2.imwrite("/tmp/sky.jpg", cv2.resize((np.clip(sky * .95, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8)[..., ::-1], (1800, 562)))
