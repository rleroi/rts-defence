"""Shapes, paint and export for the placeholder models (runs inside Blender).

A Model is one mesh with one surface. Every shape gets bevelled edges, and
three things are stored per face corner for assets/placeholder/
placeholder_model.gdshader:

  Color     paint, with baked shade in corners and light on worn edges
  UV 0      (limb, material): numbers from LIMBS and MATERIALS below
  UV 1      where the limb turns: (y, z) for limbs that swing back and forth,
            (x, z) for wings and wheels seen from the front, (x, y) for others

Blender axes: X right, Y away, Z up. People face +Y, which is -Z in the game.
Keep LIMBS and MATERIALS in step with the shader.
"""

import math
import os
import random

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

LIMBS = {
    "body": 0, "leg_l": 1, "leg_r": 2, "arm_l": 3, "arm_r": 4, "head": 5, "cape": 6,
    "wing_l": 7, "wing_r": 8, "legs_a": 9, "legs_b": 10, "wheel": 11, "ram": 12, "tail": 13,
    "belly": 14, "flag": 15, "plant": 16, "smoke": 17, "flame": 18, "still": 19,
}
MATERIALS = {
    "plain": 0, "stone": 1, "wood": 2, "iron": 3, "steel": 4, "roof": 5, "cloth": 6, "skin": 7,
    "leaf": 8, "glow": 9, "thatch": 10, "leather": 11, "gold": 12, "bark": 13, "plaster": 14, "wet": 15, "rock": 16,
    # Bark on lying trunks: the grooves run along X or Y instead of up.
    "bark_x": 17, "bark_y": 18,
}

OUT = ""
collection = None
exported = []
only = set()


def setup(root, collection_name, names):
    """Empties our own collection (nothing else in the scene) and sets the output folder."""
    global OUT, collection
    OUT = os.path.join(root, "assets", "placeholder")
    only.update(names)
    collection = bpy.data.collections.get(collection_name)
    if collection is None:
        collection = bpy.data.collections.new(collection_name)
        bpy.context.scene.collection.children.link(collection)
    for old in list(collection.objects):
        old_mesh = old.data
        bpy.data.objects.remove(old)
        if old_mesh.users == 0:
            bpy.data.meshes.remove(old_mesh)


def paint_material():
    name = "placeholder_paint"
    found = bpy.data.materials.get(name)
    if found is not None:
        return found
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    tree = made.node_tree
    shader = tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = 0.85
    colors = tree.nodes.new("ShaderNodeVertexColor")
    colors.layer_name = "Color"
    tree.links.new(colors.outputs["Color"], shader.inputs["Base Color"])
    return made


def linear(hex_color):
    return [(int(hex_color[i:i + 2], 16) / 255.0) ** 2.2 for i in (0, 2, 4)] + [1.0]


def use_colors(data):
    data.color_attributes.active_color = data.color_attributes["Color"]
    data.color_attributes.render_color_index = data.color_attributes.find("Color")


def euler(rot):
    return Euler(rot).to_matrix().to_4x4()


class Model:
    def __init__(self, name, seed=1):
        self.name = name
        self.mesh = bmesh.new()
        self.color = self.mesh.loops.layers.float_color.new("Color")
        self.uv_a = self.mesh.loops.layers.uv.new("UVMap")
        self.uv_b = self.mesh.loops.layers.uv.new("Pivot")
        self.edge = self.mesh.faces.layers.float.new("edge")
        # Shapes are laid down relative to this point: a moving part is exported with its pivot here.
        self.origin = Vector((0.0, 0.0, 0.0))
        self.frame = Matrix.Identity(4)
        self.limb = "body"
        self.pivot = (0.0, 0.0)
        self.random = random.Random(seed)
        self.ground_shade = True
        # Masses of leaves are shaded round, all else keeps its edges.
        self.leafy = name in ("tree_b", "scatter_bush")
        # How dark the deepest corners get.
        self.darkest = 0.52 if name.startswith(("enemy", "worker")) else 0.34

    # ---- Where shapes go -------------------------------------------------

    def on(self, limb, pivot=(0.0, 0.0)):
        """The shapes that follow belong to this limb, turning at this point."""
        self.limb = limb
        self.pivot = pivot
        return self

    def at(self, place=(0, 0, 0), rot=(0, 0, 0), scale=1.0):
        """Shapes that follow are laid down in this frame. at() goes back to the model's own."""
        self.frame = Matrix.Translation(Vector(place)) @ euler(rot) @ Matrix.Scale(scale, 4)
        return self

    # ---- Taking a finished shape in --------------------------------------

    def _take(self, shape, color, mat, vary=0.07, tint=None):
        """Moves a shape (own bmesh, faces tagged where bevelled) into the model."""
        shape.transform(Matrix.Translation(-self.origin) @ self.frame)
        value = linear(color)
        worth = 1.0 + self.random.uniform(-vary, vary)
        warm = self.random.uniform(-vary, vary) * 0.35
        value = [value[0] * worth * (1 + warm), value[1] * worth, value[2] * worth * (1 - warm), 1.0]
        verts = [self.mesh.verts.new(v.co) for v in shape.verts]
        shape.verts.index_update()
        limb = LIMBS[self.limb]
        material = MATERIALS[mat]
        for face in shape.faces:
            try:
                made = self.mesh.faces.new([verts[v.index] for v in face.verts])
            except ValueError:
                continue
            made[self.edge] = 1.0 if face.tag else 0.0
            for loop in made.loops:
                paint = tint(loop.vert.co) if tint else 1.0
                loop[self.color] = [min(c * paint, 1.0) for c in value[:3]] + [1.0]
                # glTF counts V from the top: stored turned round, so it arrives as written.
                loop[self.uv_a].uv = (limb, 1.0 - material)
                loop[self.uv_b].uv = (self.pivot[0], 1.0 - self.pivot[1])
        shape.free()

    @staticmethod
    def _bevel(shape, width, angle=0.6):
        """Rounds every sharp edge; the new faces are tagged as worn edges."""
        if width <= 0.0:
            return
        sharp = [e for e in shape.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > angle]
        if not sharp:
            return
        for face in shape.faces:
            face.tag = False
        made = bmesh.ops.bevel(shape, geom=sharp, offset=width, offset_type='OFFSET', segments=1,
                profile=0.6, affect='EDGES', clamp_overlap=True)
        for face in made["faces"]:
            face.tag = True

    # ---- Shapes ----------------------------------------------------------

    def box(self, size, at, color, rot=(0, 0, 0), mat="plain", bevel=None, taper=(1.0, 1.0), wobble=0.0, vary=0.07):
        """A block; taper scales its top, wobble knocks its corners about (hewn stone, rough timber)."""
        shape = bmesh.new()
        bmesh.ops.create_cube(shape, size=1.0)
        for v in shape.verts:
            if v.co.z > 0:
                v.co.x *= taper[0]
                v.co.y *= taper[1]
            v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
            if wobble:
                v.co += Vector([self.random.uniform(-wobble, wobble) for _ in range(3)])
        self._bevel(shape, min(size) * 0.14 if bevel is None else bevel)
        shape.transform(Matrix.Translation(Vector(at)) @ euler(rot))
        self._take(shape, color, mat, vary)

    def cone(self, radius_bottom, radius_top, depth, at, color, seg=10, rot=(0, 0, 0), spin=0.0, mat="plain", bevel=None, vary=0.07):
        shape = bmesh.new()
        bmesh.ops.create_cone(shape, cap_ends=True, cap_tris=False, segments=seg,
                radius1=radius_bottom, radius2=radius_top, depth=depth, matrix=Matrix.Rotation(spin, 4, 'Z'))
        width = min(max(radius_bottom, radius_top) * 0.12, depth * 0.2) if bevel is None else bevel
        self._bevel(shape, width, 0.9 if seg > 5 else 0.6)
        shape.transform(Matrix.Translation(Vector(at)) @ euler(rot))
        self._take(shape, color, mat, vary)

    def ball(self, radius, at, color, squash=(1.0, 1.0, 1.0), rot=(0, 0, 0), mat="plain", fine=2, vary=0.07):
        shape = bmesh.new()
        bmesh.ops.create_icosphere(shape, subdivisions=fine, radius=radius)
        shape.transform(Matrix.Translation(Vector(at)) @ euler(rot) @ Matrix.Diagonal((*squash, 1.0)))
        self._take(shape, color, mat, vary)

    def rock(self, radius, at, color, squash=(1.0, 1.0, 1.0), rot=(0, 0, 0), mat="rock", rough=0.28, cuts=7, bevel=0.1, vary=0.08):
        """A boulder with flat broken faces: a ball with slices taken off."""
        shape = bmesh.new()
        bmesh.ops.create_icosphere(shape, subdivisions=2, radius=radius)
        for _ in range(cuts):
            way = Vector([self.random.gauss(0, 1) for _ in range(3)]).normalized()
            deep = radius * (1.0 - self.random.uniform(rough * 0.4, rough * 1.3))
            cut = bmesh.ops.bisect_plane(shape, geom=shape.verts[:] + shape.edges[:] + shape.faces[:],
                    plane_co=way * deep, plane_no=way, clear_outer=True)
            rim = [e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
            if len(rim) >= 3:
                bmesh.ops.contextual_create(shape, geom=rim)
        bmesh.ops.dissolve_limit(shape, angle_limit=0.3, verts=shape.verts[:], edges=shape.edges[:])
        self._bevel(shape, radius * bevel, 0.45)
        shape.transform(Matrix.Translation(Vector(at)) @ euler(rot) @ Matrix.Diagonal((*squash, 1.0)))
        self._take(shape, color, mat, vary)

    def turned(self, profile, at, color, seg=14, rot=(0, 0, 0), mat="plain", vary=0.07, arc=0.0):
        """A shape turned on a lathe. profile: [(radius, height)] from the bottom up."""
        shape = bmesh.new()
        rings = []
        for (radius, height) in profile:
            if radius <= 0.0005:
                rings.append([shape.verts.new((0, 0, height))])
            else:
                rings.append([shape.verts.new((math.cos(i * math.tau / seg) * radius, math.sin(i * math.tau / seg) * radius, height)) for i in range(seg)])
        for low, high in zip(rings, rings[1:]):
            for i in range(seg):
                j = (i + 1) % seg
                corners = [low[i % len(low)], low[j % len(low)], high[j % len(high)], high[i % len(high)]]
                corners = [c for n, c in enumerate(corners) if c not in corners[:n]]
                if len(corners) >= 3:
                    shape.faces.new(corners)
        for ring, turn in ((rings[0], True), (rings[-1], False)):
            if len(ring) > 2:
                shape.faces.new(list(reversed(ring)) if turn else ring)
        shape.transform(Matrix.Translation(Vector(at)) @ euler(rot))
        self._take(shape, color, mat, vary)

    def tube(self, points, radii, color, seg=7, mat="plain", flat=1.0, vary=0.07, point=False):
        """A limb, horn, rope or branch swept along points. flat squashes it across."""
        points = [Vector(p) for p in points]
        if not isinstance(radii, (list, tuple)):
            radii = [radii] * len(points)
        shape = bmesh.new()
        rings = []
        side = None
        for i, place in enumerate(points):
            way = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
            if side is None:
                side = way.cross(Vector((0, 0, 1)) if abs(way.z) < 0.9 else Vector((0, 1, 0))).normalized()
            side = (side - way * side.dot(way)).normalized()
            up = way.cross(side)
            rings.append([shape.verts.new(place + (side * math.cos(k * math.tau / seg) + up * math.sin(k * math.tau / seg) * flat) * max(radii[i], 0.0008)) for k in range(seg)])
        for low, high in zip(rings, rings[1:]):
            for k in range(seg):
                shape.faces.new((low[k], low[(k + 1) % seg], high[(k + 1) % seg], high[k]))
        # Rounded ends.
        for ring, end, back in ((rings[0], points[0], points[0] - points[1]), (rings[-1], points[-1], points[-1] - points[-2])):
            radius = radii[0] if ring is rings[0] else radii[-1]
            tip = shape.verts.new(end + back.normalized() * radius * (1.6 if point else 0.55))
            for k in range(seg):
                shape.faces.new((ring[k], ring[(k + 1) % seg], tip))
        bmesh.ops.recalc_face_normals(shape, faces=shape.faces[:])
        self._take(shape, color, mat, vary)

    def slab(self, outline, thick, at, color, rot=(0, 0, 0), mat="plain", bevel=None, bend=0.0, vary=0.07, sharp=False):
        """A flat shape cut from an outline of (x, z) points, thick along Y. sharp thins its rim to a blade."""
        shape = bmesh.new()
        front = [shape.verts.new((x, -thick / 2, z)) for (x, z) in outline]
        back = [shape.verts.new((x, thick / 2, z)) for (x, z) in outline]
        count = len(outline)
        shape.faces.new(front)
        shape.faces.new(list(reversed(back)))
        for i in range(count):
            j = (i + 1) % count
            shape.faces.new((front[j], front[i], back[i], back[j]))
        bmesh.ops.recalc_face_normals(shape, faces=shape.faces[:])
        if sharp:
            self._bevel(shape, thick * 0.45)
        else:
            self._bevel(shape, thick * 0.2 if bevel is None else bevel)
        if bend:
            for v in shape.verts:
                v.co.y += bend * v.co.x * v.co.x
        shape.transform(Matrix.Translation(Vector(at)) @ euler(rot))
        self._take(shape, color, mat, vary)

    def sheet(self, width, height, at, color, rot=(0, 0, 0), mat="cloth", across=3, down=5, sag=0.0, wave=0.0, flare=1.0, thick=0.012, ragged=0.0, vary=0.05):
        """Cloth hanging from its top edge: at is the middle of that edge, it hangs down in the XZ plane."""
        shape = bmesh.new()
        def place(i, k, y):
            u, v = i / across - 0.5, k / down
            wide = width * (1.0 + (flare - 1.0) * v)
            drop = height * v
            if k == down and ragged:
                drop -= ragged * ((i * 7) % 3) * 0.5
            return (u * wide, y + sag * v * v + wave * math.sin(u * 9.0) * v, -drop)
        rows = [[[shape.verts.new(place(i, k, y)) for i in range(across + 1)] for k in range(down + 1)] for y in (-thick / 2, thick / 2)]
        for side, turn in ((0, False), (1, True)):
            for k in range(down):
                for i in range(across):
                    corners = [rows[side][k][i], rows[side][k + 1][i], rows[side][k + 1][i + 1], rows[side][k][i + 1]]
                    shape.faces.new(list(reversed(corners)) if turn else corners)
        rim = [(k, 0) for k in range(down)] + [(down, i) for i in range(across)] + [(k, across) for k in range(down, 0, -1)] + [(0, i) for i in range(across, 0, -1)]
        for (a, b) in zip(rim, rim[1:] + rim[:1]):
            shape.faces.new((rows[0][a[0]][a[1]], rows[1][a[0]][a[1]], rows[1][b[0]][b[1]], rows[0][b[0]][b[1]]))
        bmesh.ops.recalc_face_normals(shape, faces=shape.faces[:])
        shape.transform(Matrix.Translation(Vector(at)) @ euler(rot))
        self._take(shape, color, mat, vary)

    def boughs(self, at, radius, tall, color, points=9, droop=0.12, mat="leaf", inner=0.62):
        """One skirt of a fir: a cone whose rim is cut into drooping branches."""
        shape = bmesh.new()
        count = points * 2
        spin = self.random.uniform(0, math.tau)
        top = shape.verts.new((0, 0, tall))
        hollow = shape.verts.new((0, 0, tall * 0.35))
        rim, middle = [], []
        for i in range(count):
            a = spin + i * math.tau / count
            out = i % 2 == 0
            r = radius * (self.random.uniform(0.86, 1.1) if out else inner * self.random.uniform(0.9, 1.1))
            z = -droop * self.random.uniform(0.6, 1.3) if out else tall * 0.08
            rim.append(shape.verts.new((math.cos(a) * r, math.sin(a) * r, z)))
            middle.append(shape.verts.new((math.cos(a) * r * 0.5, math.sin(a) * r * 0.5, tall * (0.5 if out else 0.42))))
        for i in range(count):
            j = (i + 1) % count
            shape.faces.new((middle[i], middle[j], top))
            shape.faces.new((rim[i], rim[j], middle[j], middle[i]))
            shape.faces.new((rim[j], rim[i], hollow))
        shape.transform(Matrix.Translation(Vector(at)))
        # Light tips, dark heart.
        self._take(shape, color, mat, 0.08, tint=lambda co: 0.62 + 0.75 * min(math.hypot(co.x - at[0], co.y - at[1]) / radius, 1.0))

    def clump(self, radius, at, color, squash=(1.0, 1.0, 0.85), fine=2, rough=0.24, mat="leaf"):
        """A knobbly mass of leaves, light on top."""
        shape = bmesh.new()
        bmesh.ops.create_icosphere(shape, subdivisions=fine, radius=1.0)
        off = Vector((self.random.uniform(0, 50), 0, 0))
        for v in shape.verts:
            v.co *= 1.0 + rough * noise.noise(v.co * 2.3 + off) * 1.6 + self.random.uniform(-rough, rough) * 0.25
        low = at[2] - radius * squash[2]
        shape.transform(Matrix.Translation(Vector(at)) @ Matrix.Diagonal((squash[0] * radius, squash[1] * radius, squash[2] * radius, 1.0)))
        self._take(shape, color, mat, 0.08, tint=lambda co: 0.6 + 0.7 * min(max((co.z - low) / (2 * radius * squash[2]), 0), 1))

    # ---- Things made of shapes -------------------------------------------

    def log(self, start, end, radius, color, cut="dcb878", seg=8, mat="bark"):
        """A trunk or beam from one point to another with pale sawn ends."""
        start, end = Vector(start), Vector(end)
        way = end - start
        turn = Vector((0, 0, 1)).rotation_difference(way).to_euler()
        middle = (start + end) / 2
        if mat == "bark" and abs(way.z) < max(abs(way.x), abs(way.y)):
            mat = "bark_x" if abs(way.x) > abs(way.y) else "bark_y"
        self.cone(radius, radius * 0.94, way.length, middle, color, seg=seg, rot=turn, mat=mat, bevel=radius * 0.15)
        for tip in (start, end):
            self.cone(radius * 0.8, radius * 0.8, 0.006, tip + (tip - middle).normalized() * 0.002, cut, seg=seg, rot=turn, mat="plain", bevel=0)

    def beam(self, start, end, thick, color, mat="wood", deep=None):
        """A squared timber from one point to another."""
        start, end = Vector(start), Vector(end)
        way = end - start
        self.box((thick, deep or thick, way.length), (start + end) / 2, color, rot=way.to_track_quat('Z', 'Y').to_euler(), mat=mat)

    def planks(self, size, at, color, count, rot=(0, 0, 0), along="y", mat="wood", gap=0.12, uneven=0.0):
        """A floor or wall of separate boards filling size, laid side by side."""
        turn = euler(rot)
        across = size[0] if along == "y" else size[1]
        step = across / count
        for i in range(count):
            shift = -across / 2 + step * (i + 0.5)
            board = (step * (1 - gap), size[1], size[2]) if along == "y" else (size[0], step * (1 - gap), size[2])
            place = Vector((shift, 0, 0) if along == "y" else (0, shift, 0))
            place.z += self.random.uniform(-uneven, uneven)
            self.box(board, Vector(at) + turn @ place, color, rot=rot, mat=mat, bevel=min(board) * 0.16, vary=0.13)

    def rivet(self, at, radius=0.014, color="9a9ea8"):
        self.ball(radius, at, color, fine=1, mat="steel")

    def merlons(self, half_x, half_y, base, color, size=(0.14, 0.1, 0.15), step=0.24, at=(0, 0), mat="stone"):
        """Battlements round a rectangle."""
        for (reach, other, turned) in ((half_x, half_y, False), (half_y, half_x, True)):
            count = max(int(round(2 * reach / step)), 1)
            for i in range(count + 1):
                along = -reach + 2 * reach * i / count
                if turned and i in (0, count):
                    continue
                for side in (-1, 1):
                    place = (along, side * other) if not turned else (side * other, along)
                    shape = size if not turned else (size[1], size[0], size[2])
                    self.box(shape, (at[0] + place[0], at[1] + place[1], base + size[2] / 2), color, mat=mat, taper=(0.92, 0.92), bevel=0.016)

    def stones(self, half_x, half_y, bottom, top, color, at=(0, 0), tall=0.17, long=0.3, share=0.55, proud=0.022, mat="stone", taper=0.0, sides="nesw"):
        """Single cut stones standing a little proud of a wall's four faces, in courses."""
        rows = max(int(round((top - bottom) / tall)), 1)
        height = (top - bottom) / rows
        for (name, reach, other, turned, side) in (("n", half_x, half_y, False, 1), ("s", half_x, half_y, False, -1), ("e", half_y, half_x, True, 1), ("w", half_y, half_x, True, -1)):
            if name not in sides:
                continue
            count = max(int(round(2 * reach / long)), 1)
            width = 2 * reach / count
            for row in range(rows):
                z = bottom + height * (row + 0.5)
                lean = 1.0 - taper * (z - bottom) / max(top - bottom, 0.001)
                for i in range(count + 1):
                    if self.random.random() > share:
                        continue
                    low = max(-reach + width * (i - 0.5 * (row % 2)), -reach)
                    high = min(-reach + width * (i + 1 - 0.5 * (row % 2)), reach)
                    if high - low < 0.06:
                        continue
                    along, out = (low + high) / 2 * lean, side * other * lean
                    deep = 0.05 + self.random.uniform(0, 0.02)
                    size = (high - low - 0.014, deep, height - 0.014)
                    self.box(size if not turned else (size[1], size[0], size[2]),
                            (at[0] + (along if not turned else out), at[1] + (out if not turned else along), z), color, mat=mat, bevel=0.013, vary=0.13)

    def torch(self, at, way=(0, -1), size=1.0):
        """A burning torch on an iron bracket, leaning away from its wall."""
        x, y, z = at
        dx, dy = way[0] * 0.07 * size, way[1] * 0.07 * size
        self.box((0.03, 0.03, 0.07 * size), (x, y, z), "33363e", mat="iron", bevel=0.004)
        self.tube([(x, y, z - 0.02), (x + dx, y + dy, z + 0.09 * size)], [0.012 * size, 0.02 * size], "5a3d24", seg=5, mat="wood")
        self.cone(0.022 * size, 0.036 * size, 0.04 * size, (x + dx, y + dy, z + 0.1 * size), "33363e", seg=7, mat="iron", bevel=0)
        self.flame((x + dx, y + dy, z + 0.105 * size), 0.036 * size, 0.15 * size)

    def banner(self, at, width, height, color="2f5fb8", way=(0, -1), sign="f0ead8"):
        """A long banner hanging from a pole on a wall, with a pale tower on it."""
        turn = math.atan2(way[0], -way[1])
        keep = self.frame
        self.frame = keep @ Matrix.Translation(Vector(at)) @ euler((0, 0, turn))
        self.tube([(-width * 0.62, -0.03, 0.01), (width * 0.62, -0.03, 0.01)], 0.012, "5a3d24", seg=5, mat="wood")
        for side in (-1, 1):
            self.ball(0.018, (side * width * 0.64, -0.03, 0.01), "d9b23c", mat="gold", fine=1)
        self.slab([(-width / 2, 0), (width / 2, 0), (width / 2, -height * 0.84), (0, -height), (-width / 2, -height * 0.84)], 0.014, (0, -0.032, 0), color, mat="cloth", bevel=0.003)
        for side in (-1, 1):
            self.box((width * 0.07, 0.008, height * 0.82), (side * width * 0.43, -0.041, -height * 0.42), "d9b23c", mat="gold", bevel=0)
        if sign:
            c = -height * 0.42
            self.slab([(-width * 0.2, c - width * 0.26), (width * 0.2, c - width * 0.26), (width * 0.15, c + width * 0.08), (width * 0.24, c + width * 0.3), (width * 0.08, c + width * 0.3), (width * 0.08, c + width * 0.18),
                    (-width * 0.08, c + width * 0.18), (-width * 0.08, c + width * 0.3), (-width * 0.24, c + width * 0.3), (-width * 0.15, c + width * 0.08)], 0.008, (0, -0.043, 0), sign, mat="cloth", bevel=0)
        self.frame = keep

    def quoins(self, half_x, half_y, bottom, top, color, at=(0, 0), size=0.13, mat="stone"):
        """Larger corner stones up the corners of a wall, in turn long and short."""
        count = max(int((top - bottom) / 0.13), 1)
        tall = (top - bottom) / count
        for i in range(count):
            long = i % 2 == 0
            for sx in (-1, 1):
                for sy in (-1, 1):
                    wide = (size * 1.5, size) if long else (size, size * 1.5)
                    self.box((wide[0], wide[1], tall * 0.94), (at[0] + sx * (half_x - wide[0] / 2 + 0.018), at[1] + sy * (half_y - wide[1] / 2 + 0.018), bottom + tall * (i + 0.5)), color, mat=mat, bevel=0.014, vary=0.1)

    def gable(self, length, width, rise, at, color, turn=0.0, over=0.08, rows=4, thick=0.035, mat="roof", ends="d8c7a0"):
        """A pitched roof with overlapping rows of tiles; the ridge runs along X before turning."""
        keep = self.frame
        self.frame = keep @ Matrix.Translation(Vector(at)) @ euler((0, 0, turn))
        half = width / 2
        slope = math.atan2(rise, half)
        run = math.hypot(rise, half) + over
        for side in (-1, 1):
            for row in range(rows):
                start = run * row / rows
                deep = run / rows * 1.18
                middle = start + deep / 2 - run / rows * 0.09
                y = side * math.cos(slope) * middle
                z = rise - math.sin(slope) * middle + thick * 0.5
                self.box((length + over * 2, deep, thick), (0, y, z), color, rot=(side * -(slope - 0.07), 0, 0), mat=mat, bevel=0.012, vary=0.1)
        self.tube([(-length / 2 - over, 0, rise + thick), (length / 2 + over, 0, rise + thick)], 0.04, color, seg=7, mat="plain")
        if ends:
            for side in (-1, 1):
                self.slab([(-half, 0), (half, 0), (0, rise)], 0.05, (side * (length / 2 - 0.025), 0, 0), ends, rot=(0, 0, math.pi / 2), mat="plaster", bevel=0.004)
        self.frame = keep

    def spire(self, radius, tall, at, color, seg=12, rows=5, mat="roof"):
        """A cone roof in overlapping rows, flaring a little at the eaves."""
        for row in range(rows):
            low, high = row / rows, (row + 1) / rows
            wide = radius * (1 - low) ** 0.92 + 0.012
            narrow = radius * (1 - high) ** 0.92
            self.cone(wide, narrow * 0.97, tall / rows * 1.04, (at[0], at[1], at[2] + tall * (low + high) / 2), color, seg=seg, mat=mat, bevel=0, vary=0.08)
        self.ball(0.035, (at[0], at[1], at[2] + tall), "d9b23c", mat="gold", fine=1)

    def pennant(self, at, tall, size, color, pole="5a3d24"):
        """A pole with a flag that flies along +X and flutters in the game."""
        x, y, z = at
        self.tube([(x, y, z), (x, y, z + tall)], 0.014, pole, seg=5, mat="wood")
        self.ball(0.026, (x, y, z + tall + 0.02), "d9b23c", mat="gold", fine=1)
        limb, pivot = self.limb, self.pivot
        self.on("flag", (x, y))
        shape = bmesh.new()
        steps = 5
        rows = []
        for i in range(steps + 1):
            u = i / steps
            high = size[1] * (1 - 0.25 * u)
            notch = 0.0 if i < steps else 0.0
            rows.append([shape.verts.new((x + u * size[0] - notch, y + s * 0.006, z + tall - 0.02 - size[1] * 0.12 * u - (0 if k == 0 else high))) for s in (-1, 1) for k in (0, 1)])
        for a, b in zip(rows, rows[1:]):
            for (p, q) in ((0, 1), (1, 3), (3, 2), (2, 0)):
                shape.faces.new((a[p], a[q], b[q], b[p]))
        shape.faces.new((rows[0][0], rows[0][2], rows[0][3], rows[0][1]))
        shape.faces.new((rows[-1][0], rows[-1][1], rows[-1][3], rows[-1][2]))
        bmesh.ops.recalc_face_normals(shape, faces=shape.faces[:])
        self._take(shape, color, "cloth")
        self.on(limb, pivot)

    def flame(self, at, radius, tall, small=True):
        """Tongues of fire: they lick and glow in the game."""
        limb, pivot = self.limb, self.pivot
        x, y, z = at
        self.on("flame", (x, y))
        base = z
        keep = MATERIALS["glow"]
        # Only known in the model's own axes, so flames are laid down without a turned frame.
        MATERIALS["glow"] = 200 + (self.frame @ Vector(at)).z - self.origin.z
        for (dx, dy, wide, high, color) in ((0, 0, 1.0, 1.0, "ff5a12"), (0.35, 0.25, 0.62, 0.72, "ff8a1f"), (-0.35, 0.1, 0.6, 0.62, "ff7016"), (0.05, -0.3, 0.55, 0.55, "ffc23a"))[:4 if small else 3]:
            self.turned([(0.0, 0), (radius * wide * 0.8, tall * high * 0.12), (radius * wide, tall * high * 0.3), (radius * wide * 0.55, tall * high * 0.62), (0.0, tall * high)],
                    (x + dx * radius, y + dy * radius, base), color, seg=7, mat="glow", vary=0.0)
        MATERIALS["glow"] = keep
        self.on(limb, pivot)

    def smoke(self, at, radius=0.09, puffs=3):
        """Puffs that rise from a chimney in the game, one after the other."""
        limb, pivot = self.limb, self.pivot
        for i in range(puffs):
            self.on("smoke", (at[0], at[1]))
            shape = bmesh.new()
            bmesh.ops.create_icosphere(shape, subdivisions=1, radius=radius)
            shape.transform(Matrix.Translation(Vector(at)))
            keep = MATERIALS["plain"]
            # The puff's place in the queue and its height travel in the material number.
            MATERIALS["plain"] = 100 + i * 10 + at[2]
            self._take(shape, "b9b6b0", "plain", 0.0)
            MATERIALS["plain"] = keep
        self.on(limb, pivot)

    # ---- Finish ----------------------------------------------------------

    def _shade(self):
        """Bakes soft shadow into corners, dirt near the ground and light on worn edges."""
        mesh = self.mesh
        mesh.verts.ensure_lookup_table()
        mesh.faces.ensure_lookup_table()
        mesh.normal_update()
        solid = [f for f in mesh.faces if round(f.loops[0][self.uv_a].uv[0]) not in (LIMBS["smoke"], LIMBS["flame"])]
        tree = BVHTree.FromPolygons([v.co.copy() for v in mesh.verts], [[v.index for v in f.verts] for f in solid]) if solid else None
        rays = []
        golden = math.pi * (3 - math.sqrt(5))
        for i in range(28):
            z = 0.12 + 0.88 * (i + 0.5) / 28
            around = golden * i
            flat = math.sqrt(1 - z * z)
            rays.append(Vector((math.cos(around) * flat, math.sin(around) * flat, z)))
        size = max((max(abs(v.co.x), abs(v.co.y), abs(v.co.z)) for v in mesh.verts), default=1.0)
        reach = min(max(size * 0.45, 0.12), 0.6)
        floor = self.origin.z
        known = {}
        for face in mesh.faces:
            limb = round(face.loops[0][self.uv_a].uv[0])
            if limb in (LIMBS["smoke"], LIMBS["flame"]) or tree is None:
                continue
            for loop in face.loops:
                normal = face.normal
                key = (loop.vert.index, round(normal.x, 1), round(normal.y, 1), round(normal.z, 1))
                if key not in known:
                    turn = Vector((0, 0, 1)).rotation_difference(normal).to_matrix()
                    middle = face.calc_center_median()
                    start = loop.vert.co.lerp(middle, 0.06) + normal * 0.004
                    dark = 0.0
                    for ray in rays:
                        way = turn @ ray
                        hit = tree.ray_cast(start, way, reach)
                        if hit[0] is not None:
                            dark += 1.0 - 0.6 * hit[3] / reach
                        elif self.ground_shade and way.z < -0.05 and (start.z + floor) / -way.z < reach:
                            dark += 0.55
                    open_sky = 1.0 - dark / len(rays)
                    high = loop.vert.co.z + floor
                    dirt = 1.0 - 0.18 * max(0.0, 1.0 - high / 0.16) if self.ground_shade else 1.0
                    known[key] = (self.darkest + (1.0 - self.darkest) * max(open_sky, 0.0) ** 0.9) * dirt
                light = known[key]
                if face[self.edge] > 0.5:
                    light *= 1.24
                old = loop[self.color]
                loop[self.color] = [min(old[0] * light, 1.0), min(old[1] * light, 1.0), min(old[2] * light, 1.0), 1.0]

    def finish(self, index):
        data = bpy.data.meshes.new("placeholder_model_" + self.name)
        bmesh.ops.recalc_face_normals(self.mesh, faces=self.mesh.faces[:])
        self._shade()
        self.mesh.to_mesh(data)
        self.mesh.free()
        data.materials.append(paint_material())
        use_colors(data)
        data.shade_smooth()
        data.set_sharp_from_angle(angle=math.radians(110 if self.leafy else 50))
        made_object = bpy.data.objects.new("placeholder_model_" + self.name, data)
        collection.objects.link(made_object)
        # Flat faces stay flat, only the narrow bevels round the light.
        if not self.leafy:
            weighted = made_object.modifiers.new("weighted", 'WEIGHTED_NORMAL')
            weighted.keep_sharp = True
            weighted.weight = 80
        for other in bpy.context.view_layer.objects:
            other.select_set(False)
        made_object.select_set(True)
        bpy.context.view_layer.objects.active = made_object
        path = os.path.join(OUT, "placeholder_model_%s.glb" % self.name)
        bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True,
                export_yup=True, export_vertex_color='MATERIAL')
        # Raw file in exports, see CLAUDE.md on release builds.
        with open(path + ".import", "w") as note:
            note.write('[remap]\n\nimporter="keep"\n')
        data.calc_loop_triangles()
        print("model %-26s %5d triangles" % (self.name, len(data.loop_triangles)))
        # Exported at the origin; lay them out in rows afterwards.
        made_object.location = ((index % 8) * 2.4, -(index // 8) * 2.4, 0)
        made_object.select_set(False)
        return path


def wanted(name):
    return not only or any(name == o or name.startswith(o + "_") for o in only)


def model(name):
    """Decorator: the function draws the model of this name on the Model it is given."""
    def build(draw):
        if wanted(name):
            made = Model(name)
            draw(made)
            exported.append(made.finish(len(exported)))
        return draw
    return build


def moving(name, base, parts):
    """A structure with parts that move in the game: exports the whole as <name>
    (cards, ghost, fallback), what stands still as <name>_base and each moving
    part as <name>_<suffix> with its pivot at the origin. The view puts the
    parts back at their pivots (MOVING in scripts/view/grid_view.gd).
    parts: [(suffix, draw, pivot)]."""
    if not wanted(name):
        return
    whole = Model(name)
    base(whole)
    for (_suffix, draw, _pivot) in parts:
        whole.at().on("body")
        draw(whole)
    exported.append(whole.finish(len(exported)))
    still = Model(name + "_base")
    base(still)
    exported.append(still.finish(len(exported)))
    for (suffix, draw, pivot) in parts:
        mover = Model("%s_%s" % (name, suffix))
        mover.origin = Vector(pivot)
        draw(mover)
        exported.append(mover.finish(len(exported)))
