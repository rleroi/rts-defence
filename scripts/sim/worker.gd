extends RefCounted
## One of the player's workers. Belongs to a gathering building or a weapon that
## needs a crew (its home), walks there from the stronghold and then works on its own.

enum State { TO_HOME, SEEK, TO_TREE, CHOP, RETURN, MINE, IDLE, CREW }

var home := Vector2i.ZERO
var gather: Dictionary = {}
var resource := "wood"
var state: int = State.TO_HOME
## Position in board units (cell centre is x + 0.5, y + 0.5).
var pos := Vector2.ZERO
var path: Array[Vector2i] = []
var path_index := 0
var timer := 0.0
var tree := Vector2i(-1, -1)
var carrying := 0


## Serves a weapon instead of gathering.
func is_crew() -> bool:
	return resource == ""


func is_idle() -> bool:
	return state == State.IDLE
