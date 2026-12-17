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

    def _paint(self, verts, color):
        wanted = set(verts)
        value = linear(color)
        for face in self.mesh.faces:
            if all(vert in wanted for vert in face.verts):
                for loop in face.loops:
                    loop[self.layer] = value

    def box(self, size, at, color, rot=(0, 0, 0)):
        matrix = Matrix.Translation(at) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
        made = bmesh.ops.create_cube(self.mesh, size=1.0, matrix=matrix)
        self._paint(made["verts"], color)

    def cone(self, radius_bottom, radius_top, depth, at, color, seg=8, rot=(0, 0, 0), spin=0.0):
        matrix = Matrix.Translation(at) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Rotation(spin, 4, 'Z')
        made = bmesh.ops.create_cone(self.mesh, cap_ends=True, cap_tris=False, segments=seg,
                radius1=radius_bottom, radius2=radius_top, depth=depth, matrix=matrix)
        self._paint(made["verts"], color)

    def ball(self, radius, at, color, squash=(1.0, 1.0, 1.0)):
        matrix = Matrix.Translation(at) @ Matrix.Diagonal((squash[0], squash[1], squash[2], 1.0))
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
exported = []


def add(model):
    exported.append(model.finish(len(exported)))


m = Model("barricade")
# A cross of stakes, so neighbours join up along either axis.
stakes = [(-0.36 + i * 0.18, 0.0) for i in range(5)] + [(0.0, -0.36 + i * 0.18) for i in range(5) if i != 2]
for (x, y) in stakes:
    m.cone(0.075, 0.075, 0.55, (x, y, 0.275), WOOD_LIGHT, seg=6)
    m.cone(0.075, 0.0, 0.17, (x, y, 0.635), WOOD_LIGHT, seg=6)
for z in (0.18, 0.42):
    m.box((0.92, 0.05, 0.09), (0, 0.085, z), WOOD_DARK)
    m.box((0.05, 0.92, 0.09), (0.085, 0, z), WOOD_DARK)
add(m)

# Barricades that touch are drawn joined up: a post in the middle of the cell
# and one arm toward each neighbour (scripts/view/grid_view.gd turns the arm).
# A barricade on its own keeps the cross above.
m = Model("barricade_post")
m.cone(0.085, 0.085, 0.6, (0, 0, 0.3), WOOD_LIGHT, seg=6)
m.cone(0.085, 0.0, 0.18, (0, 0, 0.69), WOOD_LIGHT, seg=6)
add(m)

m = Model("barricade_arm")
# Points along +X, from the post to the edge of the cell.
for x in (0.2, 0.4):
    m.cone(0.075, 0.075, 0.55, (x, 0, 0.275), WOOD_LIGHT, seg=6)
    m.cone(0.075, 0.0, 0.17, (x, 0, 0.635), WOOD_LIGHT, seg=6)
for z in (0.18, 0.42):
    m.box((0.5, 0.06, 0.09), (0.25, 0, z), WOOD_DARK)
add(m)

m = Model("stone_wall")
m.box((1.0, 1.0, 0.14), (0, 0, 0.07), TAN_DARK)
m.box((0.94, 0.94, 0.8), (0, 0, 0.5), TAN)
m.box((1.0, 1.0, 0.08), (0, 0, 0.9), TAN_DARK)
for sx in (-1, 1):
    for sy in (-1, 1):
        m.box((0.3, 0.3, 0.2), (sx * 0.35, sy * 0.35, 1.04), TAN)
add(m)

m = Model("spike_trap")
m.box((0.92, 0.92, 0.05), (0, 0, 0.025), STONE_DARK)
m.box((0.8, 0.8, 0.02), (0, 0, 0.06), IRON)
for ix in range(3):
    for iy in range(3):
        m.cone(0.055, 0.0, 0.3, (-0.27 + ix * 0.27, -0.27 + iy * 0.27, 0.21), STEEL, seg=6)
add(m)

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
m = Model("swing_log")
m.box((0.5, 0.5, 0.08), (-0.2, 0, 0.04), WOOD_DARK)
m.box((0.12, 0.12, 0.95), (-0.3, 0, 0.5), WOOD)
m.box((0.8, 0.1, 0.1), (0.02, 0, 0.95), WOOD)
m.box((0.08, 0.08, 0.45), (-0.14, 0, 0.78), WOOD_DARK, rot=(0, math.radians(45), 0))
m.cone(0.015, 0.015, 0.4, (0.3, 0, 0.7), IRON, seg=4)
m.ball(0.17, (0.3, 0, 0.42), "7a7e88")
for direction in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, -1)):
    way = Vector(direction)
    turn = Vector((0, 0, 1)).rotation_difference(way).to_euler()
    m.cone(0.045, 0.0, 0.14, tuple(Vector((0.3, 0, 0.42)) + way * 0.21), STEEL, seg=5, rot=turn)
add(m)

# Floor plate with a hub and four curved-looking blades lying just above it.
m = Model("blade_wheel")
m.box((0.92, 0.92, 0.05), (0, 0, 0.025), STONE_DARK)
m.cone(0.16, 0.12, 0.16, (0, 0, 0.13), IRON, seg=8)
for quarter in range(4):
    turn = math.radians(90 * quarter + 20)
    m.box((0.62, 0.1, 0.03), (math.cos(turn) * 0.3, math.sin(turn) * 0.3, 0.16), STEEL, rot=(0, 0, turn))
    m.cone(0.05, 0.0, 0.16, (math.cos(turn) * 0.62, math.sin(turn) * 0.62, 0.16), STEEL, seg=4, rot=(0, math.radians(90), turn))
add(m)

# Two wooden leaves in a frame, a dark gap between them.
m = Model("trapdoor")
m.box((0.96, 0.96, 0.04), (0, 0, 0.02), WOOD_DARK)
m.box((0.4, 0.84, 0.03), (-0.22, 0, 0.055), WOOD)
m.box((0.4, 0.84, 0.03), (0.22, 0, 0.055), WOOD)
m.box((0.03, 0.84, 0.035), (0, 0, 0.05), "15110d")
for y in (-0.3, 0.3):
    m.box((0.86, 0.05, 0.02), (0, y, 0.075), IRON)
add(m)

# Wall trap: a housing with the end of a heavy beam and its iron head sticking out.
m = Model("push_plate")
m.box((0.6, 0.6, 0.5), (0, 0, 0.25), WOOD_DARK)
m.box((0.66, 0.66, 0.06), (0, 0, 0.53), WOOD)
for (x, y) in ((1, 0), (-1, 0), (0, 1), (0, -1)):
    m.box((0.2 if x else 0.26, 0.2 if y else 0.26, 0.26), (x * 0.36, y * 0.36, 0.26), WOOD)
    m.box((0.06 if x else 0.3, 0.06 if y else 0.3, 0.3), (x * 0.48, y * 0.48, 0.26), IRON)
add(m)

# Wall trap: a timber cradle holding a boulder ready to go.
m = Model("boulder")
m.box((0.8, 0.8, 0.1), (0, 0, 0.05), WOOD_DARK)
for (x, y) in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
    m.box((0.1, 0.1, 0.4), (x * 0.32, y * 0.32, 0.25), WOOD)
m.ball(0.34, (0, 0, 0.44), "8a8d92", squash=(1.0, 0.95, 0.9))
add(m)

# Open fighting platform with a banner, so it never reads as a house.
m = Model("archer_post")
m.box((0.84, 0.84, 0.7), (0, 0, 0.35), TAN)
m.box((0.94, 0.94, 0.08), (0, 0, 0.74), WOOD_DARK)
for sx in (-1, 1):
    m.box((0.06, 0.94, 0.2), (sx * 0.44, 0, 0.88), "d9b06a")
    m.box((0.94, 0.06, 0.2), (0, sx * 0.44, 0.88), "d9b06a")
    for sy in (-1, 1):
        m.box((0.1, 0.1, 0.34), (sx * 0.42, sy * 0.42, 0.95), WOOD)
m.cone(0.02, 0.02, 0.6, (0.3, 0.3, 1.2), WOOD_DARK, seg=5)
m.box((0.26, 0.02, 0.16), (0.44, 0.3, 1.4), "d9b23c")
add(m)

m = Model("ballista")
m.box((0.84, 0.84, 0.2), (0, 0, 0.1), WOOD_DARK)
m.cone(0.26, 0.2, 0.3, (0, 0, 0.35), WOOD, seg=8)
tilt = math.radians(12)
m.box((0.14, 0.86, 0.12), (0, 0, 0.6), "a3713a", rot=(tilt, 0, 0))
m.box((0.95, 0.07, 0.07), (0, -0.3, 0.68), WOOD_LIGHT, rot=(tilt, 0, 0))
m.box((0.04, 0.7, 0.04), (0, -0.05, 0.69), STEEL, rot=(tilt, 0, 0))
m.cone(0.05, 0.0, 0.16, (0, -0.46, 0.78), STEEL, seg=4, rot=(tilt + math.pi / 2, 0, 0))
add(m)

m = Model("mortar")
m.box((0.88, 0.88, 0.22), (0, 0, 0.11), "5d5f66")
m.box((0.6, 0.6, 0.12), (0, 0, 0.28), WOOD_DARK)
tilt = math.radians(-28)
m.cone(0.24, 0.2, 0.5, (0, -0.05, 0.56), IRON, seg=10, rot=(tilt, 0, 0))
m.cone(0.23, 0.23, 0.07, (0, -0.16, 0.76), "4a4d55", seg=10, rot=(tilt, 0, 0))
m.cone(0.15, 0.15, 0.02, (0, -0.18, 0.8), "0a0a0c", seg=10, rot=(tilt, 0, 0))
for (x, y) in ((0.3, 0.3), (0.36, 0.14), (0.22, 0.2)):
    m.ball(0.07, (x, y, 0.29), "1c1d20")
add(m)

m = Model("woodcutter")
m.box((0.62, 0.56, 0.38), (-0.12, 0.1, 0.19), "7a5a2e")
m.box((0.14, 0.02, 0.24), (-0.12, -0.185, 0.12), "2a1c12")
m.roof(0.36, 0.34, 0.38, "5c4a2a", at=(-0.12, 0.1))
for (y, z) in ((-0.3, 0.07), (-0.16, 0.07), (-0.23, 0.19)):
    m.cone(0.07, 0.07, 0.4, (0.33, y, z), "b08a52", seg=6, rot=(0, math.pi / 2, 0))
m.cone(0.09, 0.11, 0.14, (0.3, 0.3, 0.07), WOOD, seg=7)
m.box((0.03, 0.03, 0.26), (0.3, 0.3, 0.24), WOOD_LIGHT, rot=(0.5, 0, 0))
add(m)

m = Model("quarry")
m.box((0.92, 0.92, 0.1), (0, 0, 0.05), STONE_DARK)
m.box((0.46, 0.42, 0.3), (-0.2, 0.2, 0.25), STONE, rot=(0, 0, 0.2))
m.box((0.3, 0.3, 0.22), (0.24, 0.26, 0.21), "a9a495", rot=(0, 0, -0.3))
m.box((0.26, 0.24, 0.18), (-0.14, 0.18, 0.49), "b8b3a4", rot=(0, 0, 0.5))
m.box((0.07, 0.07, 0.85), (0.3, -0.26, 0.52), WOOD)
m.box((0.62, 0.06, 0.06), (0.05, -0.26, 0.9), WOOD, rot=(0, -0.25, 0))
m.cone(0.012, 0.012, 0.36, (-0.2, -0.26, 0.66), "c9b98a", seg=4)
m.box((0.18, 0.18, 0.14), (-0.2, -0.26, 0.42), TAN)
add(m)

m = Model("iron_mine")
m.cone(0.5, 0.26, 0.5, (0, 0.06, 0.25), "6a5a50", seg=7)
m.cone(0.3, 0.1, 0.2, (0.05, 0.1, 0.58), "5a4c44", seg=6)
m.box((0.28, 0.1, 0.32), (0, -0.36, 0.16), "0c0a09")
for sx in (-1, 1):
    m.box((0.06, 0.12, 0.36), (sx * 0.17, -0.38, 0.18), "8c5a3c")
m.box((0.44, 0.12, 0.06), (0, -0.38, 0.38), "8c5a3c")
for (x, y, side) in ((0.36, -0.36, 0.12), (-0.38, -0.3, 0.1), (0.3, -0.22, 0.08)):
    m.box((side, side, side), (x, y, side / 2), "b0623a", rot=(0.3, 0.2, 0.6))
add(m)

m = Model("farm")
m.box((0.94, 0.94, 0.05), (0, 0, 0.025), "6a4a2a")
for i in range(5):
    m.box((0.6, 0.09, 0.16), (-0.14, -0.36 + i * 0.18, 0.13), "c9b24a")
m.box((0.24, 0.3, 0.24), (0.32, 0.26, 0.17), WOOD)
m.roof(0.17, 0.16, 0.29, "5c4a2a", at=(0.32, 0.26))
m.box((0.03, 0.03, 0.4), (0.32, -0.2, 0.25), WOOD_DARK)
m.box((0.24, 0.03, 0.03), (0.32, -0.2, 0.36), WOOD_DARK)
m.ball(0.06, (0.32, -0.2, 0.48), "d8c7a0")
add(m)

m = Model("house")
m.box((0.74, 0.7, 0.44), (0, 0, 0.22), "d8c7a0")
for sx in (-1, 1):
    for sy in (-1, 1):
        m.box((0.06, 0.06, 0.46), (sx * 0.36, sy * 0.34, 0.23), WOOD_DARK)
m.box((0.78, 0.74, 0.05), (0, 0, 0.45), WOOD_DARK)
m.box((0.14, 0.02, 0.26), (0.1, -0.355, 0.13), "3a2618")
m.box((0.14, 0.02, 0.12), (-0.18, -0.355, 0.28), "2a3a4a")
m.roof(0.48, 0.36, 0.47, "b0553a")
m.box((0.1, 0.1, 0.3), (0.2, 0.18, 0.74), STONE)
add(m)

m = Model("market")
m.box((0.92, 0.92, 0.04), (0, 0, 0.02), "8a7a5a")
m.box((0.8, 0.36, 0.26), (0, 0.1, 0.17), WOOD)
for sx in (-1, 1):
    m.box((0.05, 0.05, 0.66), (sx * 0.4, 0.4, 0.37), WOOD_DARK)
    m.box((0.05, 0.05, 0.52), (sx * 0.4, -0.2, 0.3), WOOD_DARK)
slope = math.atan2(0.14, 0.6)
for i in range(5):
    m.box((0.17, 0.7, 0.03), (-0.34 + i * 0.17, 0.1, 0.63), "c9412f" if i % 2 == 0 else "f0e6d0", rot=(slope, 0, 0))
for (x, color) in ((-0.25, "d9a23a"), (0.0, "c9412f"), (0.25, "5a9a3a")):
    m.box((0.16, 0.16, 0.08), (x, 0.1, 0.34), color)
m.box((0.2, 0.2, 0.2), (0.3, -0.3, 0.14), WOOD_LIGHT)
m.cone(0.1, 0.1, 0.22, (-0.3, -0.3, 0.15), WOOD_DARK, seg=8)
add(m)

# The stronghold: wider than its one cell on purpose, so it reads as the heart
# of the map. A plinth, a curtain wall with four round turrets, a tall inner
# tower, the gate toward -Y, banners.
m = Model("keep")
ROOF = "7a2f28"
m.box((1.7, 1.7, 0.14), (0, 0, 0.07), STONE_DARK)
m.box((1.3, 1.3, 0.9), (0, 0, 0.59), TAN)
m.box((1.4, 1.4, 0.1), (0, 0, 1.06), TAN_DARK)
for i in range(-3, 4):
    for (x, y) in ((i * 0.2, -0.66), (i * 0.2, 0.66), (-0.66, i * 0.2), (0.66, i * 0.2)):
        if i % 2 == 0:
            m.box((0.12, 0.12, 0.14), (x, y, 1.18), TAN)
for sx in (-1, 1):
    for sy in (-1, 1):
        m.cone(0.27, 0.24, 1.5, (sx * 0.68, sy * 0.68, 0.89), TAN_DARK, seg=8)
        m.cone(0.3, 0.3, 0.1, (sx * 0.68, sy * 0.68, 1.69), STONE_DARK, seg=8)
        m.cone(0.32, 0.0, 0.55, (sx * 0.68, sy * 0.68, 2.01), ROOF, seg=8)
        m.box((0.05, 0.03, 0.18), (sx * 0.68, sy * 0.68 - 0.25 * (1 if sy < 0 else -1) * -1, 1.2), "1a1410")
m.box((0.74, 0.74, 1.5), (0, 0, 1.79), TAN)
m.box((0.86, 0.86, 0.1), (0, 0, 2.59), TAN_DARK)
for sx in (-1, 0, 1):
    for sy in (-1, 0, 1):
        if sx != 0 or sy != 0:
            m.box((0.16, 0.16, 0.16), (sx * 0.35, sy * 0.35, 2.72), TAN)
m.roof(0.3, 0.5, 2.64, ROOF)
for (x, y) in ((0, -0.375), (0, 0.375), (-0.375, 0), (0.375, 0)):
    m.box((0.1 if y else 0.02, 0.02 if y else 0.1, 0.26), (x, y, 2.0), "1a1410")
# Gate: dark arch, wooden doors, a step.
m.box((0.5, 0.06, 0.62), (0, -0.66, 0.45), STONE_DARK)
m.box((0.36, 0.06, 0.5), (0, -0.68, 0.39), "3a2618")
m.box((0.02, 0.07, 0.5), (0, -0.685, 0.39), "1a1410")
m.box((0.6, 0.3, 0.08), (0, -0.82, 0.18), STONE)
m.cone(0.025, 0.025, 0.7, (0, 0, 3.4), WOOD_DARK, seg=5)
m.box((0.42, 0.02, 0.26), (0.22, 0, 3.6), "d9b23c")
for sx in (-1, 1):
    m.box((0.2, 0.02, 0.5), (sx * 0.42, -0.665, 0.72), "d9b23c")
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

m = Model("site_stone")
m.box((0.42, 0.36, 0.3), (-0.1, 0.08, 0.15), "9aa0a8", rot=(0, 0, 0.3))
m.box((0.26, 0.26, 0.2), (0.22, -0.12, 0.1), "b4bac2", rot=(0, 0, -0.4))
m.box((0.2, 0.18, 0.16), (-0.02, 0.06, 0.38), "c4cad2", rot=(0.1, 0, 0.8))
m.box((0.16, 0.14, 0.1), (-0.3, -0.26, 0.05), "8a9098", rot=(0, 0, 0.2))
add(m)

m = Model("site_iron")
m.cone(0.36, 0.14, 0.34, (0, 0, 0.17), "5a4c44", seg=6)
for (x, y, z, side) in ((0.14, -0.1, 0.3, 0.14), (-0.16, 0.06, 0.26, 0.12), (0.02, 0.16, 0.36, 0.1), (-0.28, -0.24, 0.05, 0.1), (0.3, 0.2, 0.05, 0.09)):
    m.box((side, side, side), (x, y, z), "c8703f", rot=(0.4, 0.3, 0.7))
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
