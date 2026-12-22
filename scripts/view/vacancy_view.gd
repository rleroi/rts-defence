extends Node3D
## A floating "!" over every work building that is not producing and every weapon without a crew. The colour
## tells why (red: no housing, orange: no way there, yellow: no trees left);
## the HUD warnings and the hover text spell it out.

const Grid = preload("res://scripts/core/grid.gd")
const Simulation = preload("res://scripts/sim/simulation.gd")

const SIGNS := {
	"housing": Color("ff4a3a"),
	"route": Color("ff9a3a"),
	"no_trees": Color("ffe04a"),
}
const REFRESH_SECONDS := 0.5
const HEIGHT := 1.7

var _sim: Simulation
var _signs: Dictionary = {}  # cell -> Label3D
var _wait := 0.0
var _time := 0.0


func setup(simulation: Simulation) -> void:
	_sim = simulation


## The reason shown over this cell, or "" when it has no sign. For checks.
func sign_reason(cell: Vector2i) -> String:
	return _signs[cell].get_meta("reason") if _signs.has(cell) else ""


func _process(delta: float) -> void:
	if _sim == null:
		return
	_time += delta
	_wait -= delta
	if _wait <= 0.0:
		_wait = REFRESH_SECONDS
		_refresh()
	for cell: Vector2i in _signs:
		_signs[cell].position.y = HEIGHT + sin(_time * 3.0 + cell.x) * 0.08


func _refresh() -> void:
	var wanted := {}
	for cell: Vector2i in _sim.grid.structures:
		if _sim.grid.structures[cell].def.has("gather") or _sim.grid.structures[cell].def.has("crew"):
			var status := _sim.workforce.status(cell)
			if SIGNS.has(status):
				wanted[cell] = status
	for cell: Vector2i in _signs.keys():
		if not wanted.has(cell):
			_signs[cell].queue_free()
			_signs.erase(cell)
	for cell: Vector2i in wanted:
		if not _signs.has(cell):
			var label := Label3D.new()
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.no_depth_test = true
			label.fixed_size = true
			label.pixel_size = 0.0011
			label.font_size = 56
			label.outline_size = 16
			label.text = "!"
			label.position = Grid.center_of(cell, _sim.grid.structures[cell].def) + Vector3(0.0, HEIGHT, 0.0)
			add_child(label)
			_signs[cell] = label
		_signs[cell].set_meta("reason", wanted[cell])
		_signs[cell].modulate = SIGNS[wanted[cell]]
