"""Builds the bike, glider, giant robot and bridge tile in Blender.

    python3 tools/make_vehicles.py [bike glider robot bridge]

Writes assets/vehicles/<name>.glb and tools/<name>.blend. All designs are our own.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *

LR = ((1, "L"), (-1, "R"))


def bike():
    start()
    F, B, R = .74, -.72, .34
    for z, n, w in ((F, "F", .066), (B, "B", .088)):
        ring(f"wheel_{n}_tyre", "rubber", (0, R, z), R - .062, .062, wide=w / .062, sides=12)
        ring(f"wheel_{n}_tyre", "steel", (0, R, z), R - .125, .018, wide=2.6)
        for k in range(5):
            a = 2 * math.pi * k / 5
            for s in (-.17, .17):
                tube(f"wheel_{n}_tyre", "steel", [(0, R + math.sin(a) * .05, z + math.cos(a) * .05), (0, R + math.sin(a + s) * .215, z + math.cos(a + s) * .215)], .013)
        disc(f"wheel_{n}_tyre", "dark", [(-.07, .05), (.07, .05)], (0, R, z), seg=18)
        for s in ((-1, 1) if n == "F" else (1,)):
            ring(f"wheel_{n}_tyre", "gold", (s * .062, R, z), .125, .013, wide=.25)
    # frame, engine, swing arm
    for s, g in LR:
        tube(f"frame_spine{g}", "paint", [(s * .05, .93, .42), (s * .15, .78, .18), (s * .16, .60, -.12), (s * .11, .47, -.30)], .030, smooth=5)
        tube(f"frame_cradle{g}", "steel", [(s * .06, .84, .42), (s * .14, .48, .30), (s * .14, .33, .02), (s * .12, .42, -.28)], .020, smooth=5)
        box(f"frame_arm{g}", "steel", (s * .115, .385, -.50), (.035, .085, .52), rot=(-.12, 0, 0), bevel=.015)
        tube(f"frame_tail{g}", "steel", [(s * .10, .66, -.20), (s * .09, .86, -.72)], .015)
        box(f"frame_peg{g}", "dark", (s * .20, .40, -.24), (.14, .022, .05))
        tube(f"frame_fork{g}", "gold", [(s * .105, .92, .50), (s * .105, .58, .655)], .030)
        tube(f"frame_fork{g}", "steel", [(s * .105, .60, .645), (s * .105, R, F)], .022)
        box(f"frame_fork{g}", "dark", (s * .098, R + .07, F - .11), (.04, .11, .07), rot=(.5, 0, 0))
    box("frame_engine", "steel", (0, .47, .06), (.27, .27, .40), bevel=.05)
    for k in range(6):
        box("frame_engine", "dark", (0, .60 + k * .024, .17 - k * .012), (.30, .009, .22), rot=(.35, 0, 0), bevel=.002)
    for s, g in LR:
        disc("frame_engine", "dark", [(s * .13, .115), (s * .165, .105), (s * .17, .05)], (0, .43, .02), seg=24)
    tube("frame_shock", "lime", [(0, .46, -.36), (0, .70, -.16)], .040, seg=12)
    # handlebar turns with the fork
    box("frame_bar", "dark", (0, .935, .47), (.26, .035, .10), bevel=.012)
    for s, g in LR:
        tube("frame_bar", "dark", [(s * .11, .945, .47), (s * .24, .955, .42), (s * .37, .925, .33)], .015, smooth=4)
        tube("frame_bar", "rubber", [(s * .27, .950, .40), (s * .385, .920, .32)], .021, seg=10)
        tube("frame_bar", "steel", [(s * .20, .965, .47), (s * .37, .950, .41)], .006)
        tube("frame_bar", "dark", [(s * .22, .955, .44), (s * .33, 1.08, .43)], .007)
        box("frame_bar", "dark", (s * .35, 1.10, .43), (.12, .065, .018), bevel=.012)
    box("frame_bar", "lime", (0, .965, .455), (.13, .055, .012), rot=(-.7, 0, 0), bevel=.002)
    # bodywork
    loft("body_tank", "paint", "z", curve([(-.14, 0, .74, .07, .07), (-.02, 0, .79, .135, .115), (.14, 0, .82, .175, .135), (.30, 0, .83, .155, .125), (.42, 0, .84, .06, .06)], 6), power=2.8)
    loft("body_seat", "seat", "z", curve([(-.56, 0, .84, .07, .025), (-.42, 0, .805, .13, .04), (-.24, 0, .765, .13, .045), (-.10, 0, .76, .075, .04)], 5), power=3)
    loft("body_tail", "paint", "z", curve([(-1.02, 0, .985, .022, .012), (-.88, 0, .935, .085, .035), (-.66, 0, .845, .125, .055), (-.44, 0, .745, .115, .055), (-.30, 0, .695, .06, .03)], 6), power=3)
    loft("body_nose", "paint", "z", curve([(.40, 0, .93, .165, .16), (.56, 0, .90, .165, .145), (.72, 0, .845, .125, .095), (.84, 0, .80, .045, .035)], 6), power=2.6)
    for s, g in LR:
        loft(f"body_side{g}", "paint", "z", curve([(-.24, s * .16, .43, .010, .05), (-.05, s * .185, .47, .016, .13), (.20, s * .195, .56, .018, .19), (.40, s * .175, .68, .016, .17), (.56, s * .14, .80, .010, .07)], 6), seg=18, power=3)
        box(f"body_side{g}", "dark", (s * .212, .55, .20), (.012, .07, .20), rot=(-.35, 0, 0), bevel=.004)
        tube(f"body_pipe{g}", "steel", [(s * .10, .36, .24), (s * .13, .27, .02), (s * .16, .34, -.30), (s * .185, .52, -.54)], .026, smooth=5)
        loft(f"body_pipe{g}", "dark", "z", [(-.92, s * .195, .70, .036, .040), (-.90, s * .195, .69, .048, .054), (-.58, s * .188, .54, .050, .056), (-.54, s * .186, .52, .026, .028)], seg=16)
        box(f"light_head{g}", "beam", (s * .072, .845, .765), (.085, .022, .05), rot=(0, s * .45, -s * .25), bevel=.004)
    loft("body_mudguard", "paint", "z", [(z, 0, R + math.sqrt(max(.0, (R + .035) ** 2 - (z - F) ** 2)), .085, .012) for z in np.linspace(F - .30, F + .20, 12)], seg=16)
    loft("glass_screen", "glass", "z", curve([(.37, 0, 1.13, .105, .012), (.47, 0, 1.08, .125, .014), (.60, 0, .985, .115, .014), (.66, 0, .935, .09, .010)], 5), seg=18)
    box("light_tail", "red", (0, .972, -1.02), (.15, .022, .03), bevel=.004)
    box("light_belly", "lime", (0, .262, .02), (.10, .015, .52), bevel=.004)
    save("bike")


def glider():
    """The pilot lies in a cradle under one big swept wing. Origin is under the cradle."""
    start()
    Y = 1.55
    loft("frame_keel", "dark", "z", curve([(1.55, 0, Y - .02, .02, .02), (1.2, 0, Y, .10, .09), (.3, 0, Y + .02, .16, .13), (-.8, 0, Y + .02, .11, .09), (-2.3, 0, Y + .08, .05, .05)], 6), seg=18)
    for s, g in LR:
        tube(f"frame_spar{g}", "steel", [(s * .1, Y, .35), (s * 4.55, Y + .30, -.78)], .038)
        tube(f"frame_strut{g}", "steel", [(s * .12, Y - .05, .60), (s * .34, .66, .52)], .022)
        tube(f"frame_strut{g}", "steel", [(s * .12, Y - .05, -.60), (s * .30, .62, -.55)], .022)
        tube(f"frame_strut{g}", "steel", [(s * .34, .66, .52), (s * 1.95, Y + .12, -.12)], .014)
        tube(f"frame_rail{g}", "dark", [(s * .34, .70, .95), (s * .34, .62, .50), (s * .30, .58, -.60), (s * .24, .62, -1.15)], .026, smooth=5)
        tube(f"frame_grip{g}", "rubber", [(s * .34, .74, .74), (s * .20, .80, .80)], .022)
    tube("frame_bar", "dark", [(-.34, .72, .86), (0, .78, .96), (.34, .72, .86)], .020, smooth=5)
    for z, w in ((.28, .56), (-.15, .52), (-.62, .46)):
        box("frame_sling", "seat", (0, .60, z), (w, .03, .28), bevel=.01)
    tube("frame_skid", "steel", [(0, .40, .80), (0, .22, .45), (0, .20, -.5), (0, .34, -.95)], .025, smooth=5)
    for z in (.45, -.5):
        tube("frame_skid", "steel", [(-.30, .60, z), (0, .21, z), (.30, .60, z)], .016)

    def st(x):  # shape of the wing at a distance from the centre
        t = x / 4.9
        return (Y + .05 + .30 * t**1.5, .98 - 1.95 * t**1.15, 1.95 * (1 - t) ** .75 + .42, .20 * (1 - t) + .045)
    cuts = [.10, .95, 1.80, 2.62, 3.40, 4.12, 4.72]
    for s, g in LR:
        for i in range(6):
            a, b = cuts[i] + .008, cuts[i + 1] - .008
            wing(f"body_wing{i}{g}", "paint" if i in (0, 3, 5) else "white", [(s * x, *st(x)) for x in np.linspace(a, b, 5)])
        y, z, c, _ = st(4.75)
        loft(f"body_tip{g}", "dark", "z", curve([(z + .10, s * 4.76, y, .012, .02), (z - .15, s * 4.77, y + .10, .020, .16), (z - .45, s * 4.79, y + .30, .018, .30), (z - .72, s * 4.81, y + .46, .008, .12)], 5), seg=14)
        box(f"light_tip{g}", "lime", (s * 4.79, y + .02, z - .35), (.035, .025, .5), bevel=.004)
        # quiet ring fans that keep it moving
        c = (s * .62, Y + .26, -1.32)
        ring(f"body_fan{g}", "white", c, .33, .045, axis="z", wide=2.6)
        disc(f"body_fan{g}", "dark", [(-.12, .02), (-.05, .06), (.08, .055), (.16, .004)], c, axis="z", seg=16)
        for k in range(3):
            a = 2 * math.pi * k / 3 + .3
            tube(f"body_fan{g}", "steel", [(c[0], c[1], c[2] - .08), (c[0] + math.cos(a) * .32, c[1] + math.sin(a) * .32, c[2] - .08)], .010)
        for k in range(6):
            a = 2 * math.pi * k / 6
            box(f"wheel_blades{g}", "dark", (c[0] + math.cos(a) * .17, c[1] + math.sin(a) * .17, c[2] + .02), (.25, .012, .075), rot=(0, 0, a), bevel=.003)
        box(f"frame_fanmount{g}", "dark", (s * .40, Y + .12, -1.30), (.42, .05, .16), rot=(0, 0, s * .35))
        wing(f"body_tail{g}", "paint", [(s * x, Y + .10 + .42 * x, -1.85 - .28 * x, .62 - .22 * x, .05) for x in np.linspace(.05, 1.15, 5)])
        box(f"light_tail{g}", "red", (s * 1.16, Y + .585, -2.40), (.03, .03, .30), bevel=.004)
    loft("body_nose", "paint", "z", curve([(1.62, 0, Y - .03, .015, .015), (1.35, 0, Y, .11, .10), (1.02, 0, Y + .04, .17, .14), (.70, 0, Y + .08, .12, .10)], 6), seg=20)
    loft("glass_screen", "glass", "z", curve([(1.16, 0, .78, .05, .02), (1.08, 0, .84, .22, .05), (.96, 0, .93, .31, .05), (.84, 0, 1.03, .32, .035)], 5), seg=20, power=3)
    box("light_nose", "beam", (0, Y - .03, 1.615), (.10, .025, .03), bevel=.004)
    save("glider")


def robot():
    """7.8 m tall. The pilot sits behind the glass in the chest."""
    start()

    def joint(name, c, r, w, m="steel"):
        disc(name, m, [(-w / 2, r * .75), (-w / 2 + .05, r), (w / 2 - .05, r), (w / 2, r * .75)], c, seg=28)
        for s in (-1, 1):
            disc(name, "dark", [(s * w / 2, r * .55), (s * (w / 2 + .04), r * .45)], c, seg=20)

    # hips
    box("frame_hip_core", "steel", (0, 4.02, 0), (1.25, .50, .75), bevel=.10)
    disc("frame_hip_waist", "dark", [(4.2, .50), (4.3, .42), (4.46, .42), (4.56, .52)], (0, 0, 0), axis="y", seg=28)
    box("body_hip_front", "paint", (0, 3.95, .46), (.62, .74, .20), rot=(-.12, 0, 0), bevel=.05, taper=(1.35, 1))
    box("body_hip_back", "white", (0, 4.0, -.46), (.80, .62, .22), rot=(.12, 0, 0), bevel=.05)
    # legs
    for s, g in LR:
        x = s * .88
        joint(f"frame_thigh{g}_ball", (x, 4.0, 0), .37, .62)
        loft(f"frame_thigh{g}_bone", "dark", "y", [(2.45, x, 0, .20, .22), (3.0, x, 0, .19, .21), (3.9, x, 0, .24, .25)], seg=16)
        for k in (-1, 1):
            tube(f"frame_thigh{g}_ram", "steel", [(x + k * .26, 3.75, -.18), (x + k * .24, 2.65, -.20)], .055, seg=12)
        loft(f"body_thigh{g}_plate", "paint", "y", curve([(2.62, x, .10, .30, .24), (3.0, x, .13, .37, .32), (3.5, x, .10, .40, .35), (3.86, x, .06, .30, .26)], 5), seg=20, power=4)
        box(f"body_thigh{g}_side", "white", (x + s * .43, 3.42, .02), (.10, .74, .50), rot=(0, 0, -s * .05), bevel=.04)
        joint(f"frame_shin{g}_knee", (x, 2.34, 0), .30, .66)
        box(f"body_shin{g}_cap", "white", (x, 2.42, .34), (.46, .46, .16), rot=(-.10, 0, 0), bevel=.06, taper=(.75, 1))
        loft(f"frame_shin{g}_bone", "dark", "y", [(.75, x, -.02, .17, .19), (1.6, x, -.04, .19, .22), (2.25, x, 0, .20, .22)], seg=16)
        loft(f"body_shin{g}_plate", "paint", "y", curve([(.78, x, .10, .30, .26), (1.15, x, .10, .38, .34), (1.70, x, .10, .40, .38), (2.08, x, .10, .30, .28)], 5), seg=20, power=4)
        loft(f"body_shin{g}_calf", "white", "y", curve([(.95, x, -.24, .22, .12), (1.45, x, -.32, .28, .20), (1.95, x, -.26, .22, .12)], 5), seg=18, power=3.4)
        for k in range(3):
            box(f"body_shin{g}_calf", "dark", (x, 1.28 + k * .17, -.525 + abs(k - 1) * .03), (.34, .06, .04), bevel=.01)
        box(f"light_shin{g}_strip", "lime", (x + s * .385, 1.45, .12), (.03, .62, .07), bevel=.008)
        joint(f"frame_foot{g}_ankle", (x, .60, 0), .23, .52)
        box(f"frame_foot{g}_sole", "dark", (x, .11, .12), (.80, .22, 1.50), bevel=.05)
        box(f"body_foot{g}_top", "paint", (x, .36, .22), (.70, .34, 1.02), bevel=.07, taper=(.72, .55))
        box(f"body_foot{g}_toe", "white", (x, .27, .82), (.68, .26, .30), rot=(.0, 0, 0), bevel=.06, taper=(.9, .5))
        box(f"body_foot{g}_heel", "white", (x, .30, -.52), (.50, .32, .26), bevel=.06, taper=(.9, .6))
    # chest: a cabin with a wide window, not a face
    loft("frame_torso_core", "dark", "y", [(4.50, 0, 0, .55, .42), (5.0, 0, 0, .72, .50), (6.1, 0, -.08, .95, .55), (6.45, 0, -.08, .80, .45)], seg=20, power=3.4)
    box("frame_torso_seat", "seat", (0, 5.18, .10), (.60, .16, .56), bevel=.06)
    box("frame_torso_seat", "seat", (0, 5.58, -.16), (.58, .76, .16), rot=(-.18, 0, 0), bevel=.06)
    for s, g in LR:
        loft(f"body_torso_side{g}", "paint", "y", curve([(4.72, s * .62, .12, .20, .42), (5.15, s * .86, .16, .24, .58), (5.75, s * 1.06, .10, .28, .66), (6.28, s * 1.00, .0, .30, .52)], 5), seg=20, power=4)
        box(f"body_torso_vent{g}", "dark", (s * .98, 5.62, .755), (.30, .42, .05), rot=(-.02, s * .22, 0), bevel=.02)
        for k in range(4):
            box(f"body_torso_vent{g}", "steel", (s * .98, 5.48 + k * .095, .785), (.26, .03, .03), rot=(-.02, s * .22, 0), bevel=.005)
        box(f"light_torso_lamp{g}", "beam", (s * .74, 6.24, .50), (.24, .12, .08), rot=(0, s * .15, 0), bevel=.02)
        loft(f"body_torso_pack{g}", "white", "y", curve([(4.95, s * .46, -.66, .20, .16), (5.4, s * .48, -.80, .30, .28), (6.2, s * .48, -.80, .30, .28), (6.62, s * .46, -.72, .20, .18)], 5), seg=20, power=3.4)
        disc(f"light_torso_jet{g}", "lime", [(4.90, .16), (4.96, .16)], (s * .46, 0, -.68), axis="y", seg=20)
        box(f"body_torso_fin{g}", "paint", (s * .82, 6.42, -.95), (.07, 1.35, .42), rot=(-.42, 0, -s * .30), bevel=.02, taper=(1, .45))
    box("body_torso_chin", "paint", (0, 4.98, .60), (1.00, .42, .36), rot=(.20, 0, 0), bevel=.07, taper=(1.15, 1))
    box("body_torso_brow", "paint", (0, 6.20, .42), (1.20, .26, .52), rot=(.18, 0, 0), bevel=.07)
    loft("glass_torso_window", "glass", "x", curve([(-.66, .52, 5.62, .10, .36), (-.40, .62, 5.62, .18, .44), (0, .66, 5.62, .20, .46), (.40, .62, 5.62, .18, .44), (.66, .52, 5.62, .10, .36)], 4), seg=20, power=3)
    # head: a low turret with one long lamp
    disc("frame_head_neck", "dark", [(6.40, .30), (6.62, .26)], (0, 0, -.04), axis="y", seg=24)
    loft("body_head_dome", "white", "y", curve([(6.60, 0, -.02, .46, .42), (6.78, 0, 0, .54, .50), (6.98, 0, -.03, .46, .42), (7.10, 0, -.06, .24, .22)], 5), seg=28, power=2.8)
    loft("glass_head_visor", "glass", "x", [(-.47, .30, 6.80, .10, .06), (-.30, .43, 6.80, .10, .085), (0, .47, 6.80, .10, .09), (.30, .43, 6.80, .10, .085), (.47, .30, 6.80, .10, .06)], seg=16)
    box("light_head_strip", "lime", (0, 6.80, .575), (.50, .035, .02), bevel=.004)
    for s, g in LR:
        tube(f"frame_head_mast{g}", "steel", [(s * .30, 7.0, -.22), (s * .38, 7.75 if s > 0 else 7.45, -.36)], .022)
    # arms
    for s, g in LR:
        x = s * 1.62
        joint(f"frame_arm{g}_ball", (x - s * .10, 6.02, -.02), .36, .56)
        loft(f"body_arm{g}_pad", "paint", "x", curve([(x - s * .28, 0, 6.16, .44, .36), (x + s * .02, 0, 6.20, .56, .46), (x + s * .34, 0, 6.12, .50, .44), (x + s * .52, 0, 6.02, .30, .28)], 5), seg=24, power=3.4)
        box(f"body_arm{g}_edge", "white", (x + s * .14, 5.76, 0), (.74, .12, 1.00), rot=(0, 0, -s * .12), bevel=.04)
        loft(f"frame_arm{g}_bone", "dark", "y", [(4.70, x + s * .06, 0, .18, .19), (5.75, x + s * .02, 0, .22, .22)], seg=16)
        loft(f"body_arm{g}_sleeve", "white", "y", curve([(4.86, x + s * .06, 0, .24, .25), (5.2, x + s * .05, 0, .29, .30), (5.62, x + s * .04, 0, .27, .28)], 4), seg=18, power=3.6)
        e = x + s * .08
        joint(f"frame_fore{g}_elbow", (e, 4.56, 0), .25, .54)
        loft(f"frame_fore{g}_bone", "dark", "y", [(3.05, e, .02, .17, .18), (4.45, e, 0, .19, .20)], seg=16)
        loft(f"body_fore{g}_plate", "paint", "y", curve([(3.12, e, .03, .29, .30), (3.45, e, .03, .37, .38), (4.0, e, .02, .36, .37), (4.34, e, 0, .25, .26)], 5), seg=20, power=4)
        box(f"body_fore{g}_guard", "white", (e + s * .40, 3.72, .02), (.10, .98, .46), rot=(0, 0, s * .03), bevel=.04)
        box(f"light_fore{g}_strip", "lime", (e + s * .458, 3.72, .02), (.02, .66, .07), bevel=.006)
        box(f"frame_fore{g}_palm", "steel", (e, 2.86, .02), (.32, .40, .46), bevel=.07)
        for k in range(3):
            z = -.15 + k * .17
            box(f"frame_fore{g}_fingers", "dark", (e + s * .04, 2.55, z), (.15, .30, .13), rot=(0, 0, -s * .12), bevel=.035)
            box(f"frame_fore{g}_fingers", "dark", (e - s * .02, 2.29, z), (.14, .27, .12), rot=(0, 0, -s * .55), bevel=.035)
        box(f"frame_fore{g}_fingers", "dark", (e - s * .17, 2.70, .25), (.15, .34, .14), rot=(-.5, 0, s * .30), bevel=.035)
    save("robot")


def bridge():
    """One 2 m tile. The game lays as many as the gap needs. Walking surface at y = 0."""
    start()
    box("frame_tile_plate", "dark", (0, -.05, 0), (3.5, .10, 1.95), bevel=.02)
    for k in range(6):
        box("body_tile_tread", "steel", (0, .004, -.80 + k * .32), (3.1, .012, .12), bevel=.003)
    for s, g in LR:
        box(f"body_tile_edge{g}", "paint", (s * 1.70, .03, 0), (.18, .20, 1.95), bevel=.04)
        box(f"light_tile_edge{g}", "lime", (s * 1.70, .137, 0), (.06, .02, 1.80), bevel=.004)
        tube(f"frame_tile_beam{g}", "steel", [(s * 1.55, -.55, -.97), (s * 1.55, -.55, .97)], .05)
        tube(f"frame_tile_beam{g}", "steel", [(s * 1.55, -.55, -.95), (s * 1.55, -.10, 0), (s * 1.55, -.55, .95)], .032)
    tube("frame_tile_cross", "steel", [(-1.55, -.55, -.9), (1.55, -.55, -.9)], .032)
    tube("frame_tile_cross", "steel", [(-1.55, -.55, .9), (1.55, -.10, 0), (-1.55, -.55, -.9)], .022)
    save("bridge")


wanted = sys.argv[1:] or ["bike", "glider", "robot", "bridge"]
for w in wanted:
    {"bike": bike, "glider": glider, "robot": robot, "bridge": bridge}[w]()
