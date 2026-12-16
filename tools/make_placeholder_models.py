"""Builds the placeholder 3D models and exports one GLB per model.

Runs inside Blender (it needs bpy), for example from the Scripting tab or:
    blender --background --python tools/make_placeholder_models.py

Every model is one mesh, one cell wide (1 m), origin on the ground at the cell
centre, Z up. Output: assets/placeholder/placeholder_model_<name>.glb, where
<name> is a structure type id or "keep". scripts/view/models.gd loads them.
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


def material(hex_color, emit=0.0, rough=0.85, metal=0.0):
    name = "placeholder_%s_%d_%d_%d" % (hex_color, int(emit), int(rough * 100), int(metal * 100))
    found = bpy.data.materials.get(name)
    if found is not None:
        return found
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    shader = made.node_tree.nodes.get("Principled BSDF")
    color = [(int(hex_color[i:i + 2], 16) / 255.0) ** 2.2 for i in (0, 2, 4)] + [1.0]
    shader.inputs["Base Color"].default_value = color
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Metallic"].default_value = metal
    if emit:
        shader.inputs["Emission Color"].default_value = color
        shader.inputs["Emission Strength"].default_value = emit
    return made


class Model:
    def __init__(self, name):
        self.name = name
        self.mesh = bmesh.new()
        self.materials = []

    def _paint(self, verts, made):
        if made not in self.materials:
            self.materials.append(made)
        index = self.materials.index(made)
        wanted = set(verts)
        for face in self.mesh.faces:
            if all(vert in wanted for vert in face.verts):
                face.material_index = index

    def box(self, size, at, color, rot=(0, 0, 0), **look):
        matrix = Matrix.Translation(at) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
        made = bmesh.ops.create_cube(self.mesh, size=1.0, matrix=matrix)
        self._paint(made["verts"], material(color, **look))

    def cone(self, radius_bottom, radius_top, depth, at, color, seg=8, rot=(0, 0, 0), spin=0.0, **look):
        matrix = Matrix.Translation(at) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Rotation(spin, 4, 'Z')
        made = bmesh.ops.create_cone(self.mesh, cap_ends=True, cap_tris=False, segments=seg,
                radius1=radius_bottom, radius2=radius_top, depth=depth, matrix=matrix)
        self._paint(made["verts"], material(color, **look))

    def ball(self, radius, at, color, **look):
        made = bmesh.ops.create_icosphere(self.mesh, subdivisions=1, radius=radius, matrix=Matrix.Translation(at))
        self._paint(made["verts"], material(color, **look))

    def roof(self, half, depth, bottom, color, at=(0.0, 0.0)):
        """Four-sided pyramid over a square of side 2 * half."""
        self.cone(half * math.sqrt(2), 0.0, depth, (at[0], at[1], bottom + depth / 2), color, seg=4, spin=math.pi / 4)

    def finish(self, index):
        data = bpy.data.meshes.new("placeholder_model_" + self.name)
        bmesh.ops.recalc_face_normals(self.mesh, faces=self.mesh.faces[:])
        self.mesh.to_mesh(data)
        self.mesh.free()
        for made in self.materials:
            data.materials.append(made)
        made_object = bpy.data.objects.new("placeholder_model_" + self.name, data)
        collection.objects.link(made_object)
        for other in bpy.context.view_layer.objects:
            other.select_set(False)
        made_object.select_set(True)
        bpy.context.view_layer.objects.active = made_object
        path = os.path.join(OUT, "placeholder_model_%s.glb" % self.name)
        bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True, export_yup=True)
        # Exported at the origin; lay them out in rows afterwards.
        made_object.location = ((index % 6) * 1.6, -(index // 6) * 1.6, 0)
        made_object.select_set(False)
        return path


WOOD, WOOD_DARK, WOOD_LIGHT = "8a5a2e", "5a3d24", "b5803c"
STONE, STONE_DARK, TAN, TAN_DARK = "8f8a7c", "6f6a60", "cfc6ac", "a89f86"
IRON, STEEL = "2e3036", "c8ccd4"
SHINY = {"metal": 0.8, "rough": 0.4}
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
        m.cone(0.055, 0.0, 0.3, (-0.27 + ix * 0.27, -0.27 + iy * 0.27, 0.21), STEEL, seg=6, **SHINY)
add(m)

m = Model("tar_pit")
m.box((0.94, 0.94, 0.03), (0, 0, 0.015), "4a3a28")
m.cone(0.42, 0.42, 0.04, (0, 0, 0.04), "14100c", seg=12, rough=0.25)
for (x, y, radius) in ((0.15, 0.1, 0.07), (-0.18, -0.12, 0.05), (-0.05, 0.22, 0.04)):
    m.ball(radius, (x, y, 0.06), "221a12", rough=0.2)
add(m)

m = Model("fire_vent")
m.box((0.92, 0.92, 0.08), (0, 0, 0.04), STONE_DARK)
m.box((0.56, 0.56, 0.1), (0, 0, 0.06), IRON)
for i in range(4):
    m.box((0.56, 0.04, 0.03), (0, -0.21 + i * 0.14, 0.125), "4a4d55")
m.cone(0.17, 0.0, 0.34, (0, 0, 0.3), "ff7a1f", seg=6, emit=3.0)
m.cone(0.09, 0.0, 0.22, (0.1, 0.08, 0.24), "ffc23a", seg=5, emit=3.0)
add(m)

m = Model("snare")
m.cone(0.42, 0.42, 0.03, (0, 0, 0.015), "c9b98a", seg=12)
m.cone(0.3, 0.3, 0.03, (0, 0, 0.04), IRON, seg=12)
m.cone(0.1, 0.1, 0.04, (0, 0, 0.065), "7a6a4a", seg=8)
for i in range(10):
    angle = i * math.tau / 10
    m.cone(0.04, 0.0, 0.16, (math.cos(angle) * 0.3, math.sin(angle) * 0.3, 0.13), STEEL, seg=4, **SHINY)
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
m.ball(0.17, (0.3, 0, 0.42), "7a7e88", metal=0.7, rough=0.45)
for direction in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, -1)):
    way = Vector(direction)
    turn = Vector((0, 0, 1)).rotation_difference(way).to_euler()
    m.cone(0.045, 0.0, 0.14, tuple(Vector((0.3, 0, 0.42)) + way * 0.21), STEEL, seg=5, rot=turn, **SHINY)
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
m.box((0.04, 0.7, 0.04), (0, -0.05, 0.69), STEEL, rot=(tilt, 0, 0), **SHINY)
m.cone(0.05, 0.0, 0.16, (0, -0.46, 0.78), STEEL, seg=4, rot=(tilt + math.pi / 2, 0, 0), **SHINY)
add(m)

m = Model("mortar")
m.box((0.88, 0.88, 0.22), (0, 0, 0.11), "5d5f66")
m.box((0.6, 0.6, 0.12), (0, 0, 0.28), WOOD_DARK)
tilt = math.radians(-28)
m.cone(0.24, 0.2, 0.5, (0, -0.05, 0.56), IRON, seg=10, rot=(tilt, 0, 0), metal=0.6, rough=0.5)
m.cone(0.23, 0.23, 0.07, (0, -0.16, 0.76), "4a4d55", seg=10, rot=(tilt, 0, 0), metal=0.6, rough=0.5)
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

m = Model("keep")
m.box((1.0, 1.0, 0.2), (0, 0, 0.1), TAN_DARK)
m.box((0.86, 0.86, 1.5), (0, 0, 0.95), TAN)
m.box((1.0, 1.0, 0.12), (0, 0, 1.72), TAN_DARK)
for sx in (-1, 0, 1):
    for sy in (-1, 0, 1):
        if sx != 0 or sy != 0:
            m.box((0.2, 0.2, 0.2), (sx * 0.4, sy * 0.4, 1.88), TAN)
m.box((0.26, 0.04, 0.4), (0, -0.44, 0.4), "3a2618")
for sx in (-1, 1):
    m.box((0.04, 0.02, 0.2), (sx * 0.22, -0.435, 1.2), "1a1410")
m.cone(0.025, 0.025, 0.7, (0, 0, 2.13), WOOD_DARK, seg=5)
m.box((0.36, 0.02, 0.22), (0.19, 0, 2.34), "d9b23c")
add(m)

print("wrote %d models to %s" % (len(exported), OUT))
