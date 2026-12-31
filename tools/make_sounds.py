"""Every sound except the engines, from CC0 recordings (assets/real/SOURCES.md says which).
    python3 tools/make_sounds.py <folder with the unpacked recordings>
Writes assets/sounds/<name>_<take>.wav. sounds.gd plays a take at random. Each is as loud as the made-up
sound it replaced (LOUD, the strongest 40 ms), so the volumes in the game still fit.
"""
import glob, os, sys
import numpy as np, soundfile as sf
from scipy.signal import butter, sosfiltfilt, resample_poly
from fractions import Fraction
SRC, RATE = sys.argv[1], 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sounds")
os.makedirs(OUT, exist_ok=True)
for f in glob.glob(OUT + "/*.wav"): os.remove(f)
rng = np.random.default_rng(3)
A, B, C, M, BG = "open/100-cc0-sfx/", "open/100-cc0-sfx-2/sfx100v2_", "open/75-cc0-breaking-falling-hit-sfx/bfh1_", "open/100-cc0-metal-and-wood-sfx/", "open/25-cc0-bang-firework-sfx/"
G, SW, HIT, STEP, DOOR = "open/guns/", "open/swishes-sound-pack/swishes/swish-", "open/37-hitspunches/hits/hit", "open/metal-footsteps-on-concrete/metal_steps_", "open/4-door-closes/door."
LOUD = {"bit": .20, "burst": .52, "catch": .19, "click": .17, "crash": .62, "door": .34, "flyby": .35, "fold": .25, "found": .11, "hurt": .36, "land": .54, "lock": .50, "portal": .30, "shard": .30, "shot_needle": .50, "shot_scatter": .54, "shot_shard": .20, "shot_snap": .34, "slam": .62, "step": .075, "dirt": .075, "swing": .28, "throw": .25, "draw": .25, "impact": .22, "far": .16}


def get(file, at=0.0, long=None, pitch=1.0, low=None, high=None, trim=True):
    """A piece of a recording from its first loud moment. low: cut below, high: cut above, in Hz."""
    x, r = sf.read(os.path.join(SRC, file), always_2d=True)
    x = x.mean(1)
    x = x[int(at * r):int((at + (long + .3) * pitch) * r) if long else None]
    q = Fraction(RATE / (r * pitch)).limit_denominator(400)
    x = resample_poly(x, q.numerator, q.denominator)
    if trim:
        w = int(RATE * .004); e = np.convolve(np.abs(x), np.ones(w) / w, "same")
        x = x[max(0, int(np.argmax(e > e.max() * .08)) - int(RATE * .003)):]
    if long: x = x[:int(long * RATE)]
    for f, kind in ((low, "highpass"), (high, "lowpass")):
        if f: x = sosfiltfilt(butter(2, f, kind, fs=RATE, output="sos"), x)
    n = min(len(x), int(RATE * .03)); x[len(x) - n:] *= np.linspace(1, 0, n) ** 2
    k = min(len(x), 60); x[:k] *= np.linspace(0, 1, k)
    return x / max(np.abs(x).max(), 1e-6)


def mix(*parts): # (sound, loudness, start)
    n = max(len(x) + int(t * RATE) for x, v, t in parts); y = np.zeros(n)
    for x, v, t in parts: i = int(t * RATE); y[i:i + len(x)] += x * v
    return y


def air(x, size=.5, much=.2, high=10000): # open ground and broken walls answer
    n = int(size * 3 * RATE); t = np.arange(n) / RATE
    ir = rng.normal(size=n) * np.exp(-t * 4.6 / size) * (rng.random(n) < .25)
    ir = sosfiltfilt(butter(2, high, "lowpass", fs=RATE, output="sos"), ir); ir[:int(.02 * RATE)] = 0
    wet = np.convolve(x, ir / np.sqrt((ir ** 2).sum()))[:len(x) + n]
    y = np.zeros(len(wet)); y[:len(x)] = x
    return y + wet * much


def fade(x, rate): return x * np.exp(-np.arange(len(x)) / RATE * rate)
def swell(x): t = np.linspace(0, 1, len(x)); return x * np.sin(np.pi * t) ** 1.3


def save(name, takes, gain=1.0):
    for i, x in enumerate(takes):
        w = int(RATE * .04); rms = np.sqrt(np.convolve(x * x, np.ones(w) / w, "same")).max()
        x = x * LOUD[name.split("_")[0] if name not in LOUD else name] * gain / rms
        x = np.where(np.abs(x) > .7, np.sign(x) * (.7 + .28 * np.tanh((np.abs(x) - .7) / .28)), x) # soft ceiling
        e = np.abs(x) > .0015; x = x[:len(x) - int(np.argmax(e[::-1]))]
        n = min(len(x), 500); x[len(x) - n:] *= np.linspace(1, 0, n)
        sf.write("%s/%s_%d.wav" % (OUT, name, i + 1), x, RATE, subtype="PCM_16")


# ---- guns: the close microphone for the crack, a far one for the room it makes
save("shot_snap", [mix((get(G + f, a - .02, .55, p), 1, 0), (fade(get(G + g_, b - .02, .8, p, high=5000), 4), .35, .012)) for f, a, g_, b, p in (
    ("AR-15/D_24P.wav", .55, "AR-15/D_32P.wav", .70, 1.0), ("AR-15/D_24P.wav", 3.91, "AR-15/D_32P.wav", 5.65, .97), ("AR-15/D_24P.wav", .55, "AR-15/D_32P.wav", 5.65, 1.04), ("AR-15/D_24P.wav", 3.91, "AR-15/D_32P.wav", .70, 1.02))])
pump = lambda p: mix((get("raw/gun-reload-sounds/shotguncock_0.wav", 0, .45, p), 1, 0))
save("shot_scatter", [mix((get(G + f, a - .02, .75, p), 1, 0), (get(G + f2, b - .02, 1.1, p * .8, high=1600), .55, 0), (pump(1.0), .16, .34)) for f, a, f2, b, p in (
    ("Nova/O_17P.wav", .69, "Mossberg/N_30P.wav", 1.70, 1.0), ("Nova/O_17P.wav", 3.71, "Mossberg/N_30P.wav", 4.96, .96), ("Mossberg/N_26P.wav", .79, "Nova/O_21P.wav", .43, 1.0))])
save("shot_needle", [mix((get(G + f, a - .02, .9, .94), 1, 0), (get(G + f2, b - .02, 1.7, .85, high=2600), .6, .015), (get("raw/gun-reload-sounds/gunreload1.wav", 1.2, .35), .13, .62), (get("raw/gun-reload-sounds/assaultriflereload1_0.wav", 1.0, .4), .10, .86)) for f, a, f2, b in (
    ("Tikka/W_24P.wav", .76, "Tikka/W_29P.wav", .58), ("Tikka/W_24P.wav", 5.38, "Mosin Nagant/M_26P.wav", 1.10))])
save("shot_shard", [mix((get(G + "PPSh/P_16P.wav", .27, .35, p, high=6500), 1, 0), (get(M + "metal_hit_04.ogg", 0, .16, 1.3), .25, 0)) for p in (1.12, 1.2, 1.05)])
save("draw", [mix((get("raw/gun-reload-sounds/gunreload1.wav", 0, 1.55, 1.9), .8, 0), (get("raw/gun-reload-sounds/shotguncock_0.wav", 0, .4, 1.15), .7, .26)), mix((get("raw/gun-reload-sounds/assaultriflereload1_0.wav", 0, 1.5, 2.2), 1, 0), (get("raw/gun-reload-sounds/shotguncock_0.wav", 0, .4, 1.3), .5, .30))])
save("impact", [mix((get(C + "rock_%s.ogg" % f, 0, .5, p), 1, 0), (get(BG + "shot_01.ogg", 0, .12, 1.3), .5, 0), (fade(get(B + "stones_0%d.ogg" % k, 0, .5), 5), .35, .07)) for f, p, k in (("breaking_02", 1.0, 1), ("breaking_03", .95, 2), ("hit_01", .85, 3), ("falling_08", 1.05, 1))])
def zip_(p): # a bullet goes by: the crack in front of it, then torn air that falls in pitch
    x = get("raw/air-whoosh/whoosh2_0.wav", 1.2, .5, 1.0, trim=False); t = np.arange(len(x)) / RATE
    n = sosfiltfilt(butter(2, (1500, 7000), "bandpass", fs=RATE, output="sos"), rng.normal(size=len(t))); n = np.interp(t * (1.9 - 1.9 * t) * p, t, n)
    return mix((get(G + "Ruger Single Six/S_11P.wav", .59, .05, 1.7, low=1800), .9, .055), (n / np.abs(n).max() * np.exp(-((t - .075) / .055) ** 2), .9, 0))
save("flyby", [zip_(1.0), zip_(1.2), zip_(.85)])

# ---- the hammer and hits
save("swing", [mix((swell(get(SW + "%d.wav" % n, 0, None, .55, low=150, trim=False)), 1, 0), (swell(get(B + "air_02.ogg", 0, .34, p, 250, 2600, False)), .8, 0)) for n, p in ((9, .55), (4, .6), (12, .5))])
save("slam", [air(mix((get(A + "slam_02.ogg", 0, .6, .8), 1, 0), (get(BG + "cannon_04.ogg", 0, .7, .9, high=900), .7, 0), (get(M + f, 0, .5), .35, 0), (get(C + "rock_breaking_01.ogg", 0, 1.0), .5, .03)), .35, .12) for f in ("metal_hit_03.ogg", "metal_slam_01.ogg", "metal_sheet_05.ogg")])
save("hurt", [mix((get(HIT + "%02d.mp3.flac" % n, 0, .35), 1, 0), (get(C + "hit_%02d.ogg" % k, 0, .2), .3, 0)) for n, k in ((12, 3), (19, 5), (23, 8), (31, 10))])
save("shard", [mix((get(C + "glass_breaking_%02d.ogg" % n, 0, .8, .9), .9, 0), (get(M + "metal_falling_0%d.ogg" % k, 0, 1.0), .5, .05), (get(BG + "bang_0%d.ogg" % k, 0, .5, 1.1), .9, 0)) for n, k in ((1, 1), (4, 2), (6, 1))])

# ---- feet
save("step", [mix((get(STEP + "%02d.wav" % n, 0, .14, .82, high=2600), 1, 0), (get(B + "footstep_0%d.ogg" % (1 + n % 2), .08, .16), .3, .01)) for n in (1, 3, 6, 8, 11, 14, 17, 20)])
snow = "open/42-snow-and-gravel-footsteps/Corsica_S-Walking_in_Snow/Corsica_S-Walking_on_snow_covered_gravel_%02d.flac"
save("dirt", [mix((get(snow % n, 0, .32, .92, low=90), 1, 0), (get(STEP + "%02d.wav" % n, 0, .1, .6, high=500), .35, 0)) for n in (3, 4, 5, 8, 9, 11, 13, 15)])

# ---- the cube and what comes out of it
save("throw", [mix((swell(get(SW + "%d.wav" % n, 0, None, .75, low=160, trim=False)), 1, 0), (swell(get(B + "air_02.ogg", 0, .26, .7, 300, 3500, False)), .7, 0), (get(HIT + "%02d.mp3.flac" % (n + 9), 0, .2, high=700), .3, 0)) for n in (7, 9, 5)])
save("burst", [air(mix((get(BG + "bang_0%d.ogg" % n, 0, .7, .85), 1, 0), (get(B + "air_02.ogg", 0, .8), .35, .04), (get(M + "metal_slam_01.ogg", 0, .5), .6, .02)), .4, .12) for n in (1, 9)])
save("click", [mix((get(f, 0, .2, p), 1, 0), (get(A + "switch_02.ogg", 0, .1), .4, 0)) for f, p in ((M + "metal_hit_01.ogg", 1.1), (M + "metal_hit_04.ogg", .8), (B + "metal_02.ogg", .9), (B + "metal_03.ogg", .85), (C + "metal_hit_06.ogg", 1.0), (M + "metal_hit_05.ogg", .75))])
save("lock", [mix((get(M + "metal_slam_01.ogg", 0, .5), 1, 0), (get(A + "slam_04.ogg", 0, .3, .9), .7, 0), (get("raw/mechanical-sounds/clank1.wav", .05, .5), .5, .03)), mix((get(B + "metal_hit_01.ogg", 0, .6, .9), .8, 0), (get(A + "slam_02.ogg", 0, .5, .95), .9, 0), (get(M + "metal_hit_03.ogg", 0, .35), .5, .02))])
save("fold", [mix((get(B + "air_02.ogg", 0, .8, 1.1), .35, 0), (get(M + "metal_close_01.ogg", 0, .8), 1, 0), *[(get(B + "metal_0%d.ogg" % (2 + i % 4), 0, .2, 1 + i * .05), .5 - i * .05, .08 + i * .085) for i in range(6)], (get(A + "slam_04.ogg", 0, .25, 1.1), .8, .62))])
save("catch", [mix((get(HIT + "%d.mp3.flac" % n, 0, .16, 1.2), 1, 0), (get("open/metal-interactions/metal_interactions/metal_button_press2.wav", 0, .3), .6, .01)) for n in (12, 14, 17)])
save("land", [mix((get(A + "slam_02.ogg", 0, .5, .85), 1, 0), (get("raw/jump-landing-sound/jumpland.wav", 0, .35), .8, 0), (get(M + "metal_sheet_0%d.ogg" % n, 0, .4, .8), .22, .02), (get("raw/mechanical-sounds/rattle1.wav", 0, .6), .25, .05)) for n in (5, 6, 3)])
save("door", [mix((get(A + "door_close_01.ogg", 0, .45), 1, 0), (get(B + "door_01.ogg", 0, .35, .9), .8, 0), (get(DOOR + "2.ogg", 0, .4), .25, 0)), mix((get(B + "door_03.ogg", 0, .5), 1, 0), (get(A + "door_close_02.ogg", 0, .5), .6, .01))])
save("crash", [air(mix((get(A + "slam_0%d.ogg" % s, 0, .6, .85), 1, 0), (get(BG + "cannon_01.ogg", 0, .9, .9, high=1200), .8, 0), (get(M + "metal_sheet_0%d.ogg" % m, 0, .6, .75), .8, .01), (get(C + "glass_breaking_0%d.ogg" % g_, 0, .9), .55, .05), (get(M + "metal_falling_01.ogg", 0, 1.6), .4, .18), (get(C + "metal_falling_0%d.ogg" % (g_ - 2), 0, .9), .35, .42)), .4, .12) for s, m, g_ in ((3, 6, 3), (7, 3, 6), (6, 1, 4))])
coin = [(7.12, .3), (13.44, .35), (18.45, .3), (10.03, .3), (0.38, .3)]
save("bit", [mix((get("raw/coin-sounds/coinsounds011015.wav", t, d, .8, low=700), 1, 0), (get("raw/metal-impact-sounds/clink3.wav", 0, .25, 1.15), .35, 0)) for t, d in coin])
bell = lambda p: get("raw/metal-impact-sounds/bing1.wav", 0, .7, p)
save("found", [air(mix((bell(.84), .8, 0), (bell(1.06), .8, .11), (bell(1.26), 1, .22)), .8, .16, 6000)])
w = get("raw/air-whoosh/whoosh2_0.wav", 0, 1.5, 1.1, trim=False)
save("portal", [mix((swell(w), .8, 0), (get(B + "thunder_01.ogg", .7, 1.6, 1.2), 1, .25), (get(B + "air_01.ogg", 0, 1.3)[::-1], .5, 0), (get(BG + "bang_03.ogg", 0, .8, .7, high=700), .9, .5))])

# ---- a war further off
save("far", [air(x, .9, .5, 1400) for x in (get("raw/chunky-explosion/Chunky_Explosion.mp3", 0, 2.6, .8, high=1100), get(BG + "cannon_01.ogg", 0, 1.2, .6, high=1000), get(BG + "bang_03.ogg", 0, 1.1, .55, high=1000),
    mix(*[(get(G + "AK-47/C_29P.wav", 1.05, .5, .95, high=1100), .8, t) for t in (0, .105, .212, .33, .44)]), mix(*[(get(G + "Mosin Nagant/M_26P.wav", 1.12, .9, .9, high=900), v, t) for v, t in ((1, 0), (.6, .8))]))])
x, r = sf.read(os.path.join(SRC, "raw/wind1/wind1.wav"), always_2d=True)
x = resample_poly(x.mean(1)[r * 4:r * 21], 1, 2); r //= 2; n = r * 2 # 15 seconds that join up
x[:n] = x[:n] * np.sqrt(np.linspace(0, 1, n)) + x[-n:] * np.sqrt(np.linspace(1, 0, n)); x = x[:-n]
sf.write(OUT + "/wind.wav", x / np.abs(x).max() * .8, r, subtype="PCM_16")
fire, r = sf.read(os.path.join(SRC, "raw/fire-crackling/fire-1.wav"), always_2d=True)
fire = fire.mean(1); n = r // 2; fire[:n] = fire[:n] * np.linspace(0, 1, n) ** .5 + fire[-n:] * np.linspace(1, 0, n) ** .5; fire = fire[:-n]
sf.write(OUT + "/fire.wav", fire / np.abs(fire).max() * .8, r, subtype="PCM_16")
