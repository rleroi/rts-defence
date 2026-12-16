extends RefCounted
## Placeholder 3D models, built in Blender by tools/make_placeholder_models.py.
## Read at run time, so no editor import is needed. find() returns null when
## a type has no model; the views then draw a plain box.

const PATH := "res://assets/placeholder/placeholder_model_%s.glb"

static var _cache: Dictionary = {}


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
	_cache[model_name] = mesh
	return mesh


static func _first_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D and node.mesh != null:
		return node.mesh
	for child in node.get_children():
		var found := _first_mesh(child)
		if found != null:
			return found
	return null
