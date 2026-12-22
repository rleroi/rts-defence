"""Trees, stumps, small things on the ground, crags and deposits."""

import math

from .buildings import ORE, ORE_LIGHT, PALE, PALE_LIGHT, PALE_SHADE
from .defences import CUT
from .kit import model


def fir(m, tall, wide, layers, dark, light, lean=0.0):
    m.on("plant")
    m.tube([(0, 0, 0), (lean * 0.3, 0, tall * 0.4), (lean, 0, tall * 0.92)], [wide * 0.17, wide * 0.11, 0.015], "5a412c", seg=7, mat="bark")
    for i in range(4):
        a = i * math.pi / 2 + 0.4
        m.tube([(0, 0, 0.07), (math.cos(a) * wide * 0.3, math.sin(a) * wide * 0.3, 0.0)], [wide * 0.08, 0.012], "5a412c", seg=5, mat="bark")
    for i in range(layers):
        t = i / (layers - 1)
        z = tall * (0.17 + 0.64 * t)
        r = wide * (1.0 - t) ** 0.85 + wide * 0.17
        color = light if i % 2 else dark
        m.boughs((lean * z / tall, 0, z), r, tall * (0.27 - 0.06 * t), color, points=9 - int(t * 3), droop=r * 0.22)


@model("tree")
def tree(m):
    fir(m, 1.95, 0.5, 6, "3a5630", "4c6b3a")


@model("tree_c")
def tree_c(m):
    fir(m, 2.35, 0.42, 7, "344e30", "446238", lean=0.05)


@model("tree_b")
def tree_b(m):
    m.on("plant")
    # An old broad tree: bent trunk, three limbs, heavy masses of leaves.
    bark = "6a4e36"
    m.tube([(0, 0, 0), (0.03, 0, 0.3), (-0.02, 0.02, 0.62)], [0.11, 0.075, 0.06], bark, seg=8, mat="bark")
    for i in range(4):
        a = i * 1.7
        m.tube([(0, 0, 0.09), (math.cos(a) * 0.17, math.sin(a) * 0.17, 0.0)], [0.055, 0.012], bark, seg=5, mat="bark")
    for (x, y, z) in ((0.24, 0.08, 0.95), (-0.24, -0.06, 0.98), (0.02, -0.2, 0.9)):
        m.tube([(-0.01, 0.01, 0.52), (x * 0.6, y * 0.6, 0.74), (x, y, z)], [0.055, 0.04, 0.02], bark, seg=6, mat="bark")
    for (x, y, z, r, color) in ((0.0, 0.04, 1.3, 0.27, "5f7d38"), (0.16, -0.12, 1.16, 0.23, "567434"), (-0.18, 0.02, 1.16, 0.24, "506e33"), (0.05, 0.22, 1.12, 0.24, "4a672f"),
            (0.33, 0.06, 0.97, 0.21, "4a672f"), (-0.34, -0.05, 0.98, 0.21, "4d6b31"), (0.06, -0.3, 0.95, 0.21, "587636"), (-0.17, -0.22, 0.9, 0.18, "445f2b"), (0.2, 0.28, 0.9, 0.19, "445f2b"), (-0.18, 0.28, 0.92, 0.19, "3f5a29")):
        m.clump(r, (x, y, z), color, rough=0.34)


@model("stump")
def stump(m):
    m.turned([(0.17, 0.0), (0.125, 0.05), (0.11, 0.17)], (0, 0, 0), "6a4e36", seg=10, mat="bark")
    m.cone(0.1, 0.1, 0.012, (0, 0, 0.176), CUT, seg=10, bevel=0)
    for r in (0.07, 0.035):
        m.turned([(r - 0.006, 0.182), (r, 0.186), (r + 0.006, 0.182)], (0, 0, 0), "b08850", seg=10)
    for i in range(5):
        a = i * 1.3
        m.tube([(math.cos(a) * 0.08, math.sin(a) * 0.08, 0.06), (math.cos(a) * 0.22, math.sin(a) * 0.22, 0.0)], [0.04, 0.01], "6a4e36", seg=5, mat="bark")
    m.box((0.09, 0.03, 0.02), (0.19, -0.1, 0.012), CUT, rot=(0, 0, 0.6), mat="wood")


def blade(m, x, y, tall, lean, turn, color, wide=0.022):
    dx, dy = math.cos(turn) * lean, math.sin(turn) * lean
    m.tube([(x, y, 0), (x + dx * 0.4, y + dy * 0.4, tall * 0.6), (x + dx, y + dy, tall)], [wide, wide * 0.7, 0.002], color, seg=3, mat="leaf", flat=0.4)


@model("scatter_tuft")
def tuft(m):
    m.on("plant")
    for i in range(9):
        a = i * 2.4
        r = 0.035 + 0.05 * (i % 3) / 2
        blade(m, math.cos(a) * r, math.sin(a) * r, 0.13 + 0.09 * ((i * 5) % 4) / 3, 0.07 + r * 0.6, a, ("7a9a3c", "688a34", "8caa48", "9aa850")[i % 4])


@model("scatter_flowers")
def flowers(m):
    m.on("plant")
    for i in range(5):
        a = i * 2.4
        r = 0.05 + 0.04 * (i % 3)
        x, y = math.cos(a) * r, math.sin(a) * r
        tall = 0.12 + 0.03 * (i % 3)
        blade(m, x, y, tall, 0.02, a, "6a8a38", 0.01)
        blade(m, x, y, tall * 0.7, 0.07, a + 1.5, "7a9a3c")
        m.cone(0.012, 0.034, 0.02, (x + math.cos(a) * 0.02, y + math.sin(a) * 0.02, tall), ("f2efe0", "f0d050", "f2efe0", "c86aa8")[i % 4], seg=6, bevel=0)


@model("scatter_stone")
def stone(m):
    m.rock(0.15, (0, 0, 0.03), "8d8a82", squash=(1.3, 1.0, 0.6), cuts=9, bevel=0)
    m.rock(0.09, (0.21, 0.09, 0.01), "9a968c", squash=(1, 1.1, 0.75), cuts=6, bevel=0)
    m.rock(0.06, (-0.13, -0.13, 0.02), "7e7b73", cuts=5, bevel=0)
    m.rock(0.04, (0.1, -0.15, 0.01), "8d8a82", cuts=5, bevel=0)


@model("scatter_bush")
def bush(m):
    m.on("plant")
    m.clump(0.19, (0, 0, 0.13), "4a7434", fine=2)
    m.clump(0.13, (0.17, 0.05, 0.1), "588440", fine=1)
    m.clump(0.12, (-0.14, 0.09, 0.09), "406a30", fine=1)
    for i in range(7):
        a = i * 2.4
        m.ball(0.018, (math.cos(a) * 0.13, math.sin(a) * 0.12, 0.23 - 0.03 * (i % 3)), "d0402e", mat="wet", fine=1)


@model("scatter_crag")
def crag(m):
    # Broken rock with moss and a little grass, to lie at the foot of cliffs.
    m.rock(0.32, (0, 0, 0.13), "7f7c76", squash=(1.05, 0.9, 1.05), cuts=14, rough=0.3, bevel=0.05)
    m.rock(0.2, (0.3, 0.1, 0.07), "8b8881", squash=(1, 1, 0.95), cuts=9)
    m.rock(0.15, (-0.27, -0.14, 0.05), "74716b", cuts=8)
    m.rock(0.08, (0.14, -0.29, 0.03), "8b8881", cuts=6)
    m.clump(0.08, (-0.1, 0.02, 0.38), "5f7e38", squash=(1.2, 1.1, 0.4), fine=1)
    m.on("plant")
    for i in range(6):
        blade(m, 0.2 + 0.04 * (i % 3), -0.16 + 0.03 * i, 0.14, 0.05, i * 1.7, "7a9a3c")


@model("site_stone")
def site_stone(m):
    # Pale blocks, already half quarried: nothing like the crags of the map. The view spreads it over the whole site.
    m.box((0.94, 0.94, 0.05), (0, 0, 0.025), "a8a498", mat="stone", bevel=0.02)
    for (x, y, z, w, d, h, t, color) in ((-0.17, 0.16, 0.05, 0.46, 0.4, 0.36, 0.1, PALE), (0.25, 0.2, 0.05, 0.36, 0.34, 0.28, -0.18, PALE_SHADE), (0.05, -0.22, 0.05, 0.42, 0.3, 0.24, 0.28, PALE_LIGHT),
            (-0.08, 0.14, 0.41, 0.3, 0.28, 0.24, -0.3, PALE_LIGHT), (0.2, 0.12, 0.33, 0.22, 0.2, 0.17, 0.5, PALE), (-0.33, -0.27, 0.05, 0.18, 0.16, 0.13, 0.7, PALE_SHADE)):
        m.box((w, d, h), (x, y, z + h / 2), color, rot=(0, 0, t), mat="stone", bevel=0.022, wobble=0.012)
    for i in range(9):
        a = i * 2.4
        m.rock(0.04 + 0.015 * (i % 3), (math.cos(a) * 0.4, math.sin(a) * 0.4, 0.06), PALE, cuts=5)
    for (x, z) in ((-0.28, 0.2), (-0.16, 0.2), (-0.04, 0.2)):
        # Wedges driven in along a split line.
        m.box((0.02, 0.05, 0.03), (x, -0.05, z + 0.05), "5d6068", rot=(0, 0, 0.1), mat="iron", bevel=0)


@model("site_iron")
def site_iron(m):
    for (x, y, z, r) in ((-0.12, 0.12, 0.13, 0.34), (0.22, 0.05, 0.08, 0.26), (-0.05, -0.22, 0.06, 0.23), (0.02, 0.08, 0.36, 0.2)):
        m.rock(r, (x, y, z), "4c403b", cuts=11, rough=0.3, bevel=0.06)
    for (x, y, z, r, color) in ((0.2, -0.14, 0.27, 0.11, ORE), (-0.28, -0.05, 0.3, 0.1, ORE_LIGHT), (0.1, 0.2, 0.42, 0.1, ORE), (-0.1, -0.04, 0.5, 0.09, ORE_LIGHT),
            (-0.3, -0.3, 0.08, 0.09, ORE), (0.38, 0.24, 0.08, 0.09, ORE_LIGHT), (0.12, -0.38, 0.07, 0.08, ORE), (0.36, -0.1, 0.18, 0.07, ORE_LIGHT)):
        m.rock(r, (x, y, z), color, cuts=6, mat="iron")
    for (x, y, z) in ((0.02, -0.1, 0.42), (-0.2, 0.0, 0.4), (0.28, -0.05, 0.3)):
        m.rock(0.035, (x, y, z), "dfe3ea", mat="steel", cuts=5)
