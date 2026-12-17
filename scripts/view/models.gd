extends RefCounted
## Placeholder 3D models, built in Blender by tools/make_placeholder_models.py.
## Read at run time, so no editor import is needed. find() returns null when
## a type has no model; the views then draw a plain box.

const PATH := "res://assets/placeholder/placeholder_model_%s.glb"

static var _cache: Dictionary = {}
static var _paint: StandardMaterial3D
static var _built: Material
const PLAIN_PREFIXES := ["enemy_", "worker", "tree", "stump", "scatter_", "site_", "gate_"]


## The mesh for a structure type id (or "keep"), origin on the ground at the cell centre.
static func find(model_name: String) -> Mesh:
	if _cache.has(model_name):
		return _cache[model_name]
	var mesh: Mesh = null
	var path := PATH % model_name
	if FileAccess.file_exists(path):
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		if document.append_from_buffer(FileAccess.get_file_as_bytes(path), "", state) == OK:
			var scene := document.generate_scene(state)
			if scene != null:
				mesh = _first_mesh(scene)
				scene.free()
	if mesh != null:
		# Every model is one surface coloured through its vertex colours, so they
		# all share one material and a MultiMesh can tint each instance.
		for surface in mesh.get_surface_count():
			mesh.surface_set_material(surface, paint() if _is_plain(model_name) else built())
	_cache[model_name] = mesh
	return mesh


## Living things and things of the land keep the plain paint; what is built gets stonework.
static func _is_plain(model_name: String) -> bool:
	for prefix: String in PLAIN_PREFIXES:
		if model_name.begins_with(prefix):
			return true
	return false


## Shared material for built things: vertex colours with stonework in the
## stone-coloured parts. Plain paint when the shader or its texture is missing.
static func built() -> Material:
	if _built == null:
		var material := terrain("built")
		var masonry := texture("masonry")
		if material == null or masonry == null:
			_built = paint()
		else:
			material.set_shader_parameter("masonry_texture", masonry)
			if texture("wood") != null:
				material.set_shader_parameter("wood_texture", texture("wood"))
				material.set_shader_parameter("has_wood", true)
			if texture("iron") != null:
				material.set_shader_parameter("iron_texture", texture("iron"))
				material.set_shader_parameter("has_iron", true)
			if texture("roof") != null:
				material.set_shader_parameter("roof_texture", texture("roof"))
				material.set_shader_parameter("has_roof", true)
			_built = material
	return _built


static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.roughness = 0.85
	return _paint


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


static func _first_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D and node.mesh != null:
		return node.mesh
	for child in node.get_children():
		var found := _first_mesh(child)
		if found != null:
			return found
	return null
