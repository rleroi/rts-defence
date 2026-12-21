"""Builds the placeholder 3D models and exports one GLB per model.

Runs inside Blender (it needs bpy), for example from the Scripting tab or:
    blender --background --python tools/make_placeholder_models.py

Every model is one mesh, one cell wide (1 m), origin on the ground at the cell
centre, Z up. Output: assets/placeholder/placeholder_model_<name>.glb, where
<name> is a structure type id (plus "<type id>_post" and "<type id>_arm" for
structures that join up with their neighbours), "keep", "tree", "site_stone", "site_iron", "gate_post",
"worker" or "enemy_<enemy type id>". scripts/view/models.gd loads them.
The objects stay in the collection "bulwark_placeholder" for a look around;
running again replaces them and touches nothing else in the scene.
"""

import math
import os

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

try:
    ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
except NameError:
    # Run through exec() without __file__: the caller sets BULWARK_ROOT.
    ROOT = os.environ["BULWARK_ROOT"]
OUT = os.path.join(ROOT, "assets", "placeholder")
COLLECTION = "bulwark_placeholder"

collection = bpy.data.collections.get(COLLECTION)
if collection is None:
    collection = bpy.data.collections.new(COLLECTION)
    bpy.context.scene.collection.children.link(collection)
for old in list(collection.objects):
    old_mesh = old.data
    bpy.data.objects.remove(old)
    if old_mesh.users == 0:
        bpy.data.meshes.remove(old_mesh)


def paint_material():
    """The one material every model uses: its colour comes from the vertex colours."""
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
    """Makes the "Color" layer the one that viewports and renders show."""
    data.color_attributes.active_color = data.color_attributes["Color"]
    data.color_attributes.render_color_index = data.color_attributes.find("Color")


class Model:
    """One mesh with one surface. Parts are coloured per face through vertex
    colours, so a crowd of them costs one draw call per model."""

    def __init__(self, name):
        self.name = name
        self.mesh = bmesh.new()
        self.layer = self.mesh.loops.layers.float_color.new("Color")
        # Shapes are laid down relative to this point: a moving part is exported with its pivot here.
        self.origin = Vector((0.0, 0.0, 0.0))

    def _paint(self, verts, color):
        wanted = set(verts)
        value = linear(color)
        for face in self.mesh.faces:
            if all(vert in wanted for vert in face.verts):
                for loop in face.loops:
                    loop[self.layer] = value

    def box(self, size, at, color, rot=(0, 0, 0)):
        matrix = Matrix.Translation(Vector(at) - self.origin) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
        made = bmesh.ops.create_cube(self.mesh, size=1.0, matrix=matrix)
        self._paint(made["verts"], color)

    def cone(self, radius_bottom, radius_top, depth, at, color, seg=8, rot=(0, 0, 0), spin=0.0):
        matrix = Matrix.Translation(Vector(at) - self.origin) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Rotation(spin, 4, 'Z')
        made = bmesh.ops.create_cone(self.mesh, cap_ends=True, cap_tris=False, segments=seg,
                radius1=radius_bottom, radius2=radius_top, depth=depth, matrix=matrix)
        self._paint(made["verts"], color)

    def ball(self, radius, at, color, squash=(1.0, 1.0, 1.0)):
        matrix = Matrix.Translation(Vector(at) - self.origin) @ Matrix.Diagonal((squash[0], squash[1], squash[2], 1.0))
        made = bmesh.ops.create_icosphere(self.mesh, subdivisions=1, radius=radius, matrix=matrix)
        self._paint(made["verts"], color)

    def roof(self, half, depth, bottom, color, at=(0.0, 0.0)):
        """Four-sided pyramid over a square of side 2 * half."""
        self.cone(half * math.sqrt(2), 0.0, depth, (at[0], at[1], bottom + depth / 2), color, seg=4, spin=math.pi / 4)

    def finish(self, index):
        data = bpy.data.meshes.new("placeholder_model_" + self.name)
        bmesh.ops.recalc_face_normals(self.mesh, faces=self.mesh.faces[:])
        self.mesh.to_mesh(data)
        self.mesh.free()
        data.materials.append(paint_material())
        use_colors(data)
        made_object = bpy.data.objects.new("placeholder_model_" + self.name, data)
        collection.objects.link(made_object)
        for other in bpy.context.view_layer.objects:
            other.select_set(False)
        made_object.select_set(True)
        bpy.context.view_layer.objects.active = made_object
        path = os.path.join(OUT, "placeholder_model_%s.glb" % self.name)
        bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True,
                export_yup=True, export_vertex_color='MATERIAL')
        # Exported at the origin; lay them out in rows afterwards.
        made_object.location = ((index % 8) * 1.6, -(index // 8) * 1.6, 0)
        made_object.select_set(False)
        return path


WOOD, WOOD_DARK, WOOD_LIGHT = "8a5a2e", "5a3d24", "b5803c"
STONE, STONE_DARK, TAN, TAN_DARK = "8f8a7c", "6f6a60", "cfc6ac", "a89f86"
IRON, STEEL = "2e3036", "c8ccd4"
# Deposits and what is built on them: pale cut stone; rust-red ore in dark slag.
PALE, PALE_SHADE, PALE_LIGHT = "b2b0a4", "908e84", "c6c4b8"
ORE, ORE_LIGHT, SLAG = "b04a22", "d8703a", "3a2c28"
exported = []


def moving(name, base, part, pivot=(0.0, 0.0, 0.0)):
    """A structure with a part that moves in game: exports the whole model as
    <name> (cards, ghost, fallback), what stands still as <name>_base and the
    moving part as <name>_part with its pivot at the origin. The view puts the
    part back at the pivot (MOVING in scripts/view/grid_view.gd)."""
    whole = Model(name)
    base(whole)
    part(whole)
    add(whole)
    still = Model(name + "_base")
    base(still)
    add(still)
    mover = Model(name + "_part")
    mover.origin = Vector(pivot)
    part(mover)
    add(mover)


def add(model):
    exported.append(model.finish(len(exported)))


# Palisade of thick sharpened logs of uneven height, lashed with dark beams.
CUT = "dcb878"


def log(m, x, y, tall, radius=0.1):
    m.cone(radius, radius * 0.92, tall, (x, y, tall / 2), WOOD if (round(x * 10) + round(y * 10)) % 2 else WOOD_LIGHT, seg=7)
    m.cone(radius * 0.92, 0.0, 0.2, (x, y, tall + 0.1), CUT, seg=7)


m = Model("barricade")
# A cross of logs, so neighbours join up along either axis.
for i in range(5):
    log(m, -0.38 + i * 0.19, 0.0, 0.62 + 0.09 * ((i * 3) % 4))
for i in (0, 1, 3, 4):
    log(m, 0.0, -0.38 + i * 0.19, 0.6 + 0.09 * ((i * 5) % 4))
for z in (0.2, 0.48):
    m.box((0.94, 0.06, 0.08), (0, 0.11, z), WOOD_DARK)
    m.box((0.06, 0.94, 0.08), (0.11, 0, z), WOOD_DARK)
add(m)

# Barricades that touch are drawn joined up: a post in the middle of the cell
# and one arm toward each neighbour (scripts/view/grid_view.gd turns the arm).
# A barricade on its own keeps the cross above.
m = Model("barricade_post")
log(m, 0, 0, 0.82, radius=0.12)
m.cone(0.135, 0.135, 0.05, (0, 0, 0.5), IRON, seg=7)
add(m)

m = Model("barricade_arm")
# Points along +X, from the post to the edge of the cell.
log(m, 0.2, 0, 0.66)
log(m, 0.4, 0, 0.74)
for z in (0.2, 0.48):
    m.box((0.5, 0.06, 0.08), (0.25, 0.11, z), WOOD_DARK)
add(m)

# Stone wall: a block leaning in a little, a walkway on top, merlons round the rim.
m = Model("stone_wall")
m.box((1.0, 1.0, 0.16), (0, 0, 0.08), TAN_DARK)
m.cone(0.7, 0.66, 0.72, (0, 0, 0.52), TAN, seg=4, spin=math.pi / 4)
m.box((1.0, 1.0, 0.08), (0, 0, 0.92), TAN_DARK)
for side in (-1, 1):
    for i in (-1, 0, 1):
        if i:
            m.box((0.24, 0.14, 0.2), (i * 0.36, side * 0.43, 1.06), TAN)
            m.box((0.14, 0.24, 0.2), (side * 0.43, i * 0.36, 1.06), TAN)
        else:
            m.box((0.24, 0.14, 0.08), (0, side * 0.43, 1.0), TAN)
            m.box((0.14, 0.24, 0.08), (side * 0.43, 0, 1.0), TAN)
add(m)

def spike_trap_base(m):
    m.box((0.92, 0.92, 0.05), (0, 0, 0.025), STONE_DARK)
    m.box((0.8, 0.8, 0.02), (0, 0, 0.06), IRON)
    for ix in range(3):
        for iy in range(3):
            m.cone(0.07, 0.07, 0.012, (-0.27 + ix * 0.27, -0.27 + iy * 0.27, 0.072), "0c0c0e", seg=6)


# The spikes shoot up when the trap goes off.
def spike_trap_part(m):
    for ix in range(3):
        for iy in range(3):
            m.cone(0.055, 0.0, 0.3, (-0.27 + ix * 0.27, -0.27 + iy * 0.27, 0.21), STEEL, seg=6)


moving("spike_trap", spike_trap_base, spike_trap_part)

m = Model("tar_pit")
m.box((0.94, 0.94, 0.03), (0, 0, 0.015), "4a3a28")
m.cone(0.42, 0.42, 0.04, (0, 0, 0.04), "14100c", seg=12)
for (x, y, radius) in ((0.15, 0.1, 0.07), (-0.18, -0.12, 0.05), (-0.05, 0.22, 0.04)):
    m.ball(radius, (x, y, 0.06), "221a12")
add(m)

m = Model("fire_vent")
m.box((0.92, 0.92, 0.08), (0, 0, 0.04), STONE_DARK)
m.box((0.56, 0.56, 0.1), (0, 0, 0.06), IRON)
for i in range(4):
    m.box((0.56, 0.04, 0.03), (0, -0.21 + i * 0.14, 0.125), "4a4d55")
m.cone(0.17, 0.0, 0.34, (0, 0, 0.3), "ff7a1f", seg=6)
m.cone(0.09, 0.0, 0.22, (0.1, 0.08, 0.24), "ffc23a", seg=5)
add(m)

m = Model("snare")
m.cone(0.42, 0.42, 0.03, (0, 0, 0.015), "c9b98a", seg=12)
m.cone(0.3, 0.3, 0.03, (0, 0, 0.04), IRON, seg=12)
m.cone(0.1, 0.1, 0.04, (0, 0, 0.065), "7a6a4a", seg=8)
for i in range(10):
    angle = i * math.tau / 10
    m.cone(0.04, 0.0, 0.16, (math.cos(angle) * 0.3, math.sin(angle) * 0.3, 0.13), STEEL, seg=4)
add(m)

# Sits on top of a rock block.
m = Model("arrow_slits")
m.box((0.86, 0.86, 0.3), (0, 0, 0.15), "b88a45")
for (sx, sy, size) in ((0, 1, (0.3, 0.02, 0.16)), (0, -1, (0.3, 0.02, 0.16)), (1, 0, (0.02, 0.3, 0.16)), (-1, 0, (0.02, 0.3, 0.16))):
    m.box(size, (sx * 0.435, sy * 0.435, 0.16), "1a1410")
m.roof(0.5, 0.2, 0.3, "6a3a26")
add(m)

# Swinging mace: a gallows on a rock block with a spiked ball on a chain.
def swing_log_base(m):
    m.box((0.5, 0.5, 0.08), (-0.2, 0, 0.04), WOOD_DARK)
    m.box((0.12, 0.12, 0.95), (-0.3, 0, 0.5), WOOD)
    m.box((0.8, 0.1, 0.1), (0.02, 0, 0.95), WOOD)
    m.box((0.08, 0.08, 0.45), (-0.14, 0, 0.78), WOOD_DARK, rot=(0, math.radians(45), 0))


# Chain and spiked ball: swings from the beam when the mace strikes.
def swing_log_part(m):
    m.cone(0.015, 0.015, 0.4, (0.3, 0, 0.7), IRON, seg=4)
    m.ball(0.17, (0.3, 0, 0.42), "7a7e88")
    for direction in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, -1)):
        way = Vector(direction)
        turn = Vector((0, 0, 1)).rotation_difference(way).to_euler()
        m.cone(0.045, 0.0, 0.14, tuple(Vector((0.3, 0, 0.42)) + way * 0.21), STEEL, seg=5, rot=turn)


moving("swing_log", swing_log_base, swing_log_part, (0.3, 0, 0.9))

# Floor plate with a hub and four curved-looking blades lying just above it.
# Blade wheel, two cells by two: a stone bed with a groove, and a hub with four long blades that turns in game.
def blade_wheel_base(m):
    m.box((1.88, 1.88, 0.06), (0, 0, 0.03), STONE_DARK)
    m.cone(0.92, 0.92, 0.03, (0, 0, 0.07), "4a463e", seg=20)
    for (x, y) in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
        m.box((0.2, 0.2, 0.12), (x * 0.84, y * 0.84, 0.06), STONE)


def blade_wheel_part(m):
    m.cone(0.26, 0.2, 0.26, (0, 0, 0.2), IRON, seg=10)
    m.cone(0.1, 0.1, 0.08, (0, 0, 0.36), STEEL, seg=8)
    for quarter in range(4):
        turn = math.radians(90 * quarter)
        m.box((0.7, 0.16, 0.04), (math.cos(turn) * 0.5, math.sin(turn) * 0.5, 0.2), STEEL, rot=(0.12, 0, turn))
        m.box((0.5, 0.05, 0.05), (math.cos(turn) * 0.4, math.sin(turn) * 0.4, 0.24), IRON, rot=(0, 0, turn))
        m.cone(0.08, 0.0, 0.22, (math.cos(turn) * 0.94, math.sin(turn) * 0.94, 0.2), STEEL, seg=4, rot=(0, math.radians(90), turn))


moving("blade_wheel", blade_wheel_base, blade_wheel_part)

# Two wooden leaves in a frame, a dark gap between them.
def trapdoor_base(m):
    m.box((0.96, 0.96, 0.04), (0, 0, 0.02), WOOD_DARK)
    m.box((0.84, 0.84, 0.01), (0, 0, 0.042), "0a0806")


# The two leaves fall away when somebody steps on them.
def trapdoor_part(m):
    m.box((0.4, 0.84, 0.03), (-0.22, 0, 0.055), WOOD)
    m.box((0.4, 0.84, 0.03), (0.22, 0, 0.055), WOOD)
    for y in (-0.3, 0.3):
        m.box((0.86, 0.05, 0.02), (0, y, 0.075), IRON)


moving("trapdoor", trapdoor_base, trapdoor_part)

# Wall trap: a housing with the end of a heavy beam and its iron head sticking out.
def push_plate_base(m):
    m.box((0.6, 0.6, 0.5), (0, 0, 0.25), WOOD_DARK)
    m.box((0.66, 0.66, 0.06), (0, 0, 0.53), WOOD)


# Beam ends with iron heads: they shoot out when the beam strikes.
def push_plate_part(m):
    for (x, y) in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        m.box((0.2 if x else 0.26, 0.2 if y else 0.26, 0.26), (x * 0.36, y * 0.36, 0.26), WOOD)
        m.box((0.06 if x else 0.3, 0.06 if y else 0.3, 0.3), (x * 0.48, y * 0.48, 0.26), IRON)


moving("push_plate", push_plate_base, push_plate_part)

# Wall trap: a timber cradle holding a boulder ready to go.
def boulder_base(m):
    m.box((0.8, 0.8, 0.1), (0, 0, 0.05), WOOD_DARK)
    for (x, y) in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
        m.box((0.1, 0.1, 0.4), (x * 0.32, y * 0.32, 0.25), WOOD)


# The boulder leaves the cradle when the chute lets go, and a new one is rolled in.
def boulder_part(m):
    m.ball(0.34, (0, 0, 0.44), "8a8d92", squash=(1.0, 0.95, 0.9))


moving("boulder", boulder_base, boulder_part, (0, 0, 0.44))

# Open fighting platform with a banner, so it never reads as a house.
# A small watchtower: stone foot leaning in, timber fighting platform that
# juts out on brackets, plank parapet with gaps, a roof on four posts.
m = Model("archer_post")
m.box((0.96, 0.96, 0.1), (0, 0, 0.05), STONE_DARK)
m.cone(0.62, 0.52, 0.72, (0, 0, 0.46), TAN, seg=4, spin=math.pi / 4)
m.box((0.14, 0.02, 0.28), (0, -0.4, 0.42), "3a2618")
for (x, y) in ((0, 0.375), (-0.375, 0), (0.375, 0)):
    m.box((0.05 if y else 0.02, 0.02 if y else 0.05, 0.2), (x, y, 0.5), "1a1410")
for sx in (-1, 1):
    for sy in (-1, 1):
        m.box((0.07, 0.07, 0.24), (sx * 0.36, sy * 0.36, 0.74), WOOD_DARK, rot=(sy * -0.5, sx * 0.5, 0))
m.box((1.0, 1.0, 0.08), (0, 0, 0.86), WOOD)
for side in (-1, 1):
    for i in (-1, 0, 1):
        m.box((0.24, 0.05, 0.2 if i else 0.12), (i * 0.3, side * 0.475, 1.0 if i else 0.96), WOOD_LIGHT)
        m.box((0.05, 0.24, 0.2 if i else 0.12), (side * 0.475, i * 0.3, 1.0 if i else 0.96), WOOD_LIGHT)
    for sy in (-1, 1):
        m.box((0.07, 0.07, 0.62), (side * 0.44, sy * 0.44, 1.21), WOOD_DARK)
m.box((1.04, 1.04, 0.05), (0, 0, 1.53), WOOD_DARK)
m.roof(0.56, 0.42, 1.55, "6a3a26")
m.cone(0.02, 0.02, 0.4, (0, 0, 2.1), WOOD_DARK, seg=5)
m.box((0.24, 0.02, 0.14), (0.13, 0, 2.2), "d9b23c")
add(m)

# Ballista: a great crossbow on a turning mount, bow arms bent back, a bolt laid in, spare bolts beside it.
def ballista_base(m):
    m.box((0.88, 0.88, 0.14), (0, 0, 0.07), WOOD_DARK)
    m.cone(0.3, 0.24, 0.12, (0, 0, 0.2), IRON, seg=10)
    m.cone(0.12, 0.1, 0.3, (0, 0, 0.4), WOOD, seg=8)
    for i in range(3):
        m.box((0.03, 0.5, 0.03), (0.3 + i * 0.05, 0.1, 0.17 + (i % 2) * 0.03), STEEL)


# The crossbow itself turns toward its target in game; it points along -Y.
def ballista_part(m):
    # Nose up: the stock rises toward -Y, so the bolt and its head lie on it.
    tilt = math.radians(-12)
    m.box((0.16, 0.96, 0.12), (0, 0, 0.62), "a3713a", rot=(tilt, 0, 0))
    for sx in (-1, 1):
        m.box((0.5, 0.07, 0.08), (sx * 0.27, -0.26, 0.7), WOOD_LIGHT, rot=(tilt, 0, sx * -0.35))
        m.box((0.02, 0.5, 0.02), (sx * 0.27, -0.02, 0.69), "e8e0c8", rot=(tilt, 0, sx * 0.75))
        m.box((0.07, 0.12, 0.2), (sx * 0.1, -0.3, 0.66), IRON, rot=(tilt, 0, 0))
    m.box((0.04, 0.84, 0.04), (0, -0.08, 0.71), STEEL, rot=(tilt, 0, 0))
    m.cone(0.06, 0.0, 0.2, (0, -0.56, 0.82), STEEL, seg=4, rot=(tilt + math.pi / 2, 0, 0))
    m.cone(0.09, 0.09, 0.05, (0.0, 0.42, 0.56), IRON, seg=8, rot=(0, math.pi / 2, 0))


moving("ballista", ballista_base, ballista_part, (0, 0, 0.55))

def mortar_base(m):
    m.box((0.88, 0.88, 0.22), (0, 0, 0.11), "5d5f66")
    m.box((0.6, 0.6, 0.12), (0, 0, 0.28), WOOD_DARK)
    for (x, y) in ((0.3, 0.3), (0.36, 0.14), (0.22, 0.2)):
        m.ball(0.07, (x, y, 0.29), "1c1d20")


# The barrel turns toward where it lobs; it leans along -Y.
def mortar_part(m):
    tilt = math.radians(-28)
    m.cone(0.24, 0.2, 0.5, (0, -0.05, 0.56), IRON, seg=10, rot=(tilt, 0, 0))
    m.cone(0.23, 0.23, 0.07, (0, -0.16, 0.76), "4a4d55", seg=10, rot=(tilt, 0, 0))
    m.cone(0.15, 0.15, 0.02, (0, -0.18, 0.8), "0a0a0c", seg=10, rot=(tilt, 0, 0))
    m.cone(0.3, 0.3, 0.05, (0, 0, 0.36), WOOD, seg=10)


moving("mortar", mortar_base, mortar_part, (0, 0, 0.34))

# Woodcutter's camp, two cells by two: a log hut, stacked trunks, a sawhorse, a chopping block with an axe.
m = Model("woodcutter")
m.box((1.9, 1.9, 0.05), (0, 0, 0.025), "5a4a30")
for i in range(5):
    z = 0.11 + i * 0.12
    m.cone(0.06, 0.06, 1.0, (-0.4, 0.82 - (i % 2) * 0.0, z), WOOD if i % 2 else WOOD_LIGHT, seg=6, rot=(0, math.pi / 2, 0))
    m.cone(0.06, 0.06, 1.0, (-0.4, -0.02, z), WOOD if i % 2 else WOOD_LIGHT, seg=6, rot=(0, math.pi / 2, 0))
    m.cone(0.06, 0.06, 0.84, (-0.9, 0.4, z + 0.06), WOOD_LIGHT if i % 2 else WOOD, seg=6, rot=(math.pi / 2, 0, 0))
    m.cone(0.06, 0.06, 0.84, (0.1, 0.4, z + 0.06), WOOD_LIGHT if i % 2 else WOOD, seg=6, rot=(math.pi / 2, 0, 0))
m.box((0.2, 0.03, 0.4), (-0.4, -0.085, 0.25), "2a1c12")
for side in (-1, 1):
    m.box((1.16, 0.6, 0.05), (-0.4, 0.4 + side * 0.23, 0.86), "5c4a2a", rot=(side * -0.7, 0, 0))
m.box((1.0, 0.06, 0.3), (-0.4, 0.4, 0.8), WOOD_DARK)
# Stacked trunks.
for (y, z) in ((-0.78, 0.11), (-0.6, 0.11), (-0.42, 0.11), (-0.69, 0.27), (-0.51, 0.27), (-0.6, 0.43)):
    m.cone(0.09, 0.09, 0.9, (0.38, y, z), "8a6a3e", seg=7, rot=(0, math.pi / 2, 0))
    m.cone(0.085, 0.085, 0.01, (0.835, y, z), CUT, seg=7, rot=(0, math.pi / 2, 0))
# Sawhorse with a trunk on it.
for x in (0.3, 0.8):
    for side in (-1, 1):
        m.box((0.05, 0.05, 0.4), (x, 0.3 + side * 0.1, 0.2), WOOD_DARK, rot=(side * 0.5, 0, 0))
m.cone(0.07, 0.07, 0.8, (0.55, 0.3, 0.4), "8a6a3e", seg=7, rot=(0, math.pi / 2, 0))
# Chopping block and axe.
m.cone(0.12, 0.13, 0.18, (0.6, 0.75, 0.14), WOOD, seg=8)
m.cone(0.115, 0.115, 0.01, (0.6, 0.75, 0.235), CUT, seg=8)
m.box((0.03, 0.03, 0.32), (0.6, 0.75, 0.38), WOOD_LIGHT, rot=(0.5, 0, 0))
m.box((0.03, 0.12, 0.08), (0.6, 0.67, 0.5), STEEL, rot=(0.5, 0, 0))
m.cone(0.11, 0.09, 0.1, (-0.7, -0.6, 0.1), WOOD, seg=7)
m.cone(0.09, 0.07, 0.08, (-0.3, -0.75, 0.09), WOOD, seg=7)
add(m)

# ---- Buildings that cover two cells by two: modelled at that size (about 1.9 across). ----

# Quarry: a stepped pit cut into pale stone, a timber crane over it, cut blocks waiting.
m = Model("quarry")
m.box((1.9, 1.9, 0.1), (0, 0, 0.05), PALE_SHADE)
m.box((1.3, 1.2, 0.02), (-0.15, 0.1, 0.105), "8f8d82")
m.box((0.9, 0.8, 0.02), (-0.2, 0.15, 0.115), "6f6d64")
for (x, y, w, d) in ((-0.15, 0.78, 1.5, 0.2), (-0.15, -0.58, 1.5, 0.2), (-0.88, 0.1, 0.2, 1.4), (0.58, 0.1, 0.2, 1.4)):
    m.box((w, d, 0.22), (x, y, 0.2), PALE)
m.box((0.34, 0.26, 0.2), (0.76, -0.7, 0.2), PALE_LIGHT)
m.box((0.34, 0.26, 0.2), (0.76, -0.38, 0.2), PALE)
m.box((0.34, 0.26, 0.2), (0.76, -0.54, 0.4), PALE_LIGHT, rot=(0, 0, 0.15))
m.box((0.22, 0.2, 0.16), (0.3, -0.8, 0.18), PALE_SHADE, rot=(0, 0, 0.5))
for sy in (-1, 1):
    m.box((0.09, 0.09, 1.1), (0.62, 0.3 + sy * 0.22, 0.6), WOOD, rot=(sy * 0.2, 0, 0))
m.box((0.1, 0.1, 1.3), (0.22, 0.3, 1.2), WOOD_DARK, rot=(0, -1.15, 0))
m.cone(0.012, 0.012, 0.5, (-0.3, 0.3, 1.17), "1a1410", seg=4)
m.box((0.24, 0.24, 0.2), (-0.3, 0.3, 0.84), PALE_LIGHT)
m.cone(0.1, 0.1, 0.12, (0.66, 0.3, 0.42), WOOD_DARK, seg=8, rot=(math.pi / 2, 0, 0))
add(m)

# Iron mine: a dark mound with a timbered mouth, rails running out, a cart of red ore.
m = Model("iron_mine")
m.box((1.9, 1.9, 0.06), (0, 0, 0.03), "4a3a34")
m.cone(0.95, 0.5, 0.75, (0, 0.3, 0.43), SLAG, seg=7)
m.cone(0.5, 0.2, 0.4, (0.1, 0.4, 0.98), "4a3a34", seg=6)
m.box((0.5, 0.5, 0.56), (0, -0.42, 0.34), "0e0c0c")
for sx in (-1, 1):
    m.box((0.1, 0.1, 0.66), (sx * 0.3, -0.68, 0.37), WOOD)
m.box((0.78, 0.12, 0.12), (0, -0.68, 0.74), WOOD_DARK)
for sx in (-1, 1):
    m.box((0.03, 0.56, 0.03), (sx * 0.12, -0.66, 0.085), IRON)
for i in range(4):
    m.box((0.36, 0.05, 0.02), (0, -0.44 - i * 0.14, 0.07), WOOD_DARK)
m.box((0.3, 0.36, 0.18), (0, -0.78, 0.24), WOOD_DARK)
for (x, y) in ((-0.06, -0.84), (0.06, -0.74), (0.0, -0.8)):
    m.box((0.12, 0.12, 0.1), (x, y, 0.36), ORE_LIGHT, rot=(0.4, 0.3, 0.6))
for (x, y, side, color) in ((0.6, -0.66, 0.2, ORE), (0.74, -0.5, 0.16, ORE_LIGHT), (0.56, -0.44, 0.14, ORE), (-0.66, -0.6, 0.16, ORE), (-0.54, -0.76, 0.12, ORE_LIGHT),
        (0.5, 0.2, 0.16, ORE), (-0.4, 0.5, 0.14, ORE_LIGHT)):
    m.box((side, side, side), (x, y, 0.12 if y < 0 else 0.6), color, rot=(0.5, 0.4, 0.7))
add(m)

# Farm: tilled rows of crop inside a fence, a thatched barn in one corner, a haystack.
m = Model("farm")
THATCH = "d8b85c"
m.box((1.9, 1.9, 0.05), (0, 0, 0.025), "5a4226")
for i in range(7):
    x = -0.8 + i * 0.2
    if x > 0.15:
        m.box((0.11, 0.8, 0.09), (x, -0.42, 0.09), "6c9a3a" if i % 2 else "86ad42")
    m.box((0.11, 0.7 if x > 0.15 else 1.66, 0.12 if i % 2 else 0.09), (x, 0.52 if x > 0.15 else 0.0, 0.1), "c9a548" if i % 3 == 0 else "7ea63c")
for i in range(6):
    for (x, y) in ((-0.92 + i * 0.37, -0.92), (-0.92 + i * 0.37, 0.92), (-0.92, -0.92 + i * 0.37), (0.92, -0.92 + i * 0.37)):
        m.box((0.06, 0.06, 0.3), (x, y, 0.15), WOOD_DARK)
for z in (0.14, 0.25):
    for (x, y, w, d) in ((0, 0.92, 1.84, 0.03), (-0.92, 0, 0.03, 1.84), (0.92, 0, 0.03, 1.84), (-0.5, -0.92, 0.84, 0.03), (0.6, -0.92, 0.64, 0.03)):
        m.box((w, d, 0.04), (x, y, z), WOOD)
m.box((0.62, 0.5, 0.4), (0.5, 0.1, 0.25), "d8c7a0")
m.box((0.16, 0.02, 0.28), (0.5, -0.155, 0.19), "3a2618")
m.roof(0.42, 0.36, 0.45, THATCH, at=(0.5, 0.1))
m.cone(0.16, 0.05, 0.26, (0.62, -0.62, 0.18), THATCH, seg=7)
add(m)

# House, two cells by two: half-timbered, an L of two wings under tiled roofs, chimney, woodpile, a fenced patch.
m = Model("house")
PLASTER = "d8c7a0"
m.box((1.9, 1.9, 0.05), (0, 0, 0.025), "6a5a3a")
m.box((1.3, 0.8, 0.6), (-0.2, 0.42, 0.35), PLASTER)
m.box((0.7, 0.9, 0.6), (-0.5, -0.3, 0.35), PLASTER)
for (x, y) in ((-0.85, 0.82), (0.45, 0.82), (0.45, 0.02), (-0.85, -0.75), (-0.15, -0.75), (-0.15, 0.02), (-0.2, 0.82)):
    m.box((0.07, 0.07, 0.62), (x, y, 0.36), WOOD_DARK)
m.box((1.34, 0.03, 0.06), (-0.2, 0.02, 0.4), WOOD_DARK)
m.box((0.03, 0.9, 0.06), (-0.15, -0.3, 0.4), WOOD_DARK)
m.box((1.38, 0.88, 0.05), (-0.2, 0.42, 0.67), WOOD_DARK)
m.box((0.78, 0.98, 0.05), (-0.5, -0.3, 0.67), WOOD_DARK)
# Roofs: ridge along X on the long wing, along Y on the short one.
# Each panel drops toward its outer edge (a turn about X lifts +Y, so the +Y panel turns the other way).
for side in (-1, 1):
    m.box((1.46, 0.62, 0.05), (-0.2, 0.42 + side * 0.24, 0.9), "b0553a", rot=(side * -0.75, 0, 0))
    m.box((0.62, 1.04, 0.05), (-0.5 + side * 0.2, -0.3, 0.87), "b0553a", rot=(0, side * 0.75, 0))
m.box((1.3, 0.06, 0.34), (-0.2, 0.42, 0.86), PLASTER)
m.box((0.16, 0.16, 0.6), (0.25, 0.6, 1.0), STONE)
m.box((0.2, 0.2, 0.05), (0.25, 0.6, 1.32), STONE_DARK)
m.box((0.2, 0.03, 0.38), (-0.5, -0.765, 0.25), "3a2618")
for (x, y, wide) in ((0.15, 0.01, True), (-0.865, 0.4, False), (-0.865, -0.3, False)):
    m.box((0.2 if wide else 0.03, 0.03 if wide else 0.2, 0.18), (x, y, 0.42), "2a3a4a")
for (y, z) in ((-0.2, 0.1), (-0.06, 0.1), (-0.13, 0.22)):
    m.cone(0.07, 0.07, 0.4, (0.72, y + 0.4, z), "b08a52", seg=6, rot=(0, math.pi / 2, 0))
for i in range(5):
    m.box((0.05, 0.05, 0.24), (0.05 + i * 0.2, -0.88, 0.14), WOOD_DARK)
    m.box((0.05, 0.05, 0.24), (0.88, -0.88 + i * 0.2, 0.14), WOOD_DARK)
m.box((0.86, 0.03, 0.04), (0.46, -0.88, 0.2), WOOD)
m.box((0.03, 0.86, 0.04), (0.88, -0.46, 0.2), WOOD)
for (x, y, color) in ((0.3, -0.5, "6c9a3a"), (0.55, -0.5, "86ad42"), (0.3, -0.25, "86ad42"), (0.55, -0.25, "6c9a3a")):
    m.box((0.18, 0.18, 0.08), (x, y, 0.08), color)
add(m)

# Market: a paved yard with three stalls under striped awnings, crates, barrels, sacks.
m = Model("market")
m.box((1.9, 1.9, 0.08), (0, 0, 0.04), TAN_DARK)
m.box((1.7, 1.7, 0.02), (0, 0, 0.09), TAN)


def stall(x, y, turn, stripe):
    spin = Matrix.Rotation(turn, 4, 'Z')
    def put(size, at, color, rot=(0, 0, 0)):
        moved = spin @ Vector(at)
        m.box(size if abs(math.sin(turn)) < 0.5 else (size[1], size[0], size[2]), (x + moved.x, y + moved.y, moved.z), color, rot=rot)
    put((0.7, 0.3, 0.3), (0, 0, 0.25), WOOD)
    for sx in (-1, 1):
        for sy in (-1, 1):
            put((0.05, 0.05, 0.75), (sx * 0.34, sy * 0.2, 0.47), WOOD_DARK)
    for i in range(5):
        put((0.156, 0.56, 0.05), (-0.312 + i * 0.156, 0, 0.87), stripe if i % 2 == 0 else "f0ece0")
    for i in range(3):
        put((0.12, 0.12, 0.1), (-0.2 + i * 0.2, 0, 0.45), ("c8483a", "d9b23c", "6c9a3a")[i])


stall(-0.45, 0.55, 0.0, "c8483a")
stall(0.55, 0.45, math.pi / 2, "3a6ea8")
stall(-0.5, -0.5, math.pi / 2, "d9b23c")
for (x, y, tall) in ((0.3, -0.5, 0.22), (0.52, -0.62, 0.22), (0.4, -0.54, 0.4)):
    m.box((0.2, 0.2, 0.18), (x, y, tall), WOOD_LIGHT, rot=(0, 0, x))
for (x, y) in ((0.75, -0.3), (0.72, -0.75)):
    m.cone(0.1, 0.1, 0.26, (x, y, 0.23), WOOD_DARK, seg=8)
m.ball(0.1, (0.05, 0.0, 0.16), "cfc0a0", squash=(1.0, 1.0, 0.8))
m.ball(0.09, (0.18, 0.08, 0.15), "bfb090", squash=(1.0, 1.0, 0.8))
add(m)

# The stronghold covers three cells by three (keep_size in the level header):
# a curtain wall with round corner towers and a gatehouse toward -Y, a yard,
# and a tall inner tower. About 2.9 across.
m = Model("keep")
ROOF = "7a2f28"
WALL = 1.18  # half the side of the curtain wall
m.box((2.9, 2.9, 0.12), (0, 0, 0.06), STONE_DARK)
m.box((2.2, 2.2, 0.04), (0, 0, 0.14), "8c7b5c")
for side in (-1, 1):
    m.box((2.36, 0.22, 0.95), (0, side * WALL, 0.6), TAN)
    m.box((0.22, 2.36, 0.95), (side * WALL, 0, 0.6), TAN)
    m.box((2.36, 0.3, 0.07), (0, side * WALL, 1.1), TAN_DARK)
    m.box((0.3, 2.36, 0.07), (side * WALL, 0, 1.1), TAN_DARK)
    for i in range(-5, 6):
        if i % 2:
            m.box((0.14, 0.1, 0.16), (i * 0.19, side * (WALL + 0.1), 1.2), TAN)
            m.box((0.1, 0.14, 0.16), (side * (WALL + 0.1), i * 0.19, 1.2), TAN)
for sx in (-1, 1):
    for sy in (-1, 1):
        at = (sx * WALL, sy * WALL)
        m.cone(0.38, 0.33, 1.7, (at[0], at[1], 0.97), TAN_DARK, seg=10)
        m.cone(0.41, 0.41, 0.1, (at[0], at[1], 1.86), STONE_DARK, seg=10)
        for k in range(10):
            if k % 2:
                angle = k * math.pi / 5
                m.box((0.1, 0.1, 0.14), (at[0] + math.cos(angle) * 0.36, at[1] + math.sin(angle) * 0.36, 1.97), TAN)
        m.cone(0.36, 0.0, 0.7, (at[0], at[1], 2.26), ROOF, seg=10)
        m.box((0.05, 0.03, 0.24), (at[0], at[1] + sy * 0.37, 1.3), "1a1410")
        m.box((0.03, 0.05, 0.24), (at[0] + sx * 0.37, at[1], 1.3), "1a1410")
# Gatehouse.
m.box((0.8, 0.44, 1.35), (0, -WALL, 0.8), TAN)
m.box((0.9, 0.54, 0.08), (0, -WALL, 1.5), TAN_DARK)
for i in (-2, 0, 2):
    m.box((0.14, 0.12, 0.16), (i * 0.19, -WALL - 0.2, 1.6), TAN)
m.box((0.46, 0.06, 0.72), (0, -WALL - 0.21, 0.5), "241710")
m.box((0.38, 0.05, 0.62), (0, -WALL - 0.235, 0.45), "4a321c")
for i in (-1, 0, 1):
    m.box((0.02, 0.06, 0.62), (i * 0.11, -WALL - 0.24, 0.45), IRON)
m.box((0.7, 0.34, 0.07), (0, -WALL - 0.36, 0.17), STONE)
for sx in (-1, 1):
    m.box((0.2, 0.02, 0.56), (sx * 0.32, -WALL - 0.23, 1.02), "d9b23c")
# Inner tower.
m.box((1.0, 1.0, 2.3), (0, 0.15, 1.3), TAN)
m.box((1.16, 1.16, 0.1), (0, 0.15, 2.5), TAN_DARK)
for sx in (-2, -1, 0, 1, 2):
    for sy in (-2, -1, 0, 1, 2):
        if max(abs(sx), abs(sy)) == 2 and (sx + sy) % 2 == 0:
            m.box((0.18, 0.18, 0.18), (sx * 0.245, 0.15 + sy * 0.245, 2.64), TAN)
m.roof(0.42, 0.75, 2.55, ROOF, at=(0, 0.15))
for (x, y, wide) in ((0, -0.355, True), (0, 0.655, True), (-0.505, 0.15, False), (0.505, 0.15, False)):
    for z in (1.5, 2.1):
        m.box((0.12 if wide else 0.02, 0.02 if wide else 0.12, 0.3), (x, y, z), "1a1410")
m.cone(0.03, 0.03, 0.8, (0, 0.15, 3.7), WOOD_DARK, seg=5)
m.box((0.5, 0.02, 0.3), (0.26, 0.15, 3.92), "d9b23c")
# Yard: a well, barrels, a cart of supplies.
m.cone(0.14, 0.14, 0.16, (-0.7, -0.55, 0.24), STONE, seg=8)
m.cone(0.1, 0.1, 0.02, (-0.7, -0.55, 0.33), "2a3a4a", seg=8)
for (x, y) in ((0.7, -0.6), (0.82, -0.48), (0.72, -0.4)):
    m.cone(0.07, 0.07, 0.2, (x, y, 0.26), WOOD_DARK, seg=8)
add(m)


# ---- Terrain pieces ----

m = Model("tree")
m.cone(0.07, 0.05, 0.4, (0, 0, 0.2), "5a3d24", seg=6)
m.cone(0.46, 0.12, 0.6, (0, 0, 0.6), "1f4d2b", seg=7)
m.cone(0.36, 0.08, 0.5, (0, 0, 0.98), "27603a", seg=7)
m.cone(0.24, 0.0, 0.45, (0, 0, 1.3), "2f7044", seg=7)
add(m)

# A round-crowned leaf tree and a tall thin fir, mixed in with the plain one.
m = Model("tree_b")
m.cone(0.08, 0.06, 0.6, (0, 0, 0.3), "5a3d24", seg=6)
m.ball(0.42, (0, 0, 0.92), "2f6a2c", squash=(1.0, 1.0, 0.85))
m.ball(0.3, (0.2, 0.1, 1.2), "3c7d33", squash=(1.0, 1.0, 0.9))
m.ball(0.26, (-0.2, -0.12, 1.12), "285c28")
add(m)

m = Model("tree_c")
m.cone(0.06, 0.04, 0.5, (0, 0, 0.25), "4a3222", seg=6)
m.cone(0.36, 0.1, 0.55, (0, 0, 0.62), "1b4430", seg=6)
m.cone(0.3, 0.08, 0.5, (0, 0, 0.98), "205238", seg=6)
m.cone(0.23, 0.06, 0.45, (0, 0, 1.32), "275e40", seg=6)
m.cone(0.15, 0.0, 0.5, (0, 0, 1.7), "2f6c48", seg=6)
add(m)

# What a felled tree leaves.
m = Model("stump")
m.cone(0.13, 0.1, 0.16, (0, 0, 0.08), "5a3d24", seg=7)
m.cone(0.095, 0.095, 0.01, (0, 0, 0.165), "c9a56a", seg=7)
m.box((0.2, 0.05, 0.05), (0.12, 0.04, 0.025), "4a3222", rot=(0, 0, 0.5))
add(m)

# Small things strewn over open ground.
m = Model("scatter_tuft")
for (x, y, lean, tall, color) in ((0, 0, 0.0, 0.2, "5f8f33"), (0.06, 0.03, 0.35, 0.16, "4f7d2c"), (-0.05, 0.04, -0.3, 0.17, "6c9a3a"),
        (0.02, -0.06, 0.2, 0.13, "557f2e"), (-0.04, -0.04, -0.25, 0.15, "64923a")):
    m.cone(0.025, 0.0, tall, (x, y, tall / 2), color, seg=4, rot=(lean, lean * 0.6, 0))
add(m)

m = Model("scatter_stone")
m.ball(0.12, (0, 0, 0.05), "8d8a80", squash=(1.2, 0.9, 0.6))
m.ball(0.07, (0.14, 0.06, 0.03), "a09c90", squash=(1.0, 1.1, 0.6))
m.ball(0.05, (-0.1, -0.1, 0.02), "7c796f", squash=(1.0, 1.0, 0.6))
add(m)

m = Model("scatter_bush")
m.ball(0.17, (0, 0, 0.12), "3a6d2e", squash=(1.1, 1.0, 0.8))
m.ball(0.12, (0.14, 0.05, 0.1), "467c34", squash=(1.0, 1.0, 0.8))
m.ball(0.1, (-0.12, 0.08, 0.08), "2f5d28", squash=(1.0, 1.0, 0.8))
for (x, y) in ((0.05, -0.1), (0.16, 0.08), (-0.08, 0.02)):
    m.ball(0.022, (x, y, 0.22), "c8483a")
add(m)

# Deposits. Made for one cell; the view spreads one over the whole site.
# Stone: pale, squared blocks as if already half quarried, nothing like the
# brown-grey crags of the map.
m = Model("site_stone")
m.box((0.9, 0.9, 0.06), (0, 0, 0.03), "a8a69a")
m.box((0.46, 0.4, 0.34), (-0.16, 0.14, 0.23), PALE, rot=(0, 0, 0.12))
m.box((0.36, 0.34, 0.28), (0.24, 0.16, 0.2), PALE_SHADE, rot=(0, 0, -0.2))
m.box((0.4, 0.3, 0.26), (0.02, -0.22, 0.19), PALE_LIGHT, rot=(0, 0, 0.3))
m.box((0.3, 0.28, 0.24), (-0.06, 0.12, 0.52), PALE_LIGHT, rot=(0.06, 0, -0.35))
m.box((0.2, 0.2, 0.18), (0.2, 0.1, 0.43), PALE, rot=(0, 0.08, 0.5))
m.box((0.16, 0.14, 0.12), (-0.34, -0.26, 0.12), PALE_SHADE, rot=(0, 0, 0.7))
m.box((0.12, 0.12, 0.1), (0.36, -0.3, 0.11), PALE, rot=(0, 0, 0.2))
m.box((0.1, 0.08, 0.07), (-0.38, 0.36, 0.09), PALE_LIGHT, rot=(0, 0, 1.0))
add(m)

# Iron: a dark slag mound shot through with rust-red ore and a few bright nuggets.
m = Model("site_iron")
m.cone(0.46, 0.3, 0.2, (0, 0, 0.1), "4a3a34", seg=7)
m.cone(0.32, 0.12, 0.3, (-0.04, 0.04, 0.33), SLAG, seg=6)
for (x, y, z, side, color) in ((0.2, -0.14, 0.26, 0.2, ORE), (-0.22, 0.1, 0.3, 0.18, ORE_LIGHT), (0.04, 0.22, 0.34, 0.16, ORE),
        (-0.06, -0.04, 0.5, 0.15, ORE_LIGHT), (-0.3, -0.24, 0.1, 0.14, ORE), (0.34, 0.2, 0.1, 0.13, ORE_LIGHT), (0.1, -0.36, 0.09, 0.11, ORE)):
    m.box((side, side, side), (x, y, z), color, rot=(0.5, 0.4, 0.7))
for (x, y, z) in ((0.12, 0.02, 0.44), (-0.18, -0.12, 0.3), (0.26, 0.04, 0.2)):
    m.ball(0.05, (x, y, z), "c8ccd4")
add(m)

# Stands at both ends of a spawn gate: dark stone, red banner, a fire on top.
m = Model("gate_post")
m.box((0.9, 0.9, 0.25), (0, 0, 0.125), "2a2c33")
m.cone(0.36, 0.28, 1.9, (0, 0, 1.2), "3a3d45", seg=6)
m.box((0.8, 0.8, 0.14), (0, 0, 2.2), "2a2c33")
m.cone(0.3, 0.38, 0.16, (0, 0, 2.35), "1c1d20", seg=8)
m.cone(0.24, 0.0, 0.5, (0, 0, 2.66), "ff7a1f", seg=6)
m.cone(0.12, 0.0, 0.34, (0.08, 0.05, 2.6), "ffc23a", seg=5)
m.box((0.5, 0.04, 0.9), (0, -0.36, 1.45), "8a2f2a")
m.box((0.5, 0.04, 0.9), (0, 0.36, 1.45), "8a2f2a")
m.ball(0.1, (0, -0.4, 1.6), "e8e0c8")
m.ball(0.1, (0, 0.4, 1.6), "e8e0c8")
add(m)

# ---- People. They face +Y here, which is -Z (forward) in the game. ----


def person(name, height, width, skin, cloth, legs="3a3026"):
    """Legs, tunic, arms and head. Returns the model and the heights of hand and head."""
    made = Model(name)
    leg = height * 0.3
    torso = height * 0.4
    head = height * 0.17
    for side in (-1, 1):
        made.box((width * 0.34, width * 0.4, leg), (side * width * 0.24, 0, leg / 2), legs)
        made.box((width * 0.26, width * 0.3, torso * 0.9), (side * width * 0.66, 0, leg + torso * 0.52), skin)
    made.cone(width * 0.62, width * 0.5, torso, (0, 0, leg + torso / 2), cloth, seg=6)
    made.ball(head, (0, 0.02, leg + torso + head * 0.85), skin)
    return made, leg + torso * 0.3, leg + torso + head * 1.7


m, hand, top = person("enemy_grunt", 0.7, 0.3, "7fae4a", "5a4a32")
m.cone(0.035, 0.06, 0.4, (0.24, 0.12, hand + 0.12), "6b4a25", seg=5, rot=(-0.6, 0, 0))
add(m)

m, hand, top = person("enemy_runner", 0.56, 0.2, "d6d04a", "6a5a2a")
m.box((0.03, 0.2, 0.03), (0.16, 0.14, hand), "c8ccd4")
m.cone(0.07, 0.0, 0.14, (0, -0.02, top - 0.02), "8a3b2a", seg=5)
add(m)

m, hand, top = person("enemy_brute", 1.0, 0.5, "8d4a9e", "4a3a4a")
for side in (-1, 1):
    m.ball(0.14, (side * 0.36, 0.04, hand - 0.08), "7a3f8a")
    m.cone(0.16, 0.1, 0.12, (side * 0.3, 0, 0.74), "3a3a40", seg=6)
add(m)

m, hand, top = person("enemy_sapper", 0.75, 0.32, "d9772b", "5a4630")
m.cone(0.13, 0.1, 0.1, (0, 0.02, top - 0.07), "8a8e98", seg=8)
m.box((0.035, 0.035, 0.5), (0.26, 0.1, hand + 0.16), "6b4a25", rot=(-0.4, 0, 0))
m.box((0.3, 0.05, 0.05), (0.26, 0.2, hand + 0.38), "c8ccd4", rot=(-0.4, 0, 0))
add(m)

m, hand, top = person("enemy_raider", 0.65, 0.27, "c9412f", "2e2a2a")
m.box((0.03, 0.03, 0.36), (0.22, 0.1, hand + 0.14), "6b4a25")
m.cone(0.07, 0.0, 0.18, (0.22, 0.1, hand + 0.4), "ffb02a", seg=5)
m.box((0.3, 0.06, 0.08), (0, 0.0, top - 0.12), "1a1a1a")
add(m)

m, hand, top = person("enemy_shieldbearer", 0.8, 0.36, "8a94a6", "4a5060")
m.box((0.5, 0.06, 0.56), (0, 0.24, 0.4), "aab4c8")
m.box((0.12, 0.08, 0.12), (0, 0.27, 0.42), "d9b23c")
m.cone(0.13, 0.11, 0.1, (0, 0.02, top - 0.08), "6a7080", seg=8)
add(m)

m = Model("enemy_shaman")
m.cone(0.22, 0.09, 0.6, (0, 0, 0.3), "2a8a68", seg=7)
m.ball(0.11, (0, 0.02, 0.68), "4ad6a0")
m.cone(0.13, 0.0, 0.22, (0, 0, 0.84), "1f5a48", seg=6)
m.box((0.03, 0.03, 0.9), (0.24, 0.06, 0.45), "6b4a25")
m.ball(0.07, (0.24, 0.06, 0.95), "b8ffe0")
add(m)

m, hand, top = person("enemy_warlord", 1.5, 0.7, "b01e2e", "2a2228", legs="1e1a1e")
for side in (-1, 1):
    m.cone(0.07, 0.0, 0.3, (side * 0.2, 0.02, top + 0.02), "e8e0c8", seg=5, rot=(0, side * 0.5, 0))
    m.cone(0.24, 0.14, 0.16, (side * 0.44, 0, 1.12), "3a3a40", seg=6)
m.box((0.9, 0.05, 0.9), (0, -0.26, 0.62), "5a1018", rot=(0.12, 0, 0))
m.box((0.09, 0.03, 1.0), (0.56, 0.2, hand + 0.42), "c8ccd4")
m.box((0.3, 0.06, 0.06), (0.56, 0.2, hand - 0.02), "d9b23c")
add(m)

m = Model("enemy_flyer")
m.ball(0.16, (0, 0, 0.22), "7fd0e6", squash=(0.8, 1.4, 0.7))
m.ball(0.09, (0, 0.24, 0.26), "a8e4f2")
for side in (-1, 1):
    m.box((0.5, 0.3, 0.03), (side * 0.36, 0, 0.3), "4a9ab8", rot=(0, -side * 0.35, side * 0.25))
    m.box((0.24, 0.16, 0.03), (side * 0.72, -0.06, 0.4), "3a84a2", rot=(0, -side * 0.15, side * 0.5))
m.cone(0.05, 0.0, 0.26, (0, -0.3, 0.22), "4a9ab8", seg=4, rot=(math.pi / 2, 0, 0))
add(m)

m = Model("enemy_scuttler")
m.ball(0.11, (0, 0, 0.1), "b9c46a", squash=(1.0, 1.3, 0.6))
m.ball(0.06, (0, 0.15, 0.1), "8a943e")
for side in (-1, 1):
    for i in range(3):
        m.box((0.16, 0.025, 0.025), (side * 0.14, -0.08 + i * 0.08, 0.06), "5a6228", rot=(0, side * 0.5, side * (i - 1) * 0.4))
add(m)

m = Model("enemy_brood_mother")
m.ball(0.34, (0, -0.14, 0.3), "6a7a2a", squash=(1.0, 1.2, 0.8))
m.ball(0.16, (0, 0.3, 0.26), "55631f")
for (x, y, z) in ((0.14, -0.2, 0.52), (-0.16, -0.06, 0.52), (0.02, -0.36, 0.48), (0.2, 0.0, 0.46)):
    m.ball(0.08, (x, y, z), "c8d46a")
for side in (-1, 1):
    for i in range(3):
        m.box((0.34, 0.05, 0.05), (side * 0.36, -0.2 + i * 0.2, 0.14), "3f4a16", rot=(0, side * 0.6, side * (i - 1) * 0.3))
add(m)

m = Model("enemy_ram")
m.box((0.6, 0.86, 0.1), (0, 0, 0.2), "5a3a22")
for side in (-1, 1):
    for y in (-0.28, 0.28):
        m.cone(0.15, 0.15, 0.08, (side * 0.34, y, 0.15), "3a2616", seg=8, rot=(0, math.pi / 2, 0))
    m.box((0.06, 0.8, 0.5), (side * 0.3, 0, 0.56), "6b4a2a", rot=(0, side * 0.5, 0))
m.cone(0.11, 0.11, 0.95, (0, 0.08, 0.42), "8a5a2e", seg=7, rot=(math.pi / 2, 0, 0))
m.cone(0.13, 0.05, 0.16, (0, 0.6, 0.42), "8a8e98", seg=7, rot=(-math.pi / 2, 0, 0))
add(m)

m, hand, top = person("worker", 0.6, 0.24, "e0b890", "3f7fd9")
m.cone(0.13, 0.03, 0.08, (0, 0.02, top - 0.03), "c9b24a", seg=8)
add(m)


# ---- HUD badges rendered from models that have no drawn icon ----

BADGES = ["enemy_raider"]
BADGE_SIZE = 96


def render_badge(name):
    """Front view of a model on a round dark medal, written as
    placeholder_icon_<name>.png. Uses a scene of its own, removed afterwards."""
    source = bpy.data.objects["placeholder_model_" + name]
    top = max(corner[2] for corner in source.bound_box)
    half = top * 0.62
    scene = bpy.data.scenes.new("placeholder_badge")
    made = []
    figure = bpy.data.objects.new("badge_figure", source.data)
    scene.collection.objects.link(figure)
    made.append(figure)
    medal = bmesh.new()
    layer = medal.loops.layers.float_color.new("Color")
    for (radius, back, color) in ((half * 1.0, -0.6, "d9a84a"), (half * 0.88, -0.55, "2a3040")):
        disc = bmesh.ops.create_cone(medal, cap_ends=True, segments=48, radius1=radius, radius2=radius, depth=0.02,
                matrix=Matrix.Translation((0, back, top * 0.5)) @ Euler((math.pi / 2, 0, 0)).to_matrix().to_4x4())
        wanted = set(disc["verts"])
        for face in medal.faces:
            if all(vert in wanted for vert in face.verts):
                for loop in face.loops:
                    loop[layer] = linear(color)
    medal_data = bpy.data.meshes.new("badge_medal")
    medal.to_mesh(medal_data)
    medal.free()
    use_colors(medal_data)
    medal_object = bpy.data.objects.new("badge_medal", medal_data)
    scene.collection.objects.link(medal_object)
    made.append(medal_object)
    camera_data = bpy.data.cameras.new("badge_camera")
    camera_data.type = 'ORTHO'
    camera_data.ortho_scale = half * 2.35
    camera = bpy.data.objects.new("badge_camera", camera_data)
    camera.location = (half * 0.9, 3.0, top * 0.5 + half * 0.5)
    camera.rotation_euler = (Vector((0, 0, top * 0.5)) - Vector(camera.location)).to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(camera)
    made.append(camera)
    scene.camera = camera
    scene.render.engine = 'BLENDER_WORKBENCH'
    scene.display.shading.light = 'STUDIO'
    scene.display.shading.show_cavity = True
    scene.view_settings.view_transform = 'Standard'
    scene.display.shading.color_type = 'VERTEX'
    scene.render.film_transparent = True
    scene.render.resolution_x = BADGE_SIZE
    scene.render.resolution_y = BADGE_SIZE
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.filepath = os.path.join(OUT, "placeholder_icon_%s.png" % name)
    bpy.ops.render.render(write_still=True, scene=scene.name)
    for old in made:
        bpy.data.objects.remove(old)
    bpy.data.meshes.remove(medal_data)
    bpy.data.cameras.remove(camera_data)
    bpy.data.scenes.remove(scene)


for badge in BADGES:
    render_badge(badge)


# ---- HUD icons of structures that have no drawn icon: the model from above ----

# None at present: sheet i has drawn icons for every structure.
TILES = []
TILE_SIZE = 128


def render_tile(name):
    """Three-quarter view from above on a clear background, written as
    placeholder_icon_<name>.png. Uses a scene of its own, removed afterwards."""
    source = bpy.data.objects["placeholder_model_" + name]
    scene = bpy.data.scenes.new("placeholder_tile")
    figure = bpy.data.objects.new("tile_figure", source.data)
    scene.collection.objects.link(figure)
    camera_data = bpy.data.cameras.new("tile_camera")
    camera_data.type = 'ORTHO'
    camera_data.ortho_scale = 1.75
    camera = bpy.data.objects.new("tile_camera", camera_data)
    camera.location = (2.0, -2.0, 2.4)
    camera.rotation_euler = (Vector((0, 0, 0.1)) - Vector(camera.location)).to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(camera)
    scene.camera = camera
    scene.render.engine = 'BLENDER_WORKBENCH'
    scene.display.shading.light = 'STUDIO'
    scene.display.shading.show_cavity = True
    scene.view_settings.view_transform = 'Standard'
    scene.display.shading.color_type = 'VERTEX'
    scene.render.film_transparent = True
    scene.render.resolution_x = TILE_SIZE
    scene.render.resolution_y = TILE_SIZE
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.filepath = os.path.join(OUT, "placeholder_icon_%s.png" % name)
    bpy.ops.render.render(write_still=True, scene=scene.name)
    bpy.data.objects.remove(figure)
    bpy.data.objects.remove(camera)
    bpy.data.cameras.remove(camera_data)
    bpy.data.scenes.remove(scene)


for tile in TILES:
    render_tile(tile)

print("wrote %d models to %s" % (len(exported), OUT))
