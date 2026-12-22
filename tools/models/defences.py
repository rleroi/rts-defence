"""Walls, traps and towers. One cell is 1 m; -Y is the front."""

import math

from mathutils import Vector

from .kit import model, moving
from .people import figure

GREY, GREY_DARK, GREY_LIGHT = "8f877a", "6a6258", "aaa08f"
WOOD, WOOD_DARK, WOOD_LIGHT = "87552f", "553620", "a8713f"
IRON, STEEL = "454952", "c8ccd4"
CUT = "dcb878"
EARTH = "54422e"
SIDES = ((0, -1), (0, 1), (-1, 0), (1, 0))
CORNERS = ((-1, -1), (-1, 1), (1, -1), (1, 1))


# ---- Walls ----

def fence_post(m, x=0.0, y=0.0, tall=0.86):
    m.box((0.2, 0.2, tall), (x, y, tall / 2), WOOD_DARK, mat="wood", bevel=0.022)
    m.box((0.25, 0.25, 0.1), (x, y, 0.05), GREY_DARK, mat="stone", bevel=0.02)
    m.box((0.225, 0.225, 0.045), (x, y, tall * 0.55), IRON, mat="iron", bevel=0.008)
    m.box((0.25, 0.25, 0.06), (x, y, tall), WOOD, mat="wood", bevel=0.015)
    m.cone(0.13, 0.0, 0.15, (x, y, tall + 0.1), CUT, seg=4, spin=math.pi / 4, mat="wood", bevel=0)


def fence_boards(m, start, end, count, along="x"):
    """Upright pointed boards on two iron-bound rails."""
    step = (end - start) / count
    for i in range(count):
        at = start + step * (i + 0.5)
        tall = 0.64 + 0.045 * ((i * 5) % 3)
        w = step * 0.45
        lean = 0.02 * ((i * 7) % 3 - 1)
        turn = (0, lean, 0) if along == "x" else (0, lean, math.pi / 2)
        place = (at, 0, 0) if along == "x" else (0, at, 0)
        m.slab([(-w, 0), (w, 0), (w, tall), (0, tall + 0.1), (-w, tall)], 0.06, place, (WOOD, WOOD_LIGHT, "77492a")[(i * 2) % 3], rot=turn, mat="wood", bevel=0.01, vary=0.12)
    long = end - start
    middle = (start + end) / 2
    for z in (0.2, 0.5):
        for side in (-1, 1):
            size = (long, 0.035, 0.085) if along == "x" else (0.035, long, 0.085)
            place = (middle, side * 0.048, z) if along == "x" else (side * 0.048, middle, z)
            m.box(size, place, WOOD_DARK, mat="wood", bevel=0.008)
    for side in (-1, 1):
        # Stakes pointing out at whoever comes.
        a = Vector((middle, side * 0.05, 0.24)) if along == "x" else Vector((side * 0.05, middle, 0.24))
        b = Vector((middle, side * 0.25, 0.42)) if along == "x" else Vector((side * 0.25, middle, 0.42))
        m.tube([a, b], [0.026, 0.008], CUT, seg=5, mat="wood", point=True)


@model("barricade")
def barricade(m):
    fence_post(m)
    for axis in ("x", "y"):
        for side in (-1, 1):
            a, b = (0.1, 0.46) if side > 0 else (-0.46, -0.1)
            fence_boards(m, a, b, 3, axis)


@model("barricade_post")
def barricade_post(m):
    fence_post(m)


@model("barricade_arm")
def barricade_arm(m):
    fence_boards(m, 0.1, 0.5, 3)


@model("stone_wall")
def stone_wall(m):
    m.box((1.0, 1.0, 0.14), (0, 0, 0.07), GREY_DARK, mat="stone", bevel=0.03)
    m.box((0.94, 0.94, 0.86), (0, 0, 0.5), GREY, mat="stone", bevel=0.02)
    m.stones(0.465, 0.465, 0.14, 0.86, GREY, share=0.5, long=0.31, tall=0.18)
    m.box((1.0, 1.0, 0.09), (0, 0, 0.91), GREY_LIGHT, mat="stone", bevel=0.02)
    m.box((0.76, 0.76, 0.02), (0, 0, 0.955), GREY_DARK, mat="stone", bevel=0)
    for (x, y) in CORNERS:
        m.box((0.24, 0.24, 0.24), (x * 0.375, y * 0.375, 1.06), GREY, mat="stone", bevel=0.025, taper=(0.94, 0.94), wobble=0.006, vary=0.1)
        m.box((0.26, 0.26, 0.04), (x * 0.375, y * 0.375, 1.19), GREY_LIGHT, mat="stone", bevel=0.012)
    m.box((0.05, 0.02, 0.24), (0, -0.475, 0.56), "17130f", bevel=0)
    m.box((0.05, 0.02, 0.24), (0, 0.475, 0.56), "17130f", bevel=0)
    # A little moss at the foot.
    for (x, y, r) in ((-0.36, -0.49, 0.06), (0.3, -0.5, 0.05), (0.5, 0.2, 0.055)):
        m.clump(r, (x, y, 0.1), "5a7a34", fine=1)


# ---- Floor traps: low enough to walk over ----

def frame(m, color=GREY, mat="stone", half=0.47, thick=0.1, tall=0.075):
    """A square rim of cut stones with iron corners."""
    for (x, y) in SIDES:
        for i in (-1, 0, 1):
            shift = i * half * 0.62
            size = (half * 0.6, thick, tall) if y else (thick, half * 0.6, tall)
            m.box(size, (shift if y else x * (half - thick / 2), shift if x else y * (half - thick / 2), tall / 2), color, mat=mat, bevel=0.014, vary=0.13)
    for (x, y) in CORNERS:
        m.box((thick * 1.25, thick * 1.25, tall + 0.025), (x * (half - thick / 2), y * (half - thick / 2), tall / 2), IRON, mat="iron", bevel=0.014)
        m.rivet((x * (half - thick / 2), y * (half - thick / 2), tall + 0.022), 0.02)


def spike_trap_base(m):
    frame(m)
    m.box((0.78, 0.78, 0.03), (0, 0, 0.02), "2a2622", mat="iron", bevel=0)
    m.planks((0.76, 0.76, 0.025), (0, 0, 0.045), WOOD_DARK, 6)
    for x in range(-1, 2):
        for y in range(-1, 2):
            m.cone(0.055, 0.055, 0.014, (x * 0.24, y * 0.24, 0.062), IRON, seg=8, mat="iron", bevel=0)
            m.cone(0.036, 0.036, 0.004, (x * 0.24, y * 0.24, 0.071), "0c0a09", seg=8, bevel=0)


def spike_trap_part(m):
    for x in range(-1, 2):
        for y in range(-1, 2):
            tall = 0.46 if (x + y) % 2 == 0 else 0.38
            m.cone(0.034, 0.03, tall * 0.45, (x * 0.24, y * 0.24, tall * 0.225), "8a8e98", seg=6, mat="steel", bevel=0)
            m.cone(0.05, 0.0, tall * 0.6, (x * 0.24, y * 0.24, tall * 0.74), "dfe3ea", seg=6, mat="steel", bevel=0)


moving("spike_trap", spike_trap_base, [("part", spike_trap_part, (0, 0, 0))])


@model("tar_pit")
def tar_pit(m):
    for i in range(13):
        a = i * math.tau / 13
        m.rock(0.085 + 0.02 * (i % 3), (math.cos(a) * 0.41, math.sin(a) * 0.41, 0.03), GREY_DARK if i % 2 else GREY, squash=(1, 1, 0.55), cuts=5)
    m.turned([(0.42, 0.0), (0.41, 0.03), (0.3, 0.042), (0, 0.045)], (0, 0, 0), "17120f", seg=18, mat="wet", vary=0)
    for (x, y, r) in ((0.14, 0.1, 0.07), (-0.18, -0.1, 0.055), (-0.05, 0.23, 0.045), (0.08, -0.22, 0.05), (0.25, -0.08, 0.032)):
        m.on("belly", (y, 0.04))
        m.ball(r, (x, y, 0.04), "2a211b", mat="wet", squash=(1, 1, 0.65))
    m.on("body")
    m.tube([(-0.36, 0.34, 0.02), (-0.24, 0.12, 0.05), (-0.14, 0.02, 0.05)], 0.025, WOOD_DARK, seg=6, mat="wood")
    m.tube([(0.28, 0.26, 0.05), (0.34, 0.16, 0.05)], 0.02, "e8dcc0", seg=5)


def fire_vent_base(m):
    frame(m, GREY_DARK)
    m.box((0.78, 0.78, 0.02), (0, 0, 0.012), "1a1210", bevel=0)
    for (x, y, r, color) in ((0.18, 0.12, 0.13, "ff6a1a"), (-0.16, 0.18, 0.12, "e8420f"), (-0.05, -0.18, 0.14, "ff7c22"), (0.22, -0.2, 0.1, "d93a0c"), (-0.26, -0.06, 0.1, "ff6416"), (0.02, 0.05, 0.12, "ffa23a")):
        m.rock(r, (x, y, 0.02), color, squash=(1, 1, 0.4), mat="glow", cuts=5, vary=0.02)
    for i in range(5):
        m.box((0.78, 0.036, 0.03), (0, -0.3 + i * 0.15, 0.075), IRON, mat="iron", bevel=0.006)
    for i in (-1, 1):
        m.box((0.045, 0.78, 0.035), (i * 0.18, 0, 0.082), IRON, mat="iron", bevel=0.006)


def fire_vent_part(m):
    for (x, y, r, tall) in ((0, 0, 0.17, 0.62), (0.2, 0.16, 0.11, 0.42), (-0.2, 0.13, 0.11, 0.46), (0.16, -0.2, 0.12, 0.4), (-0.18, -0.18, 0.1, 0.38)):
        m.flame((x, y, 0.05), r, tall)


moving("fire_vent", fire_vent_base, [("part", fire_vent_part, (0, 0, 0))])


def snare_base(m):
    # Scuffed earth, a pressure plate, the ring the jaws hinge on, a stake with a chain.
    m.cone(0.44, 0.4, 0.025, (0, 0, 0.012), EARTH, seg=16, bevel=0.005)
    m.turned([(0.34, 0.02), (0.36, 0.035), (0.34, 0.055), (0.32, 0.035)], (0, 0, 0), IRON, seg=18, mat="iron")
    m.box((0.68, 0.055, 0.025), (0, 0, 0.04), IRON, mat="iron")
    m.cone(0.13, 0.12, 0.025, (0, 0, 0.065), "8a8e98", seg=12, mat="steel", bevel=0.005)
    for side in (-1, 1):
        m.box((0.09, 0.12, 0.06), (side * 0.35, 0, 0.05), "33363e", mat="iron")
    m.cone(0.03, 0.045, 0.16, (0.42, -0.4, 0.08), WOOD, seg=7, mat="wood")
    m.tube([(0.35, -0.02, 0.05), (0.4, -0.2, 0.02), (0.42, -0.38, 0.09)], 0.016, "c9a86a", seg=5, mat="thatch")


def jaw(side):
    def draw(m):
        points = [(math.cos(a) * 0.33, side * math.sin(a) * 0.33, 0.05) for a in [i * math.pi / 10 for i in range(11)]]
        m.tube(points, 0.022, "7d818c", seg=6, mat="steel")
        for i in range(1, 10):
            a = i * math.pi / 10
            m.cone(0.03, 0.0, 0.1, (math.cos(a) * 0.33, side * math.sin(a) * 0.33, 0.11), "dfe3ea", seg=4, mat="steel", bevel=0)
    return draw


moving("snare", snare_base, [("part", jaw(1), (0, 0, 0.05)), ("part_b", jaw(-1), (0, 0, 0.05))])


def trapdoor_base(m):
    frame(m, WOOD, mat="wood")
    m.box((0.8, 0.8, 0.012), (0, 0, 0.008), "050404", bevel=0)
    # Spikes down there, seen when the leaves are open.
    for (x, y) in ((-0.2, 0.2), (0.18, 0.12), (-0.1, -0.2), (0.22, -0.22), (0.0, 0.0)):
        m.cone(0.03, 0, 0.03, (x, y, 0.025), "5d6068", seg=5, mat="steel", bevel=0)


def leaf(side):
    def draw(m):
        m.planks((0.37, 0.75, 0.03), (side * 0.19, 0, 0.055), WOOD_LIGHT, 3)
        for y in (-0.25, 0.25):
            m.box((0.34, 0.05, 0.016), (side * 0.2, y, 0.077), IRON, mat="iron", bevel=0.004)
            for x in (0.08, 0.32):
                m.rivet((side * x, y, 0.087), 0.014)
        m.tube([(side * 0.385, -0.34, 0.06), (side * 0.385, 0.34, 0.06)], 0.02, IRON, seg=6, mat="iron")
    return draw


moving("trapdoor", trapdoor_base, [("part", leaf(-1), (-0.385, 0, 0.06)), ("part_b", leaf(1), (0.385, 0, 0.06))])


# Blade wheel, two cells by two: a sunken bed of stone and a hub with four long blades.
def blade_wheel_base(m):
    m.cone(0.95, 0.93, 0.05, (0, 0, 0.025), GREY_DARK, seg=28, mat="stone", bevel=0.01)
    for i in range(20):
        a = i * math.tau / 20
        m.box((0.13, 0.27, 0.09), (math.cos(a) * 0.87, math.sin(a) * 0.87, 0.045), GREY, rot=(0, 0, a), mat="stone", bevel=0.016, vary=0.14)
    m.cone(0.79, 0.79, 0.012, (0, 0, 0.056), "3a3632", seg=28, mat="iron", bevel=0)
    for r in (0.38, 0.6):
        m.turned([(r - 0.012, 0.06), (r, 0.068), (r + 0.012, 0.06)], (0, 0, 0), "17130f", seg=28)
    for (x, y) in CORNERS:
        m.box((0.24, 0.24, 0.12), (x * 0.8, y * 0.8, 0.06), GREY_LIGHT, rot=(0, 0, 0.785), mat="stone", bevel=0.025)
        m.cone(0.055, 0.05, 0.05, (x * 0.8, y * 0.8, 0.135), IRON, seg=8, mat="iron")


def blade_wheel_part(m):
    m.turned([(0.26, 0.07), (0.27, 0.12), (0.23, 0.17), (0.2, 0.24), (0.13, 0.3), (0.11, 0.37), (0.0, 0.42)], (0, 0, 0), IRON, seg=16, mat="iron")
    m.cone(0.215, 0.21, 0.04, (0, 0, 0.215), "d9a83c", seg=16, mat="gold")
    for q in range(8):
        a = q * math.pi / 4 + 0.39
        m.rivet((math.cos(a) * 0.245, math.sin(a) * 0.245, 0.145), 0.02)
    for q in range(4):
        turn = q * math.pi / 2
        m.at(rot=(0, 0, turn))
        # Curved scimitar blade lying flat, on an iron arm.
        m.slab([(0.2, -0.055), (0.45, -0.09), (0.7, -0.075), (0.88, 0.0), (0.93, 0.13), (0.8, 0.085), (0.62, 0.055), (0.42, 0.055), (0.2, 0.06)], 0.03, (0, 0, 0.17),
                "d3d8e0", rot=(math.pi / 2, 0, 0), mat="steel", sharp=True)
        m.box((0.42, 0.055, 0.04), (0.36, 0.0, 0.195), IRON, mat="iron", bevel=0.01)
        for x in (0.28, 0.42, 0.53):
            m.rivet((x, 0, 0.218), 0.015)
        m.box((0.18, 0.012, 0.006), (0.62, -0.02, 0.187), "8c1a14", rot=(0, 0, 0.12), bevel=0)
    m.at()


moving("blade_wheel", blade_wheel_base, [("part", blade_wheel_part, (0, 0, 0))])


# ---- Traps set into rock or on a stone wall ----

@model("arrow_slits")
def arrow_slits(m):
    m.box((0.92, 0.92, 0.1), (0, 0, 0.05), GREY_DARK, mat="stone")
    m.box((0.78, 0.78, 0.42), (0, 0, 0.27), GREY, mat="stone", bevel=0.02)
    m.quoins(0.39, 0.39, 0.1, 0.46, GREY_LIGHT, size=0.12)
    for (x, y) in SIDES:
        m.box((0.3 if y else 0.05, 0.05 if y else 0.3, 0.3), (x * 0.385, y * 0.385, 0.27), GREY_LIGHT, mat="stone", bevel=0.012)
        m.box((0.06 if y else 0.03, 0.03 if y else 0.06, 0.24), (x * 0.405, y * 0.405, 0.27), "120e0b", bevel=0)
        m.box((0.18 if y else 0.03, 0.03 if y else 0.18, 0.05), (x * 0.405, y * 0.405, 0.28), "120e0b", bevel=0)
    m.box((0.9, 0.9, 0.06), (0, 0, 0.5), WOOD_DARK, mat="wood", bevel=0.012)
    m.merlons(0.37, 0.37, 0.53, GREY, size=(0.17, 0.12, 0.13), step=0.3)
    m.planks((0.6, 0.6, 0.02), (0, 0, 0.54), WOOD, 5)
    m.box((0.2, 0.2, 0.025), (0.1, 0.08, 0.56), WOOD_DARK, mat="wood")


def swing_log_base(m):
    # Four braced legs under a crown of beams: the ball can swing out to any side.
    for (x, y) in CORNERS:
        m.beam((x * 0.4, y * 0.4, 0.0), (x * 0.13, y * 0.13, 1.0), 0.09, WOOD)
        m.box((0.2, 0.2, 0.08), (x * 0.4, y * 0.4, 0.04), GREY, mat="stone")
        m.box((0.115, 0.115, 0.05), (x * 0.265, y * 0.265, 0.5), IRON, rot=(y * 0.27, -x * 0.27, 0), mat="iron", bevel=0.008)
    for turn in (0, math.pi / 2):
        m.box((0.46, 0.09, 0.09), (0, 0, 1.0), WOOD_DARK, rot=(0, 0, turn), mat="wood")
    m.cone(0.09, 0.07, 0.1, (0, 0, 1.08), IRON, seg=8, mat="iron")


def swing_log_part(m):
    for i in range(6):
        m.box((0.05 if i % 2 else 0.02, 0.02 if i % 2 else 0.05, 0.075), (0, 0, 0.93 - i * 0.06), "8a8e98", mat="steel", bevel=0.006)
    m.ball(0.18, (0, 0, 0.42), "5d6068", mat="iron")
    m.turned([(0.184, -0.02), (0.19, 0), (0.184, 0.02)], (0, 0, 0.42), "d9a83c", seg=14, mat="gold")
    for i in range(12):
        z = 1 - 2 * (i + 0.5) / 12
        a = i * 2.4
        way = Vector((math.cos(a) * math.sqrt(1 - z * z), math.sin(a) * math.sqrt(1 - z * z), z))
        if way.z > 0.85:
            continue
        m.cone(0.04, 0.0, 0.13, Vector((0, 0, 0.42)) + way * 0.225, "dfe3ea", seg=5, rot=Vector((0, 0, 1)).rotation_difference(way).to_euler(), mat="steel", bevel=0)


moving("swing_log", swing_log_base, [("part", swing_log_part, (0, 0, 0.98))])


def push_plate_base(m):
    m.box((0.9, 0.9, 0.1), (0, 0, 0.05), GREY_DARK, mat="stone")
    for (x, y) in CORNERS:
        m.box((0.15, 0.15, 0.5), (x * 0.33, y * 0.33, 0.33), WOOD, mat="wood", bevel=0.018)
        m.box((0.17, 0.17, 0.04), (x * 0.33, y * 0.33, 0.2), IRON, mat="iron", bevel=0.006)
    m.box((0.86, 0.86, 0.08), (0, 0, 0.6), WOOD_DARK, mat="wood", bevel=0.018)
    m.planks((0.74, 0.74, 0.03), (0, 0, 0.65), WOOD_LIGHT, 5)
    # Winch and counterweight on top.
    m.tube([(-0.26, 0.05, 0.76), (0.26, 0.05, 0.76)], 0.06, WOOD, seg=9, mat="wood")
    m.tube([(-0.1, 0.05, 0.76), (0.1, 0.05, 0.76)], 0.075, "c9a86a", seg=9, mat="thatch")
    for side in (-1, 1):
        m.box((0.05, 0.12, 0.16), (side * 0.25, 0.05, 0.72), IRON, mat="iron")


# The beam: lies in its housing and is driven out to the side it strikes. Drawn along -Y.
def push_plate_part(m):
    m.box((0.24, 0.74, 0.24), (0, 0, 0.33), WOOD, mat="wood", bevel=0.025)
    for y in (0.22, 0.0, -0.22):
        m.box((0.265, 0.055, 0.265), (0, y, 0.33), IRON, mat="iron", bevel=0.008)
    m.box((0.34, 0.12, 0.34), (0, -0.42, 0.33), "6d7078", mat="iron", bevel=0.03)
    m.turned([(0.11, 0), (0.09, 0.05), (0.0, 0.08)], (0, -0.48, 0.33), "8a8e98", seg=9, rot=(math.pi / 2, 0, 0), mat="steel")


moving("push_plate", push_plate_base, [("part", push_plate_part, (0, 0, 0))])


def boulder_base(m):
    m.box((0.92, 0.92, 0.1), (0, 0, 0.05), GREY_DARK, mat="stone")
    for (x, y) in CORNERS:
        m.box((0.12, 0.12, 0.44), (x * 0.36, y * 0.36, 0.28), WOOD, mat="wood", bevel=0.015)
        m.box((0.135, 0.135, 0.04), (x * 0.36, y * 0.36, 0.42), IRON, mat="iron", bevel=0.005)
        m.cone(0.08, 0, 0.09, (x * 0.36, y * 0.36, 0.54), CUT, seg=4, spin=math.pi / 4, mat="wood", bevel=0)
    for (x, y) in SIDES:
        m.box((0.6 if y else 0.07, 0.07 if y else 0.6, 0.09), (x * 0.36, y * 0.36, 0.24), WOOD_DARK, mat="wood", bevel=0.012)
    for (x, y, r) in ((0.3, -0.12, 0.09), (-0.26, 0.2, 0.08), (0.12, 0.3, 0.07)):
        m.rock(r, (x, y, 0.13), GREY)


def boulder_part(m):
    m.rock(0.34, (0, 0, 0.46), "85827c", rough=0.2, cuts=16, bevel=0.06)


moving("boulder", boulder_base, [("part", boulder_part, (0, 0, 0.46))])


# ---- Towers ----

def bowman(m, at, scale=1.0, turn=math.pi):
    """An archer in the player's blue with a drawn bow, facing -Y."""
    m.at(at, rot=(0, 0, turn), scale=scale)
    f = figure(m, 0.62, 0.27, "e0b088", "2f5fb8", legs="4a4038", boots="3a2618", ears=None, hunch=0.02, head=1.12, brow=False, eyes="2a1c14", sleeves="d8ccb0")
    fx, fy, fz = f["face"]
    m.on("body")
    m.turned([(0.105, -0.045), (0.108, 0.0), (0.085, 0.05), (0.04, 0.09), (0, 0.105)], (0, fy - 0.02, fz + 0.01), "24488c", seg=10, rot=(0.25, 0, 0), mat="cloth")
    m.tube([(0.07, -0.1, 0.3), (0.03, -0.12, 0.52)], 0.035, "6a4326", seg=7, mat="leather")
    for i in range(3):
        m.tube([(0.03 + i * 0.014 - 0.014, -0.12, 0.5), (0.024 + i * 0.016 - 0.014, -0.125, 0.6)], 0.008, ("e8e0cc", "c8483a", "e8e0cc")[i], seg=4)
    x, y, z = f["hand"][-1]
    bow = []
    for i in range(9):
        a = -1.15 + i * 0.2875
        bow.append((x, y + 0.02 + math.cos(a) * 0.12 - 0.07, z + 0.02 + math.sin(a) * 0.26))
    m.tube(bow, [0.007, 0.012, 0.015, 0.017, 0.018, 0.017, 0.015, 0.012, 0.007], "7a4a26", seg=5, mat="wood")
    m.tube([bow[0], (x + 0.03, y - 0.09, z + 0.02), bow[-1]], 0.004, "efe8d8", seg=3)
    m.tube([(x + 0.03, y - 0.1, z + 0.02), (x, y + 0.13, z + 0.02)], 0.007, "c9a86a", seg=4)
    m.at()


# A stone watchtower with a timber fighting platform: open at the front, a tiled lean-to at the back.
def archer_post_base(m):
    m.box((0.98, 0.98, 0.12), (0, 0, 0.06), GREY_DARK, mat="stone", bevel=0.03)
    m.box((0.82, 0.82, 0.68), (0, 0, 0.44), GREY, mat="stone", taper=(0.86, 0.86), bevel=0.02)
    m.stones(0.41, 0.41, 0.12, 0.76, GREY, taper=0.14, share=0.45, long=0.26, tall=0.16)
    m.slab([(-0.09, 0), (0.09, 0), (0.09, 0.2), (0.045, 0.27), (-0.045, 0.27), (-0.09, 0.2)], 0.05, (0, -0.4, 0.12), "3a2416", mat="wood", bevel=0.005)
    for (x, y) in ((-0.38, 0), (0.38, 0), (0, 0.38)):
        m.box((0.045, 0.045, 0.2), (x, y, 0.48), "120e0b", bevel=0)
    for (x, y) in CORNERS:
        m.beam((x * 0.33, y * 0.33, 0.56), (x * 0.47, y * 0.47, 0.8), 0.07, WOOD_DARK)
    m.box((1.02, 1.02, 0.07), (0, 0, 0.82), WOOD_DARK, mat="wood", bevel=0.014)
    m.planks((0.96, 0.96, 0.03), (0, 0, 0.865), WOOD, 7)
    # Parapet of boards, iron at the corners.
    for (x, y) in SIDES:
        for i in range(5):
            shift = -0.38 + i * 0.19
            tall = 0.24 if i % 2 == 0 else 0.16
            m.box((0.17 if y else 0.045, 0.045 if y else 0.17, tall), (shift if y else x * 0.485, shift if x else y * 0.485, 0.87 + tall / 2), WOOD_LIGHT if i % 2 else WOOD, mat="wood", bevel=0.01, vary=0.12)
    for (x, y) in CORNERS:
        m.box((0.1, 0.1, 0.32), (x * 0.47, y * 0.47, 0.98), WOOD_DARK, mat="wood", bevel=0.014)
        m.box((0.115, 0.115, 0.035), (x * 0.47, y * 0.47, 1.05), IRON, mat="iron", bevel=0.005)
    for x in (-1, 1):
        m.box((0.075, 0.075, 0.66), (x * 0.44, 0.44, 1.22), WOOD_DARK, mat="wood", bevel=0.01)
        m.box((0.065, 0.065, 0.44), (x * 0.44, 0.1, 1.1), WOOD_DARK, mat="wood", bevel=0.01)
    for row in range(3):
        m.box((1.08, 0.21, 0.035), (0, 0.51 - row * 0.165, 1.55 - row * 0.085), "3f6aa8", rot=(0.47, 0, 0), mat="roof", bevel=0.01, vary=0.08)
    m.box((1.0, 0.05, 0.06), (0, 0.47, 1.5), WOOD_DARK, mat="wood")
    m.pennant((-0.44, 0.47, 1.5), 0.5, (0.32, 0.17), "2f5fb8")
    m.torch((0.44, -0.52, 0.93), size=0.9)


def archer_post_part(m):
    bowman(m, (0, -0.06, 0.88), 0.82)


moving("archer_post", archer_post_base, [("part", archer_post_part, (0, -0.06, 0.88))])


def ballista_base(m):
    m.box((0.94, 0.94, 0.08), (0, 0, 0.04), GREY_DARK, mat="stone", bevel=0.02)
    m.planks((0.84, 0.84, 0.05), (0, 0, 0.1), WOOD, 6)
    for (x, y) in CORNERS:
        m.beam((x * 0.36, y * 0.36, 0.12), (x * 0.06, y * 0.06, 0.42), 0.085, WOOD_DARK)
        m.box((0.13, 0.13, 0.05), (x * 0.36, y * 0.36, 0.14), IRON, mat="iron", bevel=0.01)
    m.turned([(0.15, 0.36), (0.16, 0.42), (0.13, 0.48), (0.12, 0.52)], (0, 0, 0), IRON, seg=12, mat="iron")
    for i in range(3):
        m.tube([(0.4 + (i % 2) * 0.03, 0.4 - i * 0.05, 0.13), (0.42, 0.2 - i * 0.05, 0.6)], 0.014, "a8713f", seg=5, mat="wood")
        m.cone(0.028, 0, 0.08, (0.422, 0.18 - i * 0.05, 0.64), STEEL, seg=4, mat="steel", bevel=0, rot=(0.4, 0, 0))


TILT = math.radians(-12)


# The crossbow turns toward its target; it points along -Y with its nose up.
def ballista_part(m):
    m.at((0, 0, 0.62), rot=(TILT, 0, 0))
    m.box((0.17, 1.0, 0.1), (0, 0, 0), WOOD_LIGHT, mat="wood", bevel=0.018)
    m.box((0.06, 0.9, 0.05), (0, -0.02, 0.06), WOOD_DARK, mat="wood", bevel=0.006)
    for y in (-0.42, -0.12, 0.2, 0.44):
        m.box((0.185, 0.045, 0.115), (0, y, 0), IRON, mat="iron", bevel=0.008)
    # Bow head: iron frame, twisted cord bundles, two bent arms.
    m.box((0.46, 0.13, 0.05), (0, -0.33, 0.13), IRON, mat="iron", bevel=0.012)
    m.box((0.46, 0.13, 0.05), (0, -0.33, -0.05), IRON, mat="iron", bevel=0.012)
    for s in (-1, 1):
        m.cone(0.05, 0.05, 0.16, (s * 0.17, -0.33, 0.04), "d9c08a", seg=8, mat="thatch", bevel=0)
        m.tube([(s * 0.17, -0.33, 0.05), (s * 0.33, -0.32, 0.05), (s * 0.45, -0.24, 0.05), (s * 0.5, -0.13, 0.05)], [0.045, 0.04, 0.03, 0.02], WOOD, seg=7, mat="wood")
        m.cone(0.034, 0.034, 0.05, (s * 0.36, -0.305, 0.05), "d9a83c", seg=8, rot=(0, math.pi / 2, s * 0.4), mat="gold")
        m.tube([(s * 0.5, -0.13, 0.05), (s * 0.03, 0.2, 0.08)], 0.009, "efe8d8", seg=4)
        m.box((0.03, 0.3, 0.12), (s * 0.12, 0.34, -0.06), WOOD_DARK, mat="wood")
        # Winch handles.
        m.tube([(s * 0.1, 0.43, 0), (s * 0.2, 0.43, 0), (s * 0.2, 0.43, 0.13)], 0.014, "8a8e98", seg=5, mat="steel")
    m.at()


def ballista_bolt(m):
    m.at((0, 0, 0.62), rot=(TILT, 0, 0))
    m.tube([(0, 0.2, 0.105), (0, -0.56, 0.105)], 0.022, "a8713f", seg=6, mat="wood")
    m.cone(0.05, 0, 0.17, (0, -0.64, 0.105), "dfe3ea", seg=4, rot=(math.pi / 2, 0, 0), mat="steel", bevel=0)
    for a in (0.3, 2.4, 4.5):
        m.box((0.004, 0.14, 0.06), (math.sin(a) * 0.035, 0.13, 0.105 + math.cos(a) * 0.035), "c8483a", rot=(0, a, 0), mat="cloth", bevel=0)
    m.at()


moving("ballista", ballista_base, [("part", ballista_part, (0, 0, 0.55)), ("bolt", ballista_bolt, (0, 0, 0.55))])


def mortar_base(m):
    m.cone(0.48, 0.46, 0.12, (0, 0, 0.06), GREY_DARK, seg=16, mat="stone", bevel=0.02)
    for i in range(12):
        a = i * math.tau / 12
        if i in (8, 9):
            continue
        m.box((0.13, 0.21, 0.2), (math.cos(a) * 0.4, math.sin(a) * 0.4, 0.21), GREY, rot=(0, 0, a), mat="stone", bevel=0.02, vary=0.13)
    m.cone(0.33, 0.33, 0.03, (0, 0, 0.13), WOOD, seg=14, mat="wood")
    for (x, y, z) in ((-0.2, -0.38, 0.09), (-0.05, -0.44, 0.09), (-0.12, -0.41, 0.2)):
        m.ball(0.075, (x, y, z), "33363e", mat="iron")


# The barrel leans along -Y and turns toward where it lobs.
def mortar_part(m):
    for s in (-1, 1):
        m.slab([(-0.22, 0), (0.22, 0), (0.16, 0.16), (0.06, 0.3), (-0.06, 0.3), (-0.16, 0.16)], 0.07, (s * 0.24, 0, 0.15), WOOD_DARK, rot=(0, 0, math.pi / 2), mat="wood", bevel=0.012)
        m.cone(0.055, 0.055, 0.05, (s * 0.29, 0, 0.38), "d9a83c", seg=9, rot=(0, math.pi / 2, 0), mat="gold")
    m.turned([(0.0, -0.27), (0.12, -0.25), (0.2, -0.17), (0.215, -0.02), (0.205, 0.1), (0.2, 0.26), (0.235, 0.28), (0.24, 0.35), (0.215, 0.37), (0.15, 0.37), (0.14, 0.2), (0.0, 0.2)],
            (0, -0.02, 0.45), "4e525c", seg=16, rot=(math.radians(30), 0, 0), mat="iron")
    tilt = math.radians(30)
    m.cone(0.148, 0.148, 0.01, (0, -0.02 - math.sin(tilt) * 0.35, 0.45 + math.cos(tilt) * 0.35), "08080a", seg=16, rot=(tilt, 0, 0), bevel=0)
    for z in (-0.06, 0.13):
        m.turned([(0.2, z - 0.025), (0.228, z - 0.02), (0.228, z + 0.02), (0.2, z + 0.025)], (0, -0.02, 0.45), "d9a83c", seg=16, rot=(math.radians(30), 0, 0), mat="gold")


moving("mortar", mortar_base, [("part", mortar_part, (0, 0, 0.14))])


# ---- Shots in flight. They point along +Y, which is forward in the game. ----

@model("shot_arrow")
def shot_arrow(m):
    m.ground_shade = False
    m.tube([(0, -0.26, 0), (0, 0.22, 0)], 0.012, "e8d8b0", seg=5)
    m.cone(0.028, 0, 0.1, (0, 0.27, 0), "f0f2f6", seg=4, rot=(-math.pi / 2, 0, 0), mat="steel", bevel=0)
    for a in (0, math.pi / 2):
        m.box((0.07, 0.11, 0.005), (0, -0.21, 0), "f2ead8", rot=(0, a, 0), mat="cloth", bevel=0)


@model("shot_bolt")
def shot_bolt(m):
    m.ground_shade = False
    m.tube([(0, -0.42, 0), (0, 0.34, 0)], 0.026, "a8713f", seg=6, mat="wood")
    m.cone(0.06, 0, 0.2, (0, 0.44, 0), "f0f2f6", seg=4, rot=(-math.pi / 2, 0, 0), mat="steel", bevel=0)
    for a in (0.3, 2.4, 4.5):
        m.box((0.006, 0.17, 0.08), (math.sin(a) * 0.045, -0.33, math.cos(a) * 0.045), "c8483a", rot=(0, a, 0), mat="cloth", bevel=0)


@model("shot_shell")
def shot_shell(m):
    m.ground_shade = False
    m.ball(0.12, (0, 0, 0), "3a3d45", mat="iron")
    m.cone(0.04, 0.03, 0.05, (0, 0, 0.12), "d9a83c", seg=7, mat="gold", bevel=0)
    m.ball(0.035, (0, 0, 0.17), "ffb03a", mat="glow", fine=1)


@model("load_wood")
def load_wood(m):
    m.ground_shade = False
    for (x, z) in ((-0.045, 0), (0.045, 0), (0, 0.075)):
        m.log((x, -0.24, z), (x, 0.24, z), 0.045, "7a5230", seg=7)
