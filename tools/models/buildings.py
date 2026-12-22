"""Economy buildings (two cells by two, about 1.9 across) and the Keep (three by three). -Y is the front."""

import math

from .defences import CORNERS, CUT, GREY, GREY_DARK, GREY_LIGHT, IRON, SIDES, STEEL, WOOD, WOOD_DARK, WOOD_LIGHT
from .kit import model, moving

PLASTER = "dccaa2"
TILE = "a84a30"
THATCH = "d2ab52"
SOIL = "6a5538"
PALE, PALE_SHADE, PALE_LIGHT = "b5b1a4", "918d82", "ccc8ba"
ORE, ORE_LIGHT, SLAG = "b8501f", "e07a38", "3d322e"
WINDOW = "ffc866"


def yard(m, color=SOIL, half=0.95):
    """Trodden ground under a building, with a ragged edge."""
    outline = []
    for i in range(20):
        a = i * math.tau / 20
        square = 1.0 / max(abs(math.cos(a)), abs(math.sin(a)))
        r = half * min(square, 1.18) * m.random.uniform(0.95, 1.0)
        outline.append((math.cos(a) * r, math.sin(a) * r))
    m.slab(outline, 0.035, (0, 0, 0.014), color, rot=(math.pi / 2, 0, 0), bevel=0.01, mat="plaster")


def window(m, at, way, size=(0.16, 0.2), lit=True):
    x, y, z = at
    wide = way[1] != 0
    def put(w, h, deep, color, mat, dx=0, dz=0, out=0.0):
        m.box((w, deep, h) if wide else (deep, w, h), (x + (dx if wide else way[0] * out), y + (dx if not wide else way[1] * out), z + dz), color, mat=mat, bevel=0.004)
    put(size[0] + 0.05, size[1] + 0.05, 0.04, WOOD_DARK, "wood")
    put(size[0], size[1], 0.05, WINDOW if lit else "20303e", "glow" if lit else "wet")
    put(0.016, size[1], 0.06, WOOD_DARK, "wood")
    put(size[0], 0.016, 0.06, WOOD_DARK, "wood")
    put(size[0] + 0.1, 0.03, 0.09, WOOD, "wood", dz=-size[1] / 2 - 0.03)


def door(m, at, width=0.22, tall=0.36, way=(0, -1)):
    x, y, z = at
    turn = 0 if way[1] else math.pi / 2
    w = width / 2
    m.slab([(-w - 0.04, 0), (w + 0.04, 0), (w + 0.04, tall), (0, tall + 0.09), (-w - 0.04, tall)], 0.05, (x, y, z), GREY_LIGHT, rot=(0, 0, turn), mat="stone", bevel=0.01)
    m.slab([(-w, 0), (w, 0), (w, tall - 0.02), (0, tall + 0.05), (-w, tall - 0.02)], 0.07, (x, y, z), "5e3a20", rot=(0, 0, turn), mat="wood", bevel=0.006)
    for h in (0.09, tall - 0.08):
        m.box((width, 0.08, 0.025) if way[1] else (0.08, width, 0.025), (x, y, z + h), IRON, mat="iron", bevel=0.004)
    m.ball(0.014, (x + (w * 0.6 if way[1] else way[0] * 0.05), y + (way[1] * 0.045 if way[1] else w * 0.6), z + tall * 0.45), "d9b23c", mat="gold", fine=1)


def barrel(m, at, tall=0.2, radius=0.075, color=WOOD, lid=None):
    x, y, z = at
    m.turned([(radius * 0.82, 0), (radius, tall * 0.3), (radius * 1.03, tall * 0.5), (radius, tall * 0.7), (radius * 0.82, tall), (radius * 0.72, tall * 0.97)], (x, y, z), color, seg=10, mat="wood")
    for h in (0.22, 0.78):
        m.cone(radius * 1.0, radius * 1.0, tall * 0.08, (x, y, z + tall * h), IRON, seg=10, mat="iron", bevel=0)
    if lid:
        m.cone(radius * 0.72, radius * 0.72, 0.012, (x, y, z + tall * 0.98), lid, seg=10, bevel=0)


def crate(m, at, side=0.2, turn=0.0, color=WOOD_LIGHT):
    x, y, z = at
    m.box((side * 0.9, side * 0.9, side * 0.9), (x, y, z + side / 2), color, rot=(0, 0, turn), mat="wood", bevel=0.004)
    m.at((x, y, z), rot=(0, 0, turn))
    for (sx, sy) in CORNERS:
        m.box((side * 0.16, side * 0.16, side), (sx * side * 0.43, sy * side * 0.43, side / 2), WOOD_DARK, mat="wood", bevel=0.005)
    for (sx, sy) in SIDES:
        for h in (0.08, 0.92):
            m.box((side * 0.8 if sy else side * 0.12, side * 0.12 if sy else side * 0.8, side * 0.15), (sx * side * 0.45, sy * side * 0.45, side * h), WOOD_DARK, mat="wood", bevel=0.004)
    m.at()


def sack(m, at, size=0.1, color="c4a878"):
    x, y, z = at
    m.ball(size, (x, y, z + size * 0.75), color, squash=(1.0, 0.9, 0.85), mat="cloth")
    m.cone(size * 0.22, size * 0.4, size * 0.4, (x, y, z + size * 1.65), color, seg=7, mat="cloth", bevel=0)


def fence(m, points, tall=0.24):
    for (a, b) in zip(points, points[1:]):
        long = math.hypot(b[0] - a[0], b[1] - a[1])
        count = max(int(round(long / 0.3)), 1)
        for i in range(count + 1):
            t = i / count
            m.box((0.05, 0.05, tall + 0.03 * (i % 2)), (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, tall / 2), WOOD_DARK, mat="wood", bevel=0.008, vary=0.12)
        for z in (tall * 0.45, tall * 0.85):
            m.beam((a[0], a[1], z), (b[0], b[1], z + m.random.uniform(-0.012, 0.012)), 0.028, WOOD)


def shrub(m, at, r=0.07, flower=None):
    m.on("plant")
    m.clump(r, at, "56823a", fine=1)
    if flower:
        for i in range(4):
            a = i * 1.9
            m.ball(r * 0.18, (at[0] + math.cos(a) * r * 0.6, at[1] + math.sin(a) * r * 0.6, at[2] + r * 0.7), flower, fine=1)
    m.on("body")


# ---- Woodcutter: a log hut, stacked trunks, a sawhorse, a chopping block. ----

@model("woodcutter")
def woodcutter(m):
    yard(m)
    x0, x1, y0, y1 = -0.9, 0.12, -0.05, 0.82
    m.box((1.0, 0.86, 0.08), (-0.39, 0.385, 0.05), GREY_DARK, mat="stone")
    for i in range(5):
        z = 0.13 + i * 0.105
        for y in (y0, y1):
            m.log((x0 - 0.07, y, z), (x1 + 0.07, y, z), 0.058, "8a5f38" if i % 2 else "7a5230", seg=7)
        for x in (x0, x1):
            m.log((x, y0 - 0.07, z + 0.05), (x, y1 + 0.07, z + 0.05), 0.058, "7a5230" if i % 2 else "8a5f38", seg=7)
    m.gable(1.02, 0.98, 0.42, (-0.39, 0.385, 0.66), "7c8a4a", over=0.09, rows=4, mat="thatch", ends="8a5f38")
    door(m, (-0.52, -0.105, 0.09), 0.2, 0.34)
    window(m, (-0.1, -0.1, 0.38), (0, -1), (0.15, 0.14))
    m.box((0.16, 0.16, 0.62), (-0.72, 0.6, 0.98), GREY, mat="stone", bevel=0.015)
    m.box((0.2, 0.2, 0.05), (-0.72, 0.6, 1.3), GREY_LIGHT, mat="stone")
    m.smoke((-0.72, 0.6, 1.36))
    # Trunks stacked between stakes.
    for (y, z) in ((-0.8, 0.12), (-0.62, 0.12), (-0.44, 0.12), (-0.71, 0.275), (-0.53, 0.275), (-0.62, 0.43)):
        shift = m.random.uniform(-0.03, 0.03)
        m.log((-0.02 + shift, y, z), (0.86 + shift, y, z), 0.088, "6d4c30", seg=9)
    for x in (0.12, 0.7):
        for y in (-0.93, -0.32):
            m.box((0.05, 0.05, 0.42), (x, y, 0.22), WOOD_DARK, mat="wood")
    # Sawhorse, trunk and saw.
    for x in (0.4, 0.8):
        for s in (-1, 1):
            m.beam((x, 0.3 + s * 0.13, 0.02), (x, 0.3 - s * 0.05, 0.36), 0.045, WOOD_DARK)
    m.log((0.25, 0.3, 0.36), (0.92, 0.3, 0.36), 0.07, "7a5230")
    m.slab([(-0.12, 0), (0.2, 0.02), (0.2, 0.1), (-0.12, 0.07)], 0.008, (0.6, 0.3, 0.4), STEEL, rot=(0, -0.5, math.pi / 2), mat="steel", bevel=0)
    # Chopping block, axe, split wood.
    m.cone(0.13, 0.12, 0.17, (0.62, 0.74, 0.1), "6d4c30", seg=10, mat="bark")
    m.cone(0.108, 0.108, 0.01, (0.62, 0.74, 0.19), CUT, seg=10, bevel=0)
    m.beam((0.62, 0.72, 0.21), (0.72, 0.8, 0.5), 0.026, WOOD_LIGHT)
    m.slab([(-0.02, -0.04), (0.07, -0.06), (0.07, 0.06), (-0.02, 0.03)], 0.02, (0.62, 0.74, 0.22), STEEL, rot=(0, 1.2, 0.7), mat="steel", sharp=True)
    for i in range(6):
        m.box((0.13, 0.05, 0.045), (0.36 + m.random.uniform(-0.1, 0.1), 0.72 + m.random.uniform(-0.12, 0.12), 0.05), CUT, rot=(0, 0, m.random.uniform(0, 3)), mat="wood")
    m.cone(0.11, 0.09, 0.09, (-0.74, -0.62, 0.06), "6d4c30", seg=9, mat="bark")
    m.cone(0.08, 0.08, 0.01, (-0.74, -0.62, 0.108), CUT, seg=9, bevel=0)
    shrub(m, (-0.42, -0.72, 0.06))


# ---- Quarry: a stepped pit cut into pale stone with a timber crane. ----

def quarry_base(m):
    m.box((1.9, 1.9, 0.08), (0, 0, 0.04), PALE_SHADE, mat="stone", bevel=0.03)
    for (x, y, w, d) in ((-0.15, 0.8, 1.5, 0.24), (-0.15, -0.5, 1.4, 0.2), (-0.85, 0.15, 0.24, 1.5), (0.56, 0.15, 0.2, 1.4)):
        along = w > d
        count = 5
        for i in range(count):
            shift = ((i + 0.5) / count - 0.5) * (w if along else d)
            tall = 0.24 + 0.11 * m.random.random() + (0.14 if y > 0.5 or x < -0.5 else 0)
            m.box((w / count * 0.96, d, tall) if along else (w, d / count * 0.96, tall), (x + (shift if along else 0), y + (0 if along else shift), 0.06 + tall / 2),
                    (PALE, PALE_LIGHT, PALE_SHADE)[i % 3], mat="stone", bevel=0.025, wobble=0.012)
    m.box((1.2, 1.12, 0.02), (-0.15, 0.15, 0.085), "9a968a", mat="stone", bevel=0)
    m.box((0.8, 0.7, 0.02), (-0.2, 0.2, 0.097), "6b675d", mat="stone", bevel=0)
    m.box((0.45, 0.3, 0.14), (-0.45, 0.5, 0.15), PALE, mat="stone", bevel=0.02)
    # Cut blocks, rubble, tools, a ladder.
    for (x, y, z, t) in ((0.74, -0.74, 0.08, 0), (0.74, -0.46, 0.08, 0.05), (0.74, -0.6, 0.29, 0.12), (0.4, -0.78, 0.08, -0.1)):
        m.box((0.3, 0.24, 0.2), (x, y, z + 0.1), PALE_LIGHT, rot=(0, 0, t), mat="stone", bevel=0.02, vary=0.1)
    for i in range(9):
        m.rock(0.05 + 0.03 * m.random.random(), (-0.7 + i * 0.11, -0.77 + m.random.uniform(-0.09, 0.09), 0.1), PALE, cuts=5)
    for s in (-1, 1):
        m.beam((-0.62 + s * 0.06, -0.22, 0.1), (-0.62 + s * 0.06, -0.46, 0.52), 0.025, WOOD)
    for i in range(4):
        m.beam((-0.69, -0.27 - i * 0.05, 0.18 + i * 0.09), (-0.55, -0.27 - i * 0.05, 0.18 + i * 0.09), 0.02, WOOD_LIGHT)
    m.beam((0.1, -0.06, 0.1), (0.24, 0.02, 0.42), 0.025, WOOD_LIGHT)
    m.tube([(0.12, 0.12, 0.38), (0.235, 0.015, 0.43), (0.34, -0.08, 0.38)], [0.006, 0.02, 0.006], STEEL, seg=5, mat="steel")
    # Foot of the crane.
    for (x, y) in CORNERS:
        m.beam((0.66 + x * 0.17, 0.4 + y * 0.17, 0.08), (0.66 + x * 0.04, 0.4 + y * 0.04, 0.72), 0.06, WOOD_DARK)
    m.cone(0.1, 0.1, 0.06, (0.66, 0.4, 0.74), IRON, seg=10, mat="iron")


# The crane's arm swings slowly over the pit; it points along -X.
def quarry_part(m):
    m.beam((0.66, 0.4, 0.74), (0.66, 0.4, 1.2), 0.1, WOOD)
    m.beam((0.94, 0.4, 0.92), (-0.2, 0.4, 1.42), 0.085, WOOD_LIGHT)
    m.beam((0.66, 0.4, 0.86), (0.2, 0.4, 1.23), 0.05, WOOD_DARK)
    m.box((0.2, 0.22, 0.18), (0.92, 0.4, 0.86), GREY_DARK, mat="stone")
    m.cone(0.07, 0.07, 0.05, (-0.19, 0.4, 1.38), IRON, seg=9, rot=(math.pi / 2, 0, 0), mat="iron")
    m.tube([(-0.24, 0.4, 1.38), (-0.24, 0.4, 0.78)], 0.012, "d9c08a", seg=5)
    m.tube([(-0.12, 0.4, 0.62), (-0.24, 0.4, 0.8), (-0.36, 0.4, 0.62)], 0.01, "d9c08a", seg=4)
    m.box((0.27, 0.23, 0.2), (-0.24, 0.4, 0.55), PALE_LIGHT, mat="stone", bevel=0.02)


moving("quarry", quarry_base, [("part", quarry_part, (0.66, 0.4, 0.74))])


# ---- Iron mine: a dark crag with a timbered mouth, rails, a cart of red ore. ----

@model("iron_mine")
def iron_mine(m):
    yard(m, "55443a")
    for (x, y, z, r, s) in ((-0.45, 0.42, 0.28, 0.52, 1.0), (0.45, 0.45, 0.26, 0.5, 0.95), (0.0, 0.5, 0.55, 0.52, 1.1), (-0.62, -0.1, 0.15, 0.33, 0.9), (0.64, -0.06, 0.14, 0.31, 0.9), (0.1, 0.62, 0.95, 0.27, 1.0)):
        m.rock(r, (x, y, z), ("4c403b", "57493f", "443934")[int(r * 100) % 3], squash=(1, 0.95, s), cuts=11, rough=0.3, bevel=0.05)
    # Veins of ore in the crag.
    for (x, y, z, r) in ((-0.52, 0.0, 0.52, 0.1), (0.5, 0.02, 0.5, 0.09), (0.3, 0.12, 0.85, 0.1), (-0.25, 0.2, 0.95, 0.085), (-0.8, 0.25, 0.36, 0.08), (0.84, 0.3, 0.32, 0.075)):
        m.rock(r, (x, y, z), ORE_LIGHT if x > 0 else ORE, cuts=6, mat="iron")
    m.box((0.5, 0.4, 0.6), (0, -0.24, 0.33), "0b0908", bevel=0)
    for s in (-1, 1):
        m.box((0.11, 0.13, 0.62), (s * 0.29, -0.46, 0.33), WOOD, mat="wood", bevel=0.015, taper=(0.92, 1))
        m.beam((s * 0.27, -0.46, 0.46), (s * 0.1, -0.46, 0.64), 0.06, WOOD_DARK)
    m.box((0.82, 0.16, 0.12), (0, -0.46, 0.7), WOOD_DARK, mat="wood", bevel=0.018)
    m.torch((0.29, -0.54, 0.42), size=1.0)
    m.box((0.2, 0.025, 0.13), (0, -0.55, 0.7), "d9b23c", mat="wood", bevel=0.006)
    for i in range(6):
        m.box((0.4, 0.055, 0.025), (0, -0.34 - i * 0.115, 0.04), WOOD_DARK, mat="wood", bevel=0.005, vary=0.12)
    for s in (-1, 1):
        m.box((0.03, 0.7, 0.03), (s * 0.13, -0.6, 0.065), "8a8e98", mat="steel", bevel=0.005)
    # The cart.
    m.box((0.3, 0.36, 0.17), (0, -0.7, 0.23), "6b4a2c", mat="wood", taper=(1.18, 1.12), bevel=0.012)
    for h in (0.17, 0.3):
        m.box((0.36, 0.42, 0.026), (0, -0.7, h), IRON, mat="iron", bevel=0.005)
    for s in (-1, 1):
        for y in (-0.82, -0.58):
            m.cone(0.065, 0.065, 0.035, (s * 0.145, y, 0.115), IRON, seg=10, rot=(0, math.pi / 2, 0), mat="iron")
    for i in range(8):
        m.rock(0.065, (-0.09 + (i % 3) * 0.09, -0.82 + (i // 3) * 0.12, 0.33 + 0.03 * (i % 2)), ORE if i % 2 else ORE_LIGHT, cuts=5, mat="iron")
    for (x, y, r) in ((0.55, -0.62, 0.12), (0.7, -0.5, 0.1), (0.62, -0.48, 0.09), (0.74, -0.7, 0.08), (0.6, -0.56, 0.1), (-0.72, -0.72, 0.09)):
        m.rock(r, (x, y, 0.07 + (0.1 if r == 0.1 and x < 0.65 else 0)), ORE if r > 0.09 else ORE_LIGHT, cuts=6, mat="iron")
    barrel(m, (-0.5, -0.74, 0.03))
    m.beam((-0.68, -0.44, 0.03), (-0.6, -0.36, 0.44), 0.026, WOOD_LIGHT)
    m.tube([(-0.72, -0.27, 0.36), (-0.605, -0.365, 0.44), (-0.49, -0.46, 0.38)], [0.006, 0.022, 0.006], STEEL, seg=5, mat="steel")


# ---- Farm: rows of crop in a fence, a windmill, haystacks. ----

def farm_base(m):
    yard(m, "5d4428")
    for i in range(8):
        x = -0.81 + i * 0.135
        m.box((0.085, 1.62, 0.05), (x, 0, 0.045), "4a3520", mat="plaster", bevel=0.015)
    for i in range(8):
        x = -0.81 + i * 0.135
        for k in range(9):
            y = -0.74 + k * 0.185 + (i % 2) * 0.05
            m.on("plant")
            if i < 5:
                # Wheat: a tuft with a heavy golden head.
                m.cone(0.045, 0.062, 0.17, (x, y, 0.15), "c9a040", seg=5, mat="thatch", bevel=0, vary=0.12)
                m.cone(0.062, 0.0, 0.1, (x, y, 0.285), "ecc458", seg=5, mat="thatch", bevel=0, vary=0.12)
            else:
                m.cone(0.075, 0.03, 0.06, (x, y, 0.09), "5f9440", seg=6, mat="leaf", bevel=0, vary=0.15)
                m.ball(0.036, (x, y, 0.125), "a4c95a" if k % 3 else "d8603a", mat="leaf", fine=1)
    m.on("body")
    fence(m, [(-0.93, -0.93), (0.25, -0.93)])
    fence(m, [(0.55, -0.93), (0.93, -0.93), (0.93, 0.93), (-0.93, 0.93), (-0.93, -0.93)])
    # Mill tower.
    m.turned([(0.3, 0.02), (0.3, 0.1), (0.27, 0.12), (0.245, 0.45), (0.215, 0.84), (0.235, 0.86), (0.235, 0.9)], (0.6, 0.34, 0), PLASTER, seg=12, mat="plaster")
    m.cone(0.31, 0.3, 0.16, (0.6, 0.34, 0.09), GREY, seg=12, mat="stone")
    for i in range(6):
        a = i * math.tau / 6 + 0.26
        m.beam((0.6 + math.cos(a) * 0.268, 0.34 + math.sin(a) * 0.268, 0.16), (0.6 + math.cos(a) * 0.222, 0.34 + math.sin(a) * 0.222, 0.86), 0.04, WOOD_DARK)
    m.spire(0.3, 0.36, (0.6, 0.34, 0.88), TILE, seg=12, rows=4)
    door(m, (0.6, 0.065, 0.04), 0.15, 0.27)
    m.tube([(0.6, 0.2, 0.74), (0.6, 0.0, 0.74)], 0.03, WOOD_DARK, seg=7, mat="wood")
    # Haystacks and sacks.
    m.turned([(0.17, 0), (0.185, 0.08), (0.14, 0.2), (0.05, 0.3), (0, 0.32)], (0.68, -0.6, 0.02), THATCH, seg=10, mat="thatch")
    m.turned([(0.11, 0), (0.12, 0.05), (0.08, 0.13), (0, 0.2)], (0.45, -0.72, 0.02), THATCH, seg=9, mat="thatch")
    sack(m, (0.43, -0.42, 0.03))
    sack(m, (0.55, -0.36, 0.03), 0.09)


# The sails turn in front of the mill, about the axis along Y.
def farm_part(m):
    c = (0.6, -0.02, 0.74)
    m.cone(0.045, 0.045, 0.07, c, IRON, seg=8, rot=(math.pi / 2, 0, 0), mat="iron")
    for q in range(4):
        m.at(c, rot=(0, q * math.pi / 2 + 0.35, 0))
        m.beam((0, -0.01, 0), (0, -0.01, 0.52), 0.03, WOOD_DARK)
        for i in range(6):
            m.box((0.15, 0.014, 0.012), (0.06, -0.012, 0.13 + i * 0.075), WOOD, mat="wood", bevel=0)
        m.box((0.13, 0.008, 0.4), (0.07, -0.022, 0.31), "ece2c8", mat="cloth", bevel=0, rot=(0, 0, 0.12))
    m.at()


moving("farm", farm_base, [("part", farm_part, (0.6, -0.02, 0.74))])


# ---- House: half-timbered, an L of two wings under tiled roofs, a garden. ----

@model("house")
def house(m):
    yard(m)
    m.box((1.34, 0.84, 0.16), (-0.2, 0.42, 0.09), GREY, mat="stone", bevel=0.02)
    m.box((0.74, 0.94, 0.16), (-0.5, -0.32, 0.09), GREY, mat="stone", bevel=0.02)
    m.box((1.26, 0.76, 0.52), (-0.2, 0.42, 0.42), PLASTER, mat="plaster", bevel=0.01)
    m.box((0.66, 0.88, 0.52), (-0.5, -0.31, 0.42), PLASTER, mat="plaster", bevel=0.01)
    # Timber frame: posts, rails, braces.
    for (x, y) in ((-0.83, 0.8), (0.43, 0.8), (0.43, 0.04), (0.12, 0.04), (-0.83, -0.75), (-0.17, -0.75), (-0.17, 0.04), (-0.2, 0.8), (-0.83, 0.04)):
        m.box((0.08, 0.08, 0.54), (x, y, 0.42), WOOD_DARK, mat="wood", bevel=0.01)
    for z in (0.19, 0.66):
        m.box((1.32, 0.05, 0.06), (-0.2, 0.04, z), WOOD_DARK, mat="wood", bevel=0.008)
        m.box((1.32, 0.05, 0.06), (-0.2, 0.8, z), WOOD_DARK, mat="wood", bevel=0.008)
        m.box((0.72, 0.05, 0.06), (-0.5, -0.75, z), WOOD_DARK, mat="wood", bevel=0.008)
        for x in (-0.83, -0.17):
            m.box((0.05, 0.84, 0.06), (x, -0.33, z), WOOD_DARK, mat="wood", bevel=0.008)
        for x in (-0.83, 0.43):
            m.box((0.05, 0.8, 0.06), (x, 0.42, z), WOOD_DARK, mat="wood", bevel=0.008)
    m.beam((0.43, 0.08, 0.2), (0.43, 0.36, 0.64), 0.05, WOOD_DARK)
    m.beam((0.43, 0.76, 0.2), (0.43, 0.48, 0.64), 0.05, WOOD_DARK)
    m.gable(1.3, 0.86, 0.46, (-0.2, 0.42, 0.68), TILE, over=0.09, rows=4, ends=PLASTER)
    m.gable(0.96, 0.76, 0.41, (-0.5, -0.3, 0.68), TILE, turn=math.pi / 2, over=0.09, rows=4, ends=PLASTER)
    m.beam((-0.5, -0.8, 0.68), (-0.5, -0.8, 1.04), 0.05, WOOD_DARK)
    m.box((0.19, 0.19, 0.62), (0.2, 0.6, 1.08), GREY, mat="stone", bevel=0.015)
    m.box((0.23, 0.23, 0.05), (0.2, 0.6, 1.4), GREY_LIGHT, mat="stone")
    m.smoke((0.2, 0.6, 1.46))
    door(m, (-0.5, -0.76, 0.1), 0.2, 0.34)
    window(m, (0.28, 0.03, 0.44), (0, -1))
    window(m, (0.0, 0.03, 0.44), (0, -1))
    window(m, (-0.165, -0.38, 0.44), (1, 0))
    window(m, (-0.84, -0.32, 0.44), (-1, 0))
    m.box((0.26, 0.16, 0.05), (-0.5, -0.86, 0.045), GREY_LIGHT, mat="stone")
    for x in (0.0, 0.28):
        shrub(m, (x, -0.04, 0.31), 0.035, "e8604a")
        shrub(m, (x + 0.06, -0.04, 0.31), 0.035, "f0d050")
    # Garden with cabbages, woodpile.
    fence(m, [(-0.02, -0.88), (0.88, -0.88), (0.88, 0.0)], 0.2)
    for i in range(3):
        for k in range(3):
            m.cone(0.085, 0.05, 0.03, (0.24 + i * 0.22, -0.68 + k * 0.2, 0.045), "4a3520", seg=8, bevel=0)
            m.on("plant")
            m.clump(0.06, (0.24 + i * 0.22, -0.68 + k * 0.2, 0.08), ("6f9e44", "8ab552", "c8643c")[i], fine=1)
            m.on("body")
    for (y, z) in ((0.24, 0.08), (0.38, 0.08), (0.52, 0.08), (0.31, 0.2), (0.45, 0.2), (0.38, 0.32)):
        m.log((0.52, y, z), (0.84, y, z), 0.065, "7a5230", seg=7)
    barrel(m, (0.62, 0.76, 0.03), lid="3a6a8a")


# ---- Market: a paved yard with three stalls, crates and barrels. ----

@model("market")
def market(m):
    m.box((1.9, 1.9, 0.05), (0, 0, 0.025), "8a8070", mat="stone", bevel=0.02)
    for i in range(6):
        for k in range(6):
            m.box((0.29, 0.29, 0.03), (-0.775 + i * 0.31, -0.775 + k * 0.31, 0.06), ("a89f8c", "b5ac98", "988f7d")[(i * 2 + k * 5) % 3], mat="stone", bevel=0.01, vary=0.08)

    def stall(x, y, turn, stripe, goods):
        m.at((x, y, 0.07), rot=(0, 0, turn))
        m.planks((0.72, 0.3, 0.035), (0, 0, 0.3), WOOD_LIGHT, 3, along="x")
        m.box((0.66, 0.24, 0.26), (0, 0.01, 0.14), WOOD, mat="wood")
        m.box((0.7, 0.02, 0.12), (0, -0.155, 0.23), stripe, mat="cloth", bevel=0.003)
        for sx in (-1, 1):
            m.box((0.05, 0.05, 0.92), (sx * 0.36, 0.2, 0.46), WOOD_DARK, mat="wood", bevel=0.006)
            m.box((0.05, 0.05, 0.76), (sx * 0.36, -0.24, 0.38), WOOD_DARK, mat="wood", bevel=0.006)
        # Sagging striped awning with a scalloped front.
        for i in range(7):
            sx = -0.348 + i * 0.116
            color = stripe if i % 2 == 0 else "f2ead8"
            m.sheet(0.117, 0.62, (sx, 0.26, 0.94), color, rot=(math.radians(-72), 0, 0), across=1, down=4, sag=-0.03, thick=0.014)
            m.slab([(-0.058, 0), (0.058, 0), (0.058, -0.05), (0, -0.1), (-0.058, -0.05)], 0.012, (sx, -0.33, 0.75), color, mat="cloth", bevel=0)
        for i, (color, kind) in enumerate(goods):
            gx = -0.23 + i * 0.23
            m.box((0.19, 0.22, 0.045), (gx, -0.02, 0.34), WOOD_DARK, mat="wood", bevel=0.005)
            for k in range(5):
                px, py = gx + (-0.05, 0.05, 0.0, -0.05, 0.05)[k], -0.02 + (-0.06, -0.06, 0.0, 0.06, 0.06)[k]
                if kind == "cloth":
                    if k < 3:
                        m.tube([(gx - 0.07, -0.08 + k * 0.06, 0.39), (gx + 0.07, -0.08 + k * 0.06, 0.39)], 0.03, color, seg=7, mat="cloth", vary=0.25)
                else:
                    m.ball(0.04, (px, py, 0.375 + (0.03 if k == 2 else 0)), color, fine=1, vary=0.12)
        m.at()

    stall(-0.45, 0.58, 0.0, "b8402e", [("c8382a", ""), ("e0a030", ""), ("7fae3c", "")])
    stall(0.62, 0.38, math.pi / 2, "2f5fb8", [("8a4aa8", "cloth"), ("c8a040", "cloth"), ("3a8a7a", "cloth")])
    stall(-0.52, -0.46, -0.0, "d9a83c", [("d8b070", ""), ("e8dcc0", ""), ("a8643a", "")])
    crate(m, (0.28, -0.62, 0.07), 0.21, 0.2)
    crate(m, (0.5, -0.74, 0.07), 0.2, -0.15)
    crate(m, (0.38, -0.67, 0.28), 0.18, 0.5)
    barrel(m, (0.76, -0.4, 0.07), 0.24, 0.09)
    barrel(m, (0.78, -0.66, 0.07), 0.24, 0.09, lid="8c1a14")
    sack(m, (0.08, 0.02, 0.07))
    sack(m, (0.2, 0.1, 0.07), 0.09, "b09468")
    m.pennant((0.05, 0.86, 0.07), 1.15, (0.36, 0.2), "2f5fb8")


# ---- The Keep, three cells by three (keep_size in the level header). ----

@model("keep")
def keep(m):
    wall = 1.12
    m.box((2.92, 2.92, 0.1), (0, 0, 0.05), GREY_DARK, mat="stone", bevel=0.04)
    m.box((2.1, 2.1, 0.03), (0, 0, 0.11), "8a7a60", mat="plaster", bevel=0)
    # Curtain wall: battered foot, single stones standing out, a walk with merlons.
    for (x, y) in SIDES:
        size = (2.2, 0.26, 0.86) if y else (0.26, 2.2, 0.86)
        m.box(size, (x * wall, y * wall, 0.5), GREY, mat="stone", bevel=0.02)
        foot = (2.2, 0.36, 0.2) if y else (0.36, 2.2, 0.2)
        m.box(foot, (x * wall, y * wall, 0.18), GREY_DARK, mat="stone", bevel=0.04)
        m.box((2.2, 0.36, 0.06) if y else (0.36, 2.2, 0.06), (x * wall, y * wall, 0.95), GREY_LIGHT, mat="stone", bevel=0.014)
        for i in range(-3, 4):
            shift = i * 0.225
            m.box((0.13, 0.09, 0.15) if y else (0.09, 0.13, 0.15), (x * (wall + 0.13) + (shift if y else 0), y * (wall + 0.13) + (shift if x else 0), 1.05), GREY, mat="stone", bevel=0.016, vary=0.12)
            m.box((0.05, 0.08, 0.07) if y else (0.08, 0.05, 0.07), (x * (wall + 0.15) + (shift if y else 0), y * (wall + 0.15) + (shift if x else 0), 0.89), GREY_DARK, mat="stone", bevel=0.01)
    m.stones(wall + 0.13, wall + 0.13, 0.28, 0.88, GREY, share=0.34, long=0.27, tall=0.15)
    # Four square corner towers, leaning in, with a crown on brackets.
    for (sx, sy) in CORNERS:
        x, y = sx * wall, sy * wall
        m.box((0.74, 0.74, 0.24), (x, y, 0.2), GREY_DARK, mat="stone", taper=(0.9, 0.9), bevel=0.03)
        m.box((0.62, 0.62, 1.32), (x, y, 0.9), GREY, mat="stone", taper=(0.92, 0.92), bevel=0.02)
        m.quoins(0.3, 0.3, 0.32, 1.44, GREY_LIGHT, at=(x, y), size=0.11)
        for (bx, by) in SIDES:
            for i in (-1, 0, 1):
                m.box((0.07, 0.1, 0.1) if by else (0.1, 0.07, 0.1), (x + bx * 0.32 + (i * 0.2 if by else 0), y + by * 0.32 + (i * 0.2 if bx else 0), 1.47), GREY_DARK, mat="stone", bevel=0.012)
        m.box((0.78, 0.78, 0.1), (x, y, 1.57), GREY_LIGHT, mat="stone", bevel=0.018)
        m.merlons(0.33, 0.33, 1.62, GREY, size=(0.17, 0.11, 0.17), step=0.3, at=(x, y))
        m.planks((0.54, 0.54, 0.02), (x, y, 1.63), WOOD, 5)
        for (wx, wy) in ((sx, 0), (0, sy)):
            m.box((0.05, 0.03, 0.24) if wy else (0.03, 0.05, 0.24), (x + wx * 0.3, y + wy * 0.3, 1.1), WINDOW, mat="glow", bevel=0)
            m.box((0.1, 0.035, 0.03) if wy else (0.035, 0.1, 0.03), (x + wx * 0.302, y + wy * 0.302, 0.96), GREY_LIGHT, mat="stone", bevel=0.006)
        # A fire basket on each tower.
        m.cone(0.05, 0.1, 0.1, (x, y, 1.73), IRON, seg=9, mat="iron")
        m.flame((x, y, 1.75), 0.09, 0.3)
    m.banner((-wall, -wall - 0.33, 1.4), 0.3, 0.72)
    m.banner((wall, -wall - 0.33, 1.4), 0.3, 0.72)
    m.banner((wall + 0.33, -wall, 1.4), 0.3, 0.72, way=(1, 0))
    m.banner((-wall - 0.33, -wall, 1.4), 0.3, 0.72, way=(-1, 0))
    # Gatehouse with an arched gate, steps and torches.
    front = -wall - 0.2
    m.box((0.86, 0.5, 1.16), (0, -wall - 0.02, 0.66), GREY, mat="stone", bevel=0.02)
    m.quoins(0.43, 0.25, 0.12, 1.2, GREY_LIGHT, at=(0, -wall - 0.02), size=0.11)
    m.box((0.98, 0.62, 0.08), (0, -wall - 0.02, 1.27), GREY_LIGHT, mat="stone", bevel=0.016)
    m.merlons(0.43, 0.25, 1.31, GREY, size=(0.15, 0.1, 0.15), step=0.28, at=(0, -wall - 0.02))
    arch = [(-0.24, 0), (0.24, 0), (0.24, 0.42), (0.19, 0.56), (0.1, 0.65), (0, 0.68), (-0.1, 0.65), (-0.19, 0.56), (-0.24, 0.42)]
    m.slab([(x * 1.32, z * 1.13) for (x, z) in arch], 0.07, (0, front - 0.08, 0.1), GREY_LIGHT, mat="stone", bevel=0.016)
    m.slab(arch, 0.09, (0, front - 0.085, 0.1), "4e2f1a", mat="wood", bevel=0.004)
    for x in (-0.16, -0.08, 0, 0.08, 0.16):
        m.box((0.012, 0.1, 0.58 - abs(x) * 0.8), (x, front - 0.087, 0.39 - abs(x) * 0.4), "2c1a0e", bevel=0)
    for z in (0.22, 0.46):
        m.box((0.46, 0.11, 0.035), (0, front - 0.085, z), IRON, mat="iron", bevel=0.005)
    m.banner((0, front - 0.09, 1.2), 0.3, 0.34)
    m.torch((-0.37, front - 0.07, 0.56), size=1.3)
    m.torch((0.37, front - 0.07, 0.56), size=1.3)
    m.box((0.66, 0.2, 0.07), (0, front - 0.16, 0.13), GREY_LIGHT, mat="stone")
    # Inner tower with buttressed corners, lit windows, a crown and a tiled cap.
    cy = 0.2
    m.box((1.12, 1.12, 0.3), (0, cy, 0.26), GREY_DARK, mat="stone", taper=(0.92, 0.92), bevel=0.03)
    m.box((0.98, 0.98, 2.0), (0, cy, 1.3), GREY, mat="stone", taper=(0.93, 0.93), bevel=0.02)
    m.stones(0.475, 0.475, 0.5, 2.25, GREY, at=(0, cy), taper=0.06, share=0.3, long=0.26, tall=0.16)
    m.quoins(0.475, 0.475, 0.45, 2.25, GREY_LIGHT, at=(0, cy), size=0.13)
    m.box((1.02, 1.02, 0.05), (0, cy, 1.5), GREY_LIGHT, mat="stone", bevel=0.014)
    for (bx, by) in SIDES:
        for i in range(-2, 3):
            m.box((0.08, 0.13, 0.12) if by else (0.13, 0.08, 0.12), (bx * 0.5 + (i * 0.21 if by else 0), cy + by * 0.5 + (i * 0.21 if bx else 0), 2.28), GREY_DARK, mat="stone", bevel=0.014)
        for (shift, z) in ((-0.2, 1.88), (0.2, 1.88)):
            px, py = bx * 0.47 + (shift if by else 0), cy + by * 0.47 + (shift if bx else 0)
            turn = 0 if by else math.pi / 2
            m.slab([(-0.085, 0), (0.085, 0), (0.085, 0.23), (0, 0.32), (-0.085, 0.23)], 0.05, (px, py, z - 0.14), GREY_LIGHT, rot=(0, 0, turn), mat="stone", bevel=0.01)
            m.slab([(-0.05, 0.03), (0.05, 0.03), (0.05, 0.21), (0, 0.27), (-0.05, 0.21)], 0.066, (px, py, z - 0.14), WINDOW, rot=(0, 0, turn), mat="glow", bevel=0)
    m.box((1.2, 1.2, 0.1), (0, cy, 2.39), GREY_LIGHT, mat="stone", bevel=0.02)
    m.merlons(0.53, 0.53, 2.44, GREY, size=(0.18, 0.12, 0.19), step=0.3, at=(0, cy))
    m.box((0.62, 0.62, 0.3), (0, cy, 2.58), GREY, mat="stone", bevel=0.015)
    m.spire(0.5, 0.78, (0, cy, 2.72), "33588f", seg=8, rows=5)
    m.pennant((0, cy, 3.44), 0.56, (0.52, 0.27), "2f5fb8")
    m.banner((0, cy - 0.52, 1.44), 0.36, 0.8)
    # Yard: well, crates, barrels, a weapon rack.
    m.turned([(0.13, 0), (0.15, 0.12), (0.12, 0.13), (0.11, 0.08), (0, 0.08)], (-0.72, -0.66, 0.12), GREY, seg=11, mat="stone")
    crate(m, (0.7, -0.72, 0.12), 0.2, 0.3)
    barrel(m, (0.5, -0.76, 0.12), 0.2)
    barrel(m, (0.76, -0.48, 0.12), 0.2, lid="3a6a8a")
    crate(m, (-0.74, 0.3, 0.12), 0.18, 0.1)


@model("gate_post")
def gate_post(m):
    # Stands at both ends of a spawn gate: black stone, horned skull, torn red cloth, a fire on top.
    dark, darker = "4a464c", "322f35"
    m.box((0.98, 0.98, 0.2), (0, 0, 0.1), darker, mat="rock", bevel=0.04, wobble=0.02)
    m.box((0.78, 0.78, 0.22), (0, 0, 0.3), dark, mat="rock", bevel=0.04, wobble=0.02)
    for i in range(5):
        side = 0.6 - i * 0.03
        m.box((side, side, 0.36), (m.random.uniform(-0.015, 0.015), 0, 0.58 + i * 0.35), dark if i % 2 else darker, rot=(0, 0, m.random.uniform(-0.07, 0.07)), mat="rock", bevel=0.035, wobble=0.015)
    for (x, y) in CORNERS:
        m.tube([(x * 0.3, y * 0.3, 2.05), (x * 0.5, y * 0.5, 2.3), (x * 0.46, y * 0.46, 2.72)], [0.1, 0.075, 0.012], darker, seg=6, mat="rock", point=True)
    m.box((0.8, 0.8, 0.14), (0, 0, 2.2), dark, mat="rock", bevel=0.03)
    m.cone(0.2, 0.32, 0.18, (0, 0, 2.34), IRON, seg=10, mat="iron")
    m.flame((0, 0, 2.38), 0.26, 0.8)
    for s in (-1, 1):
        m.at(rot=(0, 0, 0 if s < 0 else math.pi))
        m.sheet(0.42, 1.05, (0, -0.35, 1.72), "9a2420", across=4, down=4, wave=0.02, sag=-0.04, flare=0.92, ragged=0.16)
        m.ball(0.13, (0, -0.4, 1.8), "e8dcc0", squash=(0.95, 0.8, 1.0))
        m.box((0.12, 0.09, 0.1), (0, -0.44, 1.69), "e8dcc0", taper=(1.15, 1))
        for e in (-1, 1):
            m.ball(0.034, (e * 0.05, -0.495, 1.8), "ff4a1a", mat="glow", fine=1)
            m.tube([(e * 0.1, -0.39, 1.87), (e * 0.24, -0.4, 1.92), (e * 0.3, -0.42, 2.06)], [0.045, 0.034, 0.008], "d8c8a0", seg=6, point=True)
    m.at()
