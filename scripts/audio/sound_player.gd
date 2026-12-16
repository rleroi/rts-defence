extends Node
## Plays sounds for what happens in the game. Listens to the simulation and the
## grid; the game scene calls play() for interface sounds.
## A small pool of players and a minimum gap per sound keep three hundred dying
## enemies from stacking into noise. World sounds are quieter the further they
## are from where the camera looks.

const Simulation = preload("res://scripts/sim/simulation.gd")
const Enemy = preload("res://scripts/sim/enemy.gd")
const Sounds = preload("res://scripts/audio/sounds.gd")

const POOL := 12
## Seconds that must pass before the same sound plays again.
const DEFAULT_GAP := 0.05
const GAPS := {"arrow": 0.07, "death": 0.09, "spikes": 0.08, "fire": 0.25, "hit": 0.1, "mortar": 0.12, "bolt": 0.1, "snare": 0.1,
		"combo": 0.15, "build": 0.04, "collapse": 0.2, "keep_hit": 0.25, "error": 0.2}
## Sound per structure type when it shoots or goes off.
const SHOT_SOUNDS := {"ballista": "bolt", "mortar": "mortar"}
const TRAP_SOUNDS := {"fire_vent": "fire", "spike_trap": "spikes", "snare": "snare", "swing_log": "hit", "": "hit"}
## World sounds fade to nothing over this many cells from the camera focus.
const HEARING_CELLS := 45.0
const QUIET_FLOOR := 0.12

var volume := 0.8: set = set_volume
var muted := false: set = set_muted
## Sounds asked for and actually started, by name (for tests).
var played := {}

var _sim: Simulation
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last := {}
var _clock := 0.0
var _keep_health := 0
var _phase := -1
## Returns the cell the camera looks at; set by the game scene.
var focus: Callable


func setup(simulation: Simulation) -> void:
	_sim = simulation
	_keep_health = simulation.keep_health
	_phase = simulation.phase
	for i in POOL:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)
	_apply_volume()
	simulation.shot_fired.connect(_on_shot)
	simulation.trap_triggered.connect(_on_trap)
	simulation.enemy_removed.connect(_on_enemy_removed)
	simulation.combo_scored.connect(func(enemy: Enemy, _kinds: int, _gold: int): play("combo", enemy.pos))
	simulation.state_changed.connect(_on_state_changed)
	simulation.wave_ended.connect(func(_report: Dictionary): play("cleared"))
	simulation.player_action.connect(_on_player_action)
	simulation.grid.structure_removed.connect(_on_structure_removed)


func _process(delta: float) -> void:
	_clock += delta


func set_volume(value: float) -> void:
	volume = clampf(value, 0.0, 1.0)
	_apply_volume()


func set_muted(value: bool) -> void:
	muted = value
	_apply_volume()


## Plays a sound unless the same one played a moment ago. `at` is a board
## position for world sounds; leave it out for interface sounds.
## Returns true when it was started.
func play(sound_name: String, at: Vector2 = Vector2.INF) -> bool:
	if _clock - float(_last.get(sound_name, -10.0)) < float(GAPS.get(sound_name, DEFAULT_GAP)):
		return false
	var loudness := 1.0
	if at != Vector2.INF and focus.is_valid():
		var away: float = at.distance_to(focus.call())
		loudness = clampf(1.0 - away / HEARING_CELLS, 0.0, 1.0)
		if loudness < QUIET_FLOOR:
			return false
	var stream := Sounds.find(sound_name)
	if stream == null or _players.is_empty():
		return false
	_last[sound_name] = _clock
	played[sound_name] = int(played.get(sound_name, 0)) + 1
	var player := _players[_next]
	_next = (_next + 1) % _players.size()
	player.stream = stream
	player.volume_db = linear_to_db(maxf(loudness, 0.001))
	player.pitch_scale = randf_range(0.94, 1.06)
	if player.is_inside_tree():
		player.play()
	return true


func _apply_volume() -> void:
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(bus, muted)
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.0001)))


func _on_shot(from_cell: Vector2i, _enemy: Enemy) -> void:
	var structure = _sim.grid.structure_at(from_cell)
	play(SHOT_SOUNDS.get(structure.type if structure != null else "", "arrow"), Vector2(from_cell))


func _on_trap(cell: Vector2i) -> void:
	var structure = _sim.grid.structure_at(cell)
	play(TRAP_SOUNDS.get(structure.type if structure != null else "", "spikes"), Vector2(cell))


func _on_enemy_removed(enemy: Enemy) -> void:
	if enemy.hp <= 0.0:
		play("death", enemy.pos)


func _on_structure_removed(cell: Vector2i) -> void:
	if not _sim.selling:
		play("collapse", Vector2(cell))


func _on_player_action(kind: String, _data: Dictionary) -> void:
	match kind:
		"place":
			play("build")
		"sell", "trade":
			play("sell")
		"upgrade":
			play("upgrade")
		"repair", "repair_all":
			play("repair")


func _on_state_changed() -> void:
	if _sim.keep_health < _keep_health:
		play("keep_hit")
	_keep_health = _sim.keep_health
	if _sim.phase != _phase:
		_phase = _sim.phase
		match _phase:
			Simulation.Phase.WAVE:
				play("horn")
			Simulation.Phase.WON:
				play("victory")
			Simulation.Phase.LOST:
				play("defeat")
