extends SceneTree
## Dev tool: lays models out in rows under the game's light, saves a picture, quits.
## godot --path . --script tests/model_sheet.gd -- /absolute/out.png [size <metres per cell>] [walk|strike <radians>] <model name> ...

const Models = preload("res://scripts/view/models.gd")

var _frames := 0


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var names: Array = []
	var size := 1.3
	var custom := Color(0.0, 0.0, 0.0, 0.0)
	var i := 1
	while i < args.size():
		match args[i]:
			"size":
				i += 1
				size = float(args[i])
			"walk":
				i += 1
				custom = Color(float(args[i]), 1.0, 0.0, 0.0)
			"strike":
				i += 1
				custom = Color(0.0, 0.0, float(args[i]), 1.0)
			_:
				names.append(args[i])
		i += 1
	var stage: Node = load("res://scripts/main.gd").new()
	# Only the light of the game scene, not the game.
	var holder := Node3D.new()
	stage._add_environment.call_deferred()
	for child in stage.get_children():
		stage.remove_child(child)
		holder.add_child(child)
	root.add_child(holder)
	_light.call_deferred(stage, holder)
	var across := ceili(sqrt(names.size() * 1.7))
	var down := ceili(float(names.size()) / across)
	for n in names.size():
		var model := Models.find(names[n])
		if model == null:
			print("no model ", names[n])
			continue
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.use_custom_data = true
		multimesh.mesh = model
		multimesh.instance_count = 1
		# People are turned three quarters toward the camera.
		var turn := PI * 0.82 if names[n].begins_with("enemy") or names[n] == "worker" else 0.0
		multimesh.set_instance_transform(0, Transform3D(Basis(Vector3.UP, turn), Vector3((n % across - (across - 1) * 0.5) * size, 0.0, (n / across - (down - 1) * 0.5) * size)))
		multimesh.set_instance_color(0, Color.WHITE)
		multimesh.set_instance_custom_data(0, custom)
		var node := MultiMeshInstance3D.new()
		node.multimesh = multimesh
		holder.add_child(node)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(60.0, 60.0)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("6b7a45")
	floor_mesh.material = paint
	var ground := MeshInstance3D.new()
	ground.mesh = floor_mesh
	holder.add_child(ground)
	var camera := Camera3D.new()
	camera.fov = 30.0
	holder.add_child(camera)
	var away := maxf(across * size / 1.7, down * size) * 1.75 + 0.8
	camera.look_at_from_position(Vector3(0.0, away * 0.78, away * 0.75), Vector3(0.0, size * 0.18, 0.0))
	camera.make_current()


func _light(stage: Node, holder: Node) -> void:
	for child in stage.get_children():
		stage.remove_child(child)
		holder.add_child(child)
	stage.free()


func _process(_delta: float) -> bool:
	_frames += 1
	Models.set_clock(_frames / 60.0 + 1.0)
	if _frames == 25:
		root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
		return true
	return false
