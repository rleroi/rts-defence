"""Enemies and workers. They face +Y, which is -Z (forward) in the game."""

import math

from .kit import model

SKINNY = {"shoulder": 0.8, "belly": 0.8, "arm": 0.85}
BONE = "e8dcc0"


def figure(m, tall, wide, skin, cloth, legs="4a3a2a", boots="3a2a1c", belt="2a1c12", hunch=0.06, shoulder=1.0,
        belly=1.0, arm=1.0, head=1.0, sleeves=None, ears=None, snout=True, eyes="ffd84a", tusks=0.0, brow=True, skirt=True, reach=1.0, grip=0.0):
    """A stocky figure with bent knees, a leaning body and big hands. Returns where things go."""
    leg = tall * 0.33
    hips = leg + tall * 0.02
    neck = tall * 0.76
    chest = (0, hunch, tall * 0.62)
    # Legs: thigh, shin and boot, knees a little forward.
    for side, limb in ((-1, "leg_l"), (1, "leg_r")):
        m.on(limb, (0, hips))
        x = side * wide * 0.27
        m.tube([(x, 0, hips), (x * 1.12, wide * 0.09, leg * 0.52), (x * 1.08, -wide * 0.02, leg * 0.16)],
                [wide * 0.21, wide * 0.16, wide * 0.12], legs, seg=7, mat="cloth")
        m.box((wide * 0.27, wide * 0.46, leg * 0.3), (x * 1.08, wide * 0.07, leg * 0.15), boots, mat="leather", taper=(0.85, 0.7), bevel=wide * 0.05)
        m.cone(wide * 0.17, wide * 0.18, leg * 0.12, (x * 1.08, -wide * 0.02, leg * 0.36), belt, seg=8, mat="leather")
    m.on("body")
    # Body: hips, belly, chest and shoulders as one bent trunk, flattened front to back.
    m.tube([(0, 0, hips * 0.94), (0, hunch * 0.25, tall * 0.44), (0, hunch * 0.75, tall * 0.56), (0, hunch, tall * 0.67), (0, hunch * 1.1, tall * 0.735)],
            [wide * 0.36, wide * 0.42 * belly, wide * 0.45, wide * 0.43 * shoulder, wide * 0.2], cloth, seg=10, mat="cloth", flat=0.78)
    if skirt:
        m.turned([(wide * 0.47, hips - tall * 0.075), (wide * 0.46, hips - tall * 0.06), (wide * 0.38, hips + tall * 0.04)], (0, 0, 0), cloth, seg=10, mat="cloth")
    m.cone(wide * 0.43, wide * 0.43, tall * 0.055, (0, hunch * 0.15, hips + tall * 0.045), belt, seg=10, mat="leather")
    m.box((wide * 0.2, wide * 0.08, tall * 0.065), (0, wide * 0.42 + hunch * 0.15, hips + tall * 0.045), "d9b23c", mat="gold")
    # Arms: upper arm, forearm bent forward, a fist.
    hand = {}
    top = (hunch, tall * 0.68)
    for side, limb in ((-1, "arm_l"), (1, "arm_r")):
        m.on(limb, top)
        x = side * wide * 0.5 * shoulder
        bend = (x * 1.32, hunch - wide * 0.08, tall * (0.68 - 0.17 * reach))
        end = (x * 1.28, hunch + wide * 0.42, tall * (0.68 - 0.235 * reach + grip))
        m.ball(wide * 0.2 * arm, (x, hunch, tall * 0.675), sleeves or skin, mat="cloth" if sleeves else "skin", squash=(1, 1, 0.95))
        m.tube([(x * 1.04, hunch, tall * 0.67), bend], [wide * 0.15 * arm, wide * 0.12 * arm], sleeves or skin, seg=7, mat="cloth" if sleeves else "skin")
        m.tube([bend, end], [wide * 0.125 * arm, wide * 0.105 * arm], skin, seg=7, mat="skin")
        m.cone(wide * 0.14 * arm, wide * 0.14 * arm, wide * 0.14, ((bend[0] + end[0] * 2) / 3, (bend[1] + end[1] * 2) / 3, (bend[2] + end[2] * 2) / 3), belt, seg=7,
                rot=(-1.2, 0, 0), mat="leather")
        m.ball(wide * 0.145 * arm, end, skin, mat="skin", squash=(0.9, 1.1, 1.0), fine=1)
        hand[side] = end
    # Head: skull, jaw, brow, nose, ears.
    size = tall * 0.135 * head
    face = (0, hunch * 1.1 + size * 0.45, neck + size * 0.72)
    m.on("head", (hunch, neck))
    m.ball(size, face, skin, mat="skin", squash=(0.95, 1.0, 1.0))
    m.box((size * 1.3, size * 0.9, size * 0.7), (0, face[1] + size * 0.4, face[2] - size * 0.48), skin, mat="skin", taper=(1.15, 1.1), bevel=size * 0.2)
    if snout:
        m.ball(size * 0.26, (0, face[1] + size * 0.98, face[2] - size * 0.08), skin, mat="skin", squash=(1.0, 1.1, 0.85), fine=1)
    if brow:
        m.box((size * 1.35, size * 0.35, size * 0.28), (0, face[1] + size * 0.82, face[2] + size * 0.32), skin, rot=(0.2, 0, 0), mat="skin")
    for side in (-1, 1):
        m.ball(size * 0.17, (side * size * 0.38, face[1] + size * 0.88, face[2] + size * 0.1), eyes, mat="glow", fine=1, vary=0)
        if ears:
            m.tube([(side * size * 0.85, face[1], face[2] + size * 0.05), (side * size * (0.9 + ears * 0.6), face[1] - size * 0.15, face[2] + size * 0.3),
                    (side * size * (0.95 + ears), face[1] - size * 0.35, face[2] + size * 0.5)], [size * 0.3, size * 0.2, size * 0.04], skin, seg=5, mat="skin", flat=0.45)
        if tusks:
            m.tube([(side * size * 0.42, face[1] + size * 0.85, face[2] - size * 0.42), (side * size * 0.52, face[1] + size * 1.05, face[2] - size * 0.42 + size * tusks)],
                    [size * 0.13, size * 0.04], BONE, seg=5, point=True)
    return {"hand": hand, "face": face, "size": size, "arm": top, "neck": neck, "hips": hips, "hunch": hunch, "tall": tall, "wide": wide}


def pauldrons(m, f, color, radius=0.3, spikes=0, mat="iron"):
    for side, limb in ((-1, "arm_l"), (1, "arm_r")):
        m.on(limb, f["arm"])
        at = (side * f["wide"] * 0.58, f["hunch"], f["tall"] * 0.71)
        r = f["wide"] * radius
        m.turned([(r * 1.12, -r * 0.5), (r * 1.15, -r * 0.38), (r, 0.0), (r * 0.7, r * 0.42), (0, r * 0.62)], at, color, seg=9, rot=(0, side * 0.35, 0), mat=mat)
        for i in range(spikes):
            turn = (i - (spikes - 1) / 2) * 0.7
            m.cone(r * 0.2, 0.0, r * 0.75, (at[0] + side * r * 0.45, at[1] + math.sin(turn) * r * 0.6, at[2] + r * 0.65), BONE, seg=5, rot=(-turn, side * 0.6, 0), bevel=0)


@model("enemy_grunt")
def grunt(m):
    f = figure(m, 0.72, 0.34, "6fa23c", "6a4f2e", legs="4f3d28", ears=1.0, tusks=0.35, hunch=0.07, arm=1.1, head=1.12)
    # A fur collar, one iron shoulder, a nailed club.
    m.on("body")
    for i in range(7):
        a = -0.6 + i * 0.72
        m.ball(0.052, (math.cos(a) * 0.115, 0.055 + math.sin(a) * 0.09, 0.525), "8a6a44", mat="leather", fine=1, squash=(1, 1, 0.8))
    m.tube([(-0.13, 0.13, 0.5), (0.0, 0.195, 0.4), (0.14, 0.13, 0.29)], 0.018, "33231a", seg=5, mat="leather", flat=0.5)
    m.on("arm_l", f["arm"])
    m.turned([(0.1, -0.045), (0.09, 0.0), (0.05, 0.045), (0, 0.06)], (-0.195, 0.07, 0.505), "6d7078", seg=8, rot=(0, -0.4, 0), mat="iron")
    m.cone(0.018, 0, 0.06, (-0.215, 0.07, 0.57), BONE, seg=5, rot=(0, -0.4, 0), bevel=0)
    m.on("arm_r", f["arm"])
    x, y, z = f["hand"][1]
    m.tube([(x, y - 0.05, z - 0.05), (x, y + 0.06, z + 0.09), (x, y + 0.17, z + 0.25)], [0.02, 0.032, 0.062], "7a5430", seg=7, mat="wood")
    m.cone(0.052, 0.052, 0.025, (x, y + 0.105, z + 0.155), "4a4d55", seg=7, rot=(-0.6, 0, 0), mat="iron")
    for i in range(5):
        a = i * math.tau / 5
        m.cone(0.012, 0, 0.05, (x + math.cos(a) * 0.066, y + 0.145 + math.sin(a) * 0.05, z + 0.215 - math.sin(a) * 0.035), "c8ccd4", seg=4,
                rot=(-math.sin(a) * 1.5, math.cos(a) * 1.5, 0), mat="steel", bevel=0)
    m.on("head", (f["hunch"], f["neck"]))
    fx, fy, fz = f["face"]
    m.tube([(0, fy - 0.03, fz + 0.09), (0, fy - 0.09, fz + 0.14), (0, fy - 0.15, fz + 0.11)], [0.035, 0.026, 0.008], "2a1a14", seg=5, mat="leather")


@model("enemy_runner")
def runner(m):
    f = figure(m, 0.56, 0.21, "c9b83e", "7a4a2a", legs="5a4630", ears=1.7, hunch=0.085, head=1.3, arm=0.95, tusks=0.0, eyes="ff7a2a", skirt=False)
    fx, fy, fz = f["face"]
    m.on("head", (f["hunch"], f["neck"]))
    # A red hood with a tail that streams behind.
    m.turned([(0.088, -0.01), (0.084, 0.03), (0.05, 0.075), (0, 0.09)], (0, fy - 0.022, fz + 0.012), "a3341f", seg=9, rot=(0.35, 0, 0), mat="cloth")
    m.on("cape", (fy - 0.06, fz + 0.03))
    m.tube([(0, fy - 0.07, fz + 0.04), (0, fy - 0.15, fz + 0.02), (0, fy - 0.24, fz - 0.05)], [0.045, 0.03, 0.01], "a3341f", seg=6, mat="cloth", flat=0.6)
    for side, limb in ((-1, "arm_l"), (1, "arm_r")):
        # A curved knife in either hand.
        m.on(limb, f["arm"])
        x, y, z = f["hand"][side]
        m.box((0.022, 0.07, 0.022), (x, y, z), "3a2618", mat="leather")
        m.slab([(0.03, -0.012), (0.1, -0.01), (0.17, 0.02), (0.215, 0.07), (0.15, 0.045), (0.09, 0.028), (0.03, 0.024)], 0.012, (x, y, z), "d8dce4", rot=(0, 0, math.pi / 2), mat="steel", sharp=True)
    m.on("body")
    m.tube([(0.09, 0.02, 0.4), (0, 0.13, 0.33), (-0.09, 0.05, 0.24)], 0.014, "2f2118", seg=5, mat="leather", flat=0.5)
    m.box((0.06, 0.05, 0.07), (-0.1, -0.02, 0.21), "5a3d24", mat="leather")


@model("enemy_brute")
def brute(m):
    f = figure(m, 1.02, 0.56, "84499a", "4c3a30", legs="3e3040", ears=0.55, tusks=0.9, hunch=0.14, shoulder=1.25, belly=1.2, arm=1.45, head=0.92, reach=1.25, eyes="ff5a3a")
    m.on("body")
    # Bare chest over a hide wrap, scars of war paint, a chain belt.
    m.ball(0.2, (0.1, 0.23, 0.63), "8f54a6", mat="skin", squash=(1.0, 0.5, 0.75))
    m.ball(0.2, (-0.1, 0.23, 0.63), "8f54a6", mat="skin", squash=(1.0, 0.5, 0.75))
    for i in range(3):
        m.box((0.2 - i * 0.04, 0.012, 0.018), (0, 0.31 - i * 0.004, 0.555 - i * 0.05), "e8dcc0", mat="plain", bevel=0)
    for i in range(9):
        a = i * math.tau / 9
        m.ball(0.036, (math.cos(a) * 0.255, 0.02 + math.sin(a) * 0.23, 0.395), "8a8e98", mat="steel", fine=1, squash=(1, 1, 0.7))
    pauldrons(m, f, "6a6e78", 0.36, spikes=3)
    for side, limb in ((-1, "arm_l"), (1, "arm_r")):
        m.on(limb, f["arm"])
        x, y, z = f["hand"][side]
        # Iron gauntlets to beat walls with.
        m.box((0.2, 0.2, 0.19), (x, y + 0.03, z), "5d6068", mat="iron", bevel=0.035)
        for i in range(3):
            m.cone(0.028, 0, 0.07, (x - 0.06 + i * 0.06, y + 0.155, z + 0.03), "d0d4dc", seg=5, rot=(-math.pi / 2, 0, 0), mat="steel", bevel=0)
        m.cone(0.115, 0.1, 0.06, (x, y - 0.09, z + 0.035), "d9b23c", seg=9, rot=(-1.2, 0, 0), mat="gold")
    m.on("head", (f["hunch"], f["neck"]))
    fx, fy, fz = f["face"]
    for i in range(4):
        m.cone(0.03, 0, 0.12 - i * 0.015, (0, fy + 0.03 - i * 0.055, fz + 0.15 - i * 0.015), "2a1a30", seg=5, rot=(0.25 + i * 0.3, 0, 0), bevel=0, mat="leather")


@model("enemy_sapper")
def sapper(m):
    f = figure(m, 0.76, 0.36, "d08a4e", "5c4a30", legs="4a4038", ears=0.7, hunch=0.09, belly=1.1, head=1.05, eyes="ffe08a", sleeves="8a3f22")
    fx, fy, fz = f["face"]
    m.on("head", (f["hunch"], f["neck"]))
    # Miner's helmet with a lamp, goggles.
    m.turned([(0.145, -0.012), (0.142, 0.004), (0.112, 0.01), (0.106, 0.045), (0.07, 0.092), (0, 0.108)], (0, fy - 0.01, fz + 0.035), "9a7a3a", seg=11, mat="gold")
    m.ball(0.034, (0, fy + 0.1, fz + 0.085), "fff0a0", mat="glow", fine=1)
    m.on("body")
    # Powder keg on the back, fuse and straps.
    m.turned([(0.095, -0.13), (0.118, -0.06), (0.122, 0), (0.118, 0.06), (0.095, 0.13)], (0, -0.17, 0.47), "8c4a22", seg=11, mat="wood")
    for z in (0.39, 0.55):
        m.cone(0.119, 0.119, 0.026, (0, -0.17, z), "4a4d55", seg=11, mat="iron")
    m.tube([(0, -0.17, 0.6), (0.03, -0.16, 0.66), (0.075, -0.18, 0.69)], 0.01, "e8dcc0", seg=5)
    m.ball(0.022, (0.08, -0.18, 0.7), "ff8a2a", mat="glow", fine=1)
    for side in (-1, 1):
        m.tube([(side * 0.1, -0.08, 0.58), (side * 0.12, 0.08, 0.57), (side * 0.1, 0.185, 0.45), (side * 0.12, 0.13, 0.33)], 0.017, "33231a", seg=5, mat="leather", flat=0.5)
    m.on("arm_r", f["arm"])
    x, y, z = f["hand"][1]
    # Pickaxe.
    m.tube([(x, y - 0.09, z - 0.12), (x, y + 0.13, z + 0.3)], 0.02, "8a5f34", seg=6, mat="wood")
    m.tube([(x, y - 0.06, z + 0.36), (x, y + 0.04, z + 0.335), (x, y + 0.13, z + 0.3), (x, y + 0.24, z + 0.22), (x, y + 0.31, z + 0.11)],
            [0.008, 0.026, 0.036, 0.024, 0.006], "c0c5cf", seg=5, mat="steel", flat=0.7)


@model("enemy_raider")
def raider(m):
    f = figure(m, 0.67, 0.29, "b98a62", "8f2418", legs="2e2a2c", ears=None, hunch=0.07, head=1.08, eyes="ffb02a", snout=True, sleeves="2e2a2c")
    fx, fy, fz = f["face"]
    m.on("head", (f["hunch"], f["neck"]))
    # Black hood and a cloth over the face.
    m.turned([(0.112, -0.05), (0.118, 0.0), (0.1, 0.055), (0.05, 0.1), (0, 0.115)], (0, fy - 0.028, fz + 0.01), "26222a", seg=10, rot=(0.25, 0, 0), mat="cloth")
    m.box((0.15, 0.09, 0.075), (0, fy + 0.062, fz - 0.045), "b02a1a", mat="cloth", bevel=0.02)
    m.on("cape", (-0.02, 0.5))
    m.sheet(0.25, 0.3, (0, -0.07, 0.51), "26222a", across=4, down=4, sag=-0.07, wave=0.012, flare=1.3, ragged=0.05)
    m.on("arm_r", f["arm"])
    x, y, z = f["hand"][1]
    # A burning torch in one hand, a hooked blade in the other.
    m.tube([(x, y - 0.03, z - 0.09), (x, y + 0.05, z + 0.2)], [0.016, 0.022], "6b4a25", seg=6, mat="wood")
    m.cone(0.035, 0.045, 0.06, (x, y + 0.058, z + 0.23), "2a1c12", seg=7, rot=(-0.27, 0, 0), mat="leather")
    m.turned([(0, 0), (0.05, 0.05), (0.036, 0.12), (0, 0.21)], (x, y + 0.065, z + 0.23), "ff6a14", seg=7, mat="glow", vary=0)
    m.turned([(0, 0), (0.03, 0.04), (0.02, 0.09), (0, 0.14)], (x + 0.01, y + 0.085, z + 0.235), "ffd23a", seg=6, mat="glow", vary=0)
    m.on("arm_l", f["arm"])
    x, y, z = f["hand"][-1]
    m.slab([(0.0, -0.014), (0.18, -0.02), (0.25, 0.03), (0.27, 0.09), (0.21, 0.055), (0.15, 0.03), (0, 0.022)], 0.013, (x, y, z), "c8ccd4", rot=(0, 0, math.pi / 2), mat="steel", sharp=True)
    m.box((0.05, 0.025, 0.06), (x, y + 0.02, z), "d9b23c", mat="gold")


@model("enemy_shieldbearer")
def shieldbearer(m):
    f = figure(m, 0.82, 0.4, "7d8f5a", "5a6272", legs="4a4e5a", boots="3a3d45", ears=None, hunch=0.05, shoulder=1.1, head=0.95, sleeves="6a7080", eyes="8fd0ff", tusks=0.4)
    m.on("body")
    # Breastplate with a ridge, plate skirt.
    m.box((0.32, 0.12, 0.25), (0, 0.13, 0.52), "8a93a6", mat="iron", taper=(1.12, 0.9), bevel=0.04)
    m.box((0.03, 0.03, 0.22), (0, 0.195, 0.52), "b8bfcc", mat="steel")
    for i in range(5):
        m.box((0.085, 0.03, 0.12), (-0.16 + i * 0.08, 0.175 - abs(i - 2) * 0.025, 0.27), "7a8294", rot=(0.15, 0, (2 - i) * -0.25), mat="iron")
    pauldrons(m, f, "8a93a6", 0.32)
    fx, fy, fz = f["face"]
    m.on("head", (f["hunch"], f["neck"]))
    # Great helm with a slit and a crest.
    m.turned([(0.115, -0.09), (0.122, 0.0), (0.114, 0.07), (0.07, 0.125), (0, 0.145)], (0, fy + 0.005, fz - 0.005), "959eb0", seg=11, mat="iron")
    m.box((0.15, 0.04, 0.022), (0, fy + 0.11, fz + 0.012), "15171c", bevel=0.004)
    m.box((0.024, 0.035, 0.13), (0, fy + 0.118, fz - 0.03), "c8ccd4", mat="steel")
    for i in range(5):
        a = 0.5 - i * 0.45
        m.box((0.028, 0.07, 0.1), (0, fy + math.sin(a) * 0.12, fz + 0.06 + math.cos(a) * 0.12), "2f5fa8", rot=(-a, 0, 0), mat="cloth")
    m.on("arm_l", f["arm"])
    x, y, z = f["hand"][-1]
    # Tower shield carried in front: planks, iron rim, boss.
    middle = (x * 0.42, y + 0.09, z - 0.02)
    outline = [(-0.2, 0.24), (0, 0.29), (0.2, 0.24), (0.215, -0.08), (0.12, -0.24), (0, -0.3), (-0.12, -0.24), (-0.215, -0.08)]
    m.slab([(a * 1.1, b * 1.08) for a, b in outline], 0.035, (middle[0], middle[1], middle[2]), "5d626e", mat="iron", bend=-1.0)
    m.slab(outline, 0.035, (middle[0], middle[1] + 0.018, middle[2]), "2f5fa8", mat="wood", bend=-1.0, bevel=0.006)
    m.box((0.05, 0.03, 0.5), (middle[0], middle[1] + 0.04, middle[2]), "b8bfcc", mat="steel")
    m.box((0.36, 0.03, 0.045), (middle[0], middle[1] + 0.03, middle[2] + 0.06), "b8bfcc", mat="steel")
    m.turned([(0.075, 0), (0.06, 0.035), (0, 0.06)], (middle[0], middle[1] + 0.045, middle[2] + 0.06), "e0b84a", seg=10, rot=(-math.pi / 2, 0, 0), mat="gold")
    m.on("arm_r", f["arm"])
    x, y, z = f["hand"][1]
    m.tube([(x, y - 0.25, z - 0.04), (x, y + 0.36, z + 0.05)], 0.016, "7a5430", seg=6, mat="wood")
    m.cone(0.04, 0, 0.14, (x, y + 0.42, z + 0.06), "d8dce4", seg=4, rot=(-math.pi / 2 + 0.15, 0, 0), mat="steel", bevel=0)


@model("enemy_shaman")
def shaman(m):
    f = figure(m, 0.8, 0.31, "3fae86", "1f5a4c", legs="1f3a34", ears=1.3, hunch=0.1, head=1.12, eyes="b8ffe0", skirt=False, sleeves="246a58")
    m.on("body")
    # Long robe with a pale hem, bone necklace.
    m.turned([(0.19, 0.05), (0.2, 0.07), (0.165, 0.25), (0.125, 0.4)], (0, 0.01, 0), "246a58", seg=12, mat="cloth")
    m.cone(0.203, 0.2, 0.03, (0, 0.01, 0.075), "d9c88a", seg=12, mat="cloth")
    m.box((0.1, 0.02, 0.32), (0, 0.17, 0.24), "d9c88a", rot=(0.2, 0, 0), mat="cloth", bevel=0.004)
    for i in range(7):
        a = 0.35 + i * 0.4
        m.cone(0.016, 0.004, 0.055, (math.cos(a) * 0.115, 0.1 + math.sin(a) * 0.09, 0.5 - math.sin(a) * 0.03), BONE, seg=5, rot=(math.pi, 0, 0), bevel=0)
    fx, fy, fz = f["face"]
    m.on("head", (f["hunch"], f["neck"]))
    # Antlered skull for a hat, feathers.
    m.ball(0.105, (0, fy - 0.01, fz + 0.075), BONE, squash=(0.95, 1.15, 0.7))
    m.box((0.08, 0.1, 0.045), (0, fy + 0.12, fz + 0.075), BONE, taper=(0.8, 0.8))
    for side in (-1, 1):
        m.tube([(side * 0.06, fy - 0.03, fz + 0.12), (side * 0.13, fy - 0.06, fz + 0.2), (side * 0.15, fy - 0.03, fz + 0.3)], [0.022, 0.017, 0.006], "d8c8a0", seg=5, point=True)
        m.tube([(side * 0.13, fy - 0.06, fz + 0.2), (side * 0.2, fy - 0.04, fz + 0.25)], [0.014, 0.005], "d8c8a0", seg=5, point=True)
        m.slab([(-0.018, 0), (0.018, 0), (0.024, 0.09), (0, 0.17), (-0.024, 0.09)], 0.008, (side * 0.045, fy - 0.11, fz + 0.08), "c8483a" if side < 0 else "e0b84a", rot=(0.7, side * 0.35, 0), mat="cloth")
    m.on("arm_r", f["arm"])
    x, y, z = f["hand"][1]
    # A gnarled staff that cradles a glowing stone.
    m.tube([(x, y, z - 0.36), (x + 0.015, y, z - 0.1), (x - 0.01, y, z + 0.15), (x, y + 0.01, z + 0.34)], [0.016, 0.02, 0.02, 0.026], "6b4a2a", seg=6, mat="bark")
    for i in range(3):
        a = i * math.tau / 3
        m.tube([(x, y + 0.01, z + 0.33), (x + math.cos(a) * 0.065, y + 0.01 + math.sin(a) * 0.065, z + 0.4), (x + math.cos(a) * 0.035, y + 0.01 + math.sin(a) * 0.035, z + 0.5)],
                [0.018, 0.014, 0.005], "6b4a2a", seg=5, mat="bark", point=True)
    m.rock(0.05, (x, y + 0.01, z + 0.42), "7dffd0", mat="glow", squash=(0.85, 0.85, 1.25), vary=0)


@model("enemy_warlord")
def warlord(m):
    f = figure(m, 1.55, 0.74, "a02a2e", "2c2430", legs="241e26", boots="2e3036", ears=None, tusks=1.0, hunch=0.12, shoulder=1.2, arm=1.25, head=0.95, reach=1.1, eyes="ffd23a", belt="4a1018")
    m.on("body")
    # Dark plate edged with gold, a skull on the belt.
    m.box((0.62, 0.24, 0.44), (0, 0.22, 0.98), "5c606c", mat="iron", taper=(1.15, 0.9), bevel=0.06)
    for side in (-1, 1):
        m.box((0.04, 0.03, 0.42), (side * 0.13, 0.35, 0.98), "d9a83c", rot=(0, side * 0.35, 0), mat="gold")
    m.box((0.5, 0.05, 0.05), (0, 0.33, 0.8), "d9a83c", mat="gold")
    m.ball(0.085, (0, 0.38, 0.62), BONE, squash=(0.9, 0.8, 1.0))
    m.box((0.08, 0.05, 0.06), (0, 0.42, 0.55), BONE)
    for side in (-1, 1):
        m.ball(0.022, (side * 0.032, 0.445, 0.63), "15100c", fine=1)
    for i in range(6):
        a = -1.1 + i * 0.44
        m.box((0.15, 0.04, 0.26), (math.sin(a) * 0.35, math.cos(a) * 0.31, 0.47), "4a4d58" if i % 2 else "5c1820", rot=(0.12, 0, -a), mat="iron" if i % 2 else "leather", bevel=0.014)
    pauldrons(m, f, "5c606c", 0.37, spikes=3)
    m.on("cape", (-0.1, 1.15))
    m.sheet(0.72, 1.02, (0, -0.2, 1.17), "8c1420", across=7, down=7, sag=-0.2, wave=0.035, flare=1.35, thick=0.02, ragged=0.12)
    m.tube([(-0.36, -0.12, 1.19), (0, -0.24, 1.23), (0.36, -0.12, 1.19)], [0.07, 0.09, 0.07], "5a4636", seg=7, mat="leather")
    fx, fy, fz = f["face"]
    m.on("head", (f["hunch"], f["neck"]))
    # Crowned helmet with great horns.
    m.turned([(0.215, -0.02), (0.22, 0.03), (0.19, 0.12), (0.11, 0.2), (0, 0.23)], (0, fy - 0.02, fz + 0.04), "5c606c", seg=12, mat="iron")
    m.cone(0.228, 0.224, 0.05, (0, fy - 0.02, fz + 0.055), "e0b040", seg=12, mat="gold")
    for i in range(5):
        a = math.pi / 2 + (i - 2) * 0.42
        m.cone(0.03, 0, 0.12, (math.cos(a) * 0.21, fy - 0.02 + math.sin(a) * 0.21, fz + 0.13), "e0b040", seg=4, mat="gold", bevel=0)
    m.box((0.04, 0.05, 0.17), (0, fy + 0.2, fz + 0.0), "5c606c", mat="iron")
    for side in (-1, 1):
        m.tube([(side * 0.18, fy - 0.03, fz + 0.12), (side * 0.36, fy - 0.03, fz + 0.16), (side * 0.47, fy + 0.02, fz + 0.31), (side * 0.43, fy + 0.08, fz + 0.48)],
                [0.075, 0.062, 0.042, 0.01], BONE, seg=8, point=True)
        m.cone(0.08, 0.075, 0.04, (side * 0.23, fy - 0.03, fz + 0.13), "e0b040", seg=8, rot=(0, side * 1.35, 0), mat="gold")
    m.on("arm_r", f["arm"])
    x, y, z = f["hand"][1]
    # A great double axe with a glowing edge.
    m.tube([(x, y - 0.22, z - 0.3), (x, y + 0.34, z + 0.62)], 0.032, "3a2618", seg=7, mat="wood")
    head = (x, y + 0.29, z + 0.54)
    for side in (-1, 1):
        m.slab([(0.0, -0.07), (0.12, -0.12), (0.26, -0.22), (0.31, 0.0), (0.26, 0.22), (0.12, 0.12), (0.0, 0.07)], 0.045, head, "aab0bc", rot=(-0.55, 0, math.pi / 2 if side > 0 else -math.pi / 2), mat="steel", sharp=True)
    m.cone(0.06, 0.06, 0.16, head, "e0b040", seg=8, rot=(-0.55, 0, 0), mat="gold")
    m.cone(0.035, 0, 0.16, (x, y + 0.4, z + 0.72), "d8dce4", seg=5, rot=(-0.55, 0, 0), mat="steel", bevel=0)


@model("enemy_flyer")
def flyer(m):
    # A wyvern-like bat: long neck, ribbed wings, a tail with a barb.
    m.on("body")
    m.tube([(0, -0.24, 0.22), (0, -0.1, 0.24), (0, 0.08, 0.26), (0, 0.2, 0.3)], [0.05, 0.11, 0.125, 0.07], "3f8fb4", seg=9, mat="skin", flat=0.85)
    m.tube([(0, -0.1, 0.175), (0, 0.08, 0.18), (0, 0.18, 0.24)], [0.07, 0.085, 0.05], "bfe6ee", seg=8, mat="skin", flat=0.6)
    for i in range(6):
        m.cone(0.02, 0, 0.07, (0, 0.14 - i * 0.075, 0.385 - abs(i - 2) * 0.014), "1f4a66", seg=4, rot=(0.5, 0, 0), bevel=0)
    for side in (-1, 1):
        m.tube([(side * 0.06, -0.06, 0.17), (side * 0.08, -0.1, 0.1), (side * 0.08, -0.03, 0.07)], [0.028, 0.018, 0.01], "2f6f90", seg=5, mat="skin")
    m.on("head", (0.2, 0.3))
    m.ball(0.078, (0, 0.28, 0.35), "4a9fc4", mat="skin", squash=(0.95, 1.2, 0.9))
    m.box((0.07, 0.14, 0.05), (0, 0.39, 0.33), "4a9fc4", mat="skin", taper=(0.8, 0.9), bevel=0.014)
    for side in (-1, 1):
        m.ball(0.018, (side * 0.055, 0.335, 0.375), "ffd23a", mat="glow", fine=1)
        m.tube([(side * 0.045, 0.24, 0.4), (side * 0.075, 0.17, 0.46), (side * 0.08, 0.09, 0.48)], [0.022, 0.014, 0.004], BONE, seg=5, point=True)
    m.on("tail", (0, -0.2))
    m.tube([(0, -0.22, 0.22), (0, -0.36, 0.21), (0, -0.52, 0.25)], [0.048, 0.028, 0.012], "3f8fb4", seg=6, mat="skin")
    m.slab([(-0.055, 0), (0, 0.05), (0.055, 0), (0, 0.15)], 0.014, (0, -0.51, 0.25), "1f4a66", rot=(math.pi / 2 + 0.2, 0, 0), mat="skin")
    for side, limb in ((-1, "wing_l"), (1, "wing_r")):
        m.on(limb, (side * 0.07, 0.3))
        s = side
        # Skin of the wing between its fingers, then the bones on top.
        outline = [(0.05 * s, 0.13), (0.3 * s, 0.2), (0.6 * s, 0.1), (0.82 * s, -0.1), (0.62 * s, -0.08), (0.52 * s, -0.22), (0.38 * s, -0.12), (0.24 * s, -0.24), (0.05 * s, -0.12)]
        m.slab(outline if s > 0 else list(reversed(outline)), 0.014, (0, 0, 0.31), "66b8d6", rot=(-math.pi / 2, 0, 0), mat="skin", bevel=0.003)
        for (x, y) in ((0.82, 0.1), (0.52, 0.22), (0.24, 0.24)):
            m.tube([(s * 0.3, 0.2, 0.32), (s * (0.3 + x) / 2, (0.2 - y) / 2 + 0.03, 0.332), (s * x, -y, 0.315)], [0.016, 0.012, 0.004], "2f6f90", seg=5, mat="skin")
        m.tube([(s * 0.05, 0.1, 0.31), (s * 0.3, 0.2, 0.325)], [0.03, 0.02], "2f6f90", seg=6, mat="skin")
        m.cone(0.014, 0, 0.06, (s * 0.31, 0.235, 0.33), BONE, seg=4, rot=(-math.pi / 2, 0, 0), bevel=0)


def insect_leg(m, side, y, set_name, reach, tall, thick, color, forward):
    root = (side * reach * 0.28, y, tall * 0.55)
    m.on(set_name, (root[0], root[1]))
    knee = (side * reach * 0.68, y + forward * reach * 0.25, tall * 1.25)
    foot = (side * reach, y + forward * reach * 0.5, 0.0)
    m.tube([root, knee], [thick, thick * 0.8], color, seg=5, mat="skin")
    m.tube([knee, foot], [thick * 0.8, thick * 0.25], color, seg=5, mat="skin", point=True)


@model("enemy_scuttler")
def scuttler(m):
    m.on("body")
    # Beetle: split shell with a ridge, a small head with pincers.
    for side in (-1, 1):
        m.ball(0.105, (side * 0.022, -0.045, 0.095), "a8b84a", squash=(0.85, 1.25, 0.72), rot=(0, 0, side * 0.08), mat="wet")
    m.ball(0.075, (0, 0.07, 0.09), "6c7a2c", squash=(1.1, 0.8, 0.75), mat="wet")
    for i in range(3):
        m.ball(0.016, (0.05 * (-1 if i % 2 else 1), -0.02 - i * 0.045, 0.165 - i * 0.006), "e0d86a", mat="glow", fine=1)
    m.ball(0.048, (0, 0.135, 0.075), "4a5420", mat="skin")
    for side in (-1, 1):
        m.tube([(side * 0.025, 0.165, 0.07), (side * 0.055, 0.21, 0.07), (side * 0.018, 0.25, 0.065)], [0.016, 0.012, 0.004], "2a2c14", seg=5, mat="wet", point=True)
        m.tube([(side * 0.02, 0.16, 0.11), (side * 0.06, 0.22, 0.16)], [0.006, 0.004], "2a2c14", seg=4)
        m.ball(0.013, (side * 0.03, 0.17, 0.095), "ff5a2a", mat="glow", fine=1)
        for i in range(3):
            insect_leg(m, side, 0.06 - i * 0.07, "legs_a" if (i + (side > 0)) % 2 else "legs_b", 0.21, 0.09, 0.014, "4a5420", 1 - i)


@model("enemy_brood_mother")
def brood_mother(m):
    m.on("belly", (-0.24, 0.36))
    # Swollen, veined belly with egg sacs that show through.
    m.ball(0.36, (0, -0.24, 0.38), "7c8a34", squash=(1.0, 1.15, 0.86), mat="wet", fine=3)
    for i in range(6):
        m.tube([(0.3 * math.cos(a), -0.24 + (i - 2.5) * 0.12, 0.38 + 0.31 * math.sin(a)) for a in (0.3, 0.9, 1.57, 2.24, 2.84)], 0.02, "55631f", seg=5, mat="skin")
    for (x, y, z, r) in ((0.18, -0.3, 0.6, 0.1), (-0.17, -0.14, 0.62, 0.11), (0.02, -0.48, 0.58, 0.1), (0.24, -0.08, 0.5, 0.08), (-0.25, -0.38, 0.52, 0.085), (0.04, -0.2, 0.69, 0.085)):
        m.ball(r, (x, y, z), "d8e070", mat="glow", fine=2, vary=0.15)
    m.on("body")
    m.ball(0.2, (0, 0.16, 0.34), "4f5c22", squash=(1.1, 1.0, 0.85), mat="wet")
    for i in range(4):
        m.cone(0.035, 0, 0.12, ((-0.09, -0.03, 0.03, 0.09)[i], 0.12, 0.52), BONE, seg=5, rot=(0.5, (i - 1.5) * 0.35, 0), bevel=0)
    m.on("head", (0.3, 0.3))
    m.ball(0.125, (0, 0.37, 0.29), "3f4a16", squash=(1.15, 0.95, 0.85), mat="wet")
    for side in (-1, 1):
        for (x, z, r) in ((0.045, 0.345, 0.026), (0.09, 0.32, 0.019), (0.03, 0.385, 0.016)):
            m.ball(r, (side * x, 0.46 - x * 0.35, z), "ff4a2a", mat="glow", fine=1)
        m.tube([(side * 0.06, 0.46, 0.23), (side * 0.14, 0.58, 0.19), (side * 0.045, 0.66, 0.14)], [0.036, 0.028, 0.006], "1f2210", seg=6, mat="wet", point=True)
        for i in range(4):
            insect_leg(m, side, 0.24 - i * 0.13, "legs_a" if (i + (side > 0)) % 2 else "legs_b", 0.66, 0.34, 0.036, "3f4a16", 1.2 - i * 0.8)


@model("enemy_ram")
def ram(m):
    m.on("body")
    # Timber frame on four wheels under a hide roof studded with iron.
    for side in (-1, 1):
        m.beam((side * 0.27, -0.46, 0.2), (side * 0.27, 0.46, 0.2), 0.08, "6b4a2c")
        for y in (-0.36, 0.36):
            m.beam((side * 0.27, y, 0.2), (side * 0.2, y, 0.66), 0.06, "5a3d24")
        m.beam((side * 0.2, -0.46, 0.64), (side * 0.2, 0.46, 0.64), 0.055, "5a3d24")
    for y in (-0.4, 0, 0.4):
        m.beam((-0.3, y, 0.2), (0.3, y, 0.2), 0.07, "5a3d24")
    m.beam((0, -0.5, 0.88), (0, 0.5, 0.88), 0.06, "5a3d24")
    for side in (-1, 1):
        for i in range(5):
            m.box((0.44, 0.22, 0.032), (side * 0.185, -0.42 + i * 0.21, 0.72 + (i % 2) * 0.008), ("7a4a2c", "6a3f26", "85552f")[i % 3], rot=(0, side * 0.74, 0), mat="leather", bevel=0.01, vary=0.15)
            m.rivet((side * 0.13, -0.42 + i * 0.21, 0.815), 0.02)
            m.rivet((side * 0.29, -0.42 + i * 0.21, 0.665), 0.02)
    for y in (-0.53, 0.53):
        m.cone(0.03, 0, 0.16, (0, y, 0.95), BONE, seg=5, rot=(-0.5 if y > 0 else 0.5, 0, 0), bevel=0)
    for side in (-1, 1):
        for y in (-0.31, 0.31):
            m.on("wheel", (y, 0.155))
            turn = (0, math.pi / 2, 0)
            m.cone(0.155, 0.155, 0.055, (side * 0.35, y, 0.155), "5a3d24", seg=14, rot=turn, mat="wood")
            m.turned([(0.158, -0.02), (0.166, -0.02), (0.166, 0.02), (0.158, 0.02)], (side * 0.35, y, 0.155), "4a4d55", seg=14, rot=turn, mat="iron")
            for k in range(3):
                a = k * math.pi / 3
                m.box((0.012, 0.27, 0.032), (side * 0.384, y, 0.155), "a3713a", rot=(a, 0, 0), mat="wood")
            m.cone(0.045, 0.035, 0.04, (side * 0.395, y, 0.155), "8a8e98", seg=8, rot=turn, mat="steel")
    m.on("ram")
    m.tube([(0, -0.42, 0.42), (0, 0.48, 0.42)], 0.1, "8a5a2e", seg=9, mat="bark_y")
    for y in (-0.25, 0.1, 0.38):
        m.cone(0.108, 0.108, 0.045, (0, y, 0.42), "4a4d55", seg=10, rot=(math.pi / 2, 0, 0), mat="iron")
    # An iron ram's head with curled horns.
    m.box((0.2, 0.24, 0.2), (0, 0.6, 0.42), "6d7078", mat="iron", taper=(0.9, 0.95), bevel=0.04)
    m.box((0.13, 0.14, 0.13), (0, 0.74, 0.39), "8a8e98", mat="iron", bevel=0.03)
    for side in (-1, 1):
        m.tube([(side * 0.08, 0.56, 0.52), (side * 0.17, 0.5, 0.53), (side * 0.2, 0.53, 0.42), (side * 0.18, 0.64, 0.36), (side * 0.17, 0.7, 0.42)], [0.045, 0.042, 0.036, 0.026, 0.008], "d9b23c", seg=7, mat="gold")
        m.ball(0.02, (side * 0.075, 0.71, 0.47), "ff5a2a", mat="glow", fine=1)


@model("worker")
def worker(m):
    f = figure(m, 0.6, 0.27, "e0b088", "3a72c4", legs="6a5236", boots="4a3220", ears=None, hunch=0.03, head=1.18, eyes="2a1c14", brow=False, sleeves="e8e0cc")
    m.on("body")
    # Leather apron over the tunic.
    m.box((0.15, 0.02, 0.22), (0, 0.125, 0.29), "8a5f38", rot=(0.06, 0, 0), mat="leather", bevel=0.005)
    m.on("head", (f["hunch"], f["neck"]))
    fx, fy, fz = f["face"]
    # Straw hat, brown beard.
    m.turned([(0.165, -0.004), (0.17, 0.008), (0.095, 0.022), (0.088, 0.065), (0.05, 0.09), (0, 0.092)], (0, fy - 0.01, fz + 0.045), "e0c060", seg=12, mat="thatch")
    m.cone(0.095, 0.092, 0.02, (0, fy - 0.01, fz + 0.078), "a03a2a", seg=12, mat="cloth")
    m.ball(0.06, (0, fy + 0.055, fz - 0.045), "7a4a2a", squash=(1.05, 0.75, 0.85), mat="leather", fine=1)
    m.on("arm_r", f["arm"])
    x, y, z = f["hand"][1]
    m.tube([(x, y - 0.05, z - 0.09), (x, y + 0.08, z + 0.2)], 0.013, "a3713a", seg=5, mat="wood")
    m.slab([(-0.01, -0.035), (0.06, -0.055), (0.08, 0.0), (0.06, 0.055), (-0.01, 0.03)], 0.022, (x, y + 0.07, z + 0.18), "d0d4dc", rot=(-0.4, 0, math.pi / 2), mat="steel", sharp=True)
