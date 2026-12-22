"""Builds the placeholder 3D models and exports one GLB per model.

Runs inside Blender (it needs bpy):
    blender --background --python tools/make_placeholder_models.py [-- name ...]
With names (enemy_grunt keep ...) only those are rebuilt.

The shapes are in tools/models/: people.py (enemies, workers), defences.py
(walls, traps, towers), buildings.py (economy, Keep, spawn gate), nature.py.
kit.py has the drawing tools, bakes soft shadow into the vertex colours and
writes the limb and material numbers that placeholder_model.gdshader reads.

Every model is one mesh with one surface, one cell wide (1 m) unless it covers
more, origin on the ground at the middle, Z up. Output:
assets/placeholder/placeholder_model_<name>.glb, loaded by scripts/view/models.gd.
The objects stay in the collection "mazekeep_placeholder" for a look around;
running again replaces them and touches nothing else in the scene.
"""

import importlib
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

try:
    ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
except NameError:
    # Run through exec() without __file__: the caller sets MAZEKEEP_ROOT.
    ROOT = os.environ["MAZEKEEP_ROOT"]
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(ROOT, "tools"))
for known in [name for name in sys.modules if name == "models" or name.startswith("models.")]:
    del sys.modules[known]
kit = importlib.import_module("models.kit")
names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
kit.setup(ROOT, "mazekeep_placeholder", names)
for part in ("people", "defences", "buildings", "nature"):
    importlib.import_module("models." + part)
exported, linear, use_colors, OUT = kit.exported, kit.linear, kit.use_colors, kit.OUT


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


# The badge is a finished picture by now: drawn again only when asked for by name.
for badge in BADGES:
    if badge in names:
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
