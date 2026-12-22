extends RefCounted
## Placeholder 3D models, built in Blender by tools/make_placeholder_models.py.
## Read at run time, so no editor import is needed. find() returns null when
## a type has no model; the views then draw a plain box.

const PATH := "res://assets/placeholder/placeholder_model_%s.glb"
## Texture of the model shader -> file it comes from (placeholder_texture_<name>.png).
const TEXTURES := {"masonry_texture": "masonry", "wood_texture": "wood", "iron_texture": "iron", "roof_texture": "roof", "rock_texture": "rock",
		"bark_texture": "bark", "cloth_texture": "cloth", "leather_texture": "leather", "leaves_texture": "leaves", "plaster_texture": "plaster", "thatch_texture": "thatch"}

static var _cache: Dictionary = {}
static var _material: Material


## The mesh for a structure type id (or "keep"), origin on the ground at the cell centre.
static func find(model_name: String) -> Mesh:
	if _cache.has(model_name):
		return _cache[model_name]
	var mesh: Mesh = null
	var path := PATH % model_name
	if FileAccess.file_exists(path):
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		if document.append_from_buffer(FileAccess.get_file_as_bytes(path), "", state) == OK and not state.meshes.is_empty():
			# Coarser versions for far away; the renderer picks one by size on screen.
			var made: ImporterMesh = state.meshes[0].mesh
			made.generate_lods(60.0, 25.0, [])
			mesh = made.get_mesh()
	if mesh != null:
		# Every model is one surface coloured through its vertex colours, so they
		# all share one material and a MultiMesh can tint each instance.
		for surface in mesh.get_surface_count():
			mesh.surface_set_material(surface, material())
	_cache[model_name] = mesh
	return mesh


## The one material of all models: vertex colours, textures by the kind of stuff
## (stone, wood, cloth ...) and moving limbs, see placeholder_model.gdshader.
## Plain paint when the shader file is missing.
static func material() -> Material:
	if _material == null:
		var made := terrain("model")
		if made == null:
			var paint := StandardMaterial3D.new()
			paint.vertex_color_use_as_albedo = true
			paint.roughness = 0.85
			_material = paint
		else:
			var complete := true
			for parameter: String in TEXTURES:
				var image := texture(TEXTURES[parameter])
				if image == null:
					complete = false
				else:
					made.set_shader_parameter(parameter, image)
			made.set_shader_parameter("has_textures", complete)
			_material = made
	return _material


## Moves flags, smoke, fire, wings and leaves along: seconds of game time so far.
static func set_clock(seconds: float) -> void:
	if material() is ShaderMaterial:
		material().set_shader_parameter("clock", seconds)


## Terrain shader material from assets/placeholder (ground, rock, water), or
## null when the shader file is missing.
static func terrain(shader_name: String, parameters: Dictionary = {}) -> ShaderMaterial:
	var path := "res://assets/placeholder/placeholder_%s.gdshader" % shader_name
	if not FileAccess.file_exists(path):
		return null
	var shader := Shader.new()
	shader.code = FileAccess.get_file_as_string(path)
	var material := ShaderMaterial.new()
	material.shader = shader
	for parameter in parameters:
		material.set_shader_parameter(parameter, parameters[parameter])
	return material


## A ground texture cut by tools/cut_placeholder_textures.gd, with mipmaps, or
## null when there is none of that name.
static func texture(texture_name: String) -> Texture2D:
	var key := "texture:%s" % texture_name
	if not _cache.has(key):
		var path := "res://assets/placeholder/placeholder_texture_%s.png" % texture_name
		var made: Texture2D = null
		if FileAccess.file_exists(path):
			var image := Image.new()
			if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
				image.generate_mipmaps()
				made = ImageTexture.create_from_image(image)
		_cache[key] = made
	return _cache[key]
