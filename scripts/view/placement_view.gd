extends Node3D
## Lights up where the building in hand can go, for buildings that only fit in
## certain places (on a stone or iron site, on rock beside open ground). For
## buildings that fit on any open ground it shows nothing: that would light
## the whole map. One MultiMesh of flat tiles, pulsing.

const Grid = preload("res://scripts/core/grid.gd")
const Simulation = preload("res://scripts/sim/simulation.gd")

const COLOR := Color("ffe14a")
const LIFT := 0.06
const ROCK_LIFT := 1.36
const PULSE_SPEED := 3.5
const ALPHA_LOW := 0.22
const ALPHA_HIGH := 0.5

var _sim: Simulation
var _tiles: MultiMesh
var _material: StandardMaterial3D
var _type := ""
var _cells: Array[Vector2i] = []
var _time := 0.0
var _stale := false


func setup(simulation: Simulation) -> void:
	_sim = simulation
	_sim.grid.changed.connect(func() -> void: _stale = true)
	var tile := PlaneMesh.new()
	tile.size = Vector2.ONE
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_color = Color(COLOR, ALPHA_LOW)
	tile.material = _material
	_tiles = MultiMesh.new()
	_tiles.transform_format = MultiMesh.TRANSFORM_3D
	_tiles.mesh = tile
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = _tiles
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


## The build tool in hand, "" for none.
func show_for(type_id: String) -> void:
	_type = type_id
	_refresh()


## Top-left cells where the building in hand can go, when those are shown. For checks.
func places() -> Array[Vector2i]:
	return _cells


func _refresh() -> void:
	_stale = false
	_cells = []
	var def: Dictionary = _sim.structure_defs.get(_type, {})
	if _type != "" and def.get("placement", "floor") != "floor":
		for y in _sim.grid.height:
			for x in _sim.grid.width:
				if _sim.grid.place_error(Vector2i(x, y), def) == "":
					_cells.append(Vector2i(x, y))
	_tiles.instance_count = _cells.size()
	var size := Grid.footprint(def)
	for i in _cells.size():
		var lift := ROCK_LIFT if _sim.grid.get_terrain(_cells[i]) == Grid.Terrain.ROCK else LIFT
		_tiles.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(size.x, 1.0, size.y)), Grid.center_of(_cells[i], def) + Vector3(0.0, lift, 0.0)))


func _process(delta: float) -> void:
	if _type == "":
		return
	if _stale:
		_refresh()
	_time += delta
	_material.albedo_color.a = lerpf(ALPHA_LOW, ALPHA_HIGH, 0.5 + 0.5 * sin(_time * PULSE_SPEED))
