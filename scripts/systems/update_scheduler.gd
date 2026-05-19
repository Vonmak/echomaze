## Autoload singleton — frame-budget round-robin for enemy expensive ops.
## Each enemy registers on setup and gets a slot index.
## Only the "active" slot runs expensive work (A*, LOS) that frame.
## With 4 enemies: each gets a full update at 60/4 = 15 fps — imperceptible
## to gameplay, halves worst-case frame spikes vs. all-enemies-every-frame.
extends Node

var _agents: Array  = []
var _cursor: int    = 0


func _physics_process(_delta: float) -> void:
	if _agents.size() > 1:
		_cursor = (_cursor + 1) % _agents.size()


func register(agent: Node) -> int:
	_agents.append(agent)
	return _agents.size() - 1   # slot index returned to the caller


func unregister(agent: Node) -> void:
	var idx = _agents.find(agent)
	if idx < 0:
		return
	_agents.remove_at(idx)
	# Remap all subsequent agents would break their stored slots,
	# so we leave gaps and only shrink when empty.
	if _agents.is_empty():
		_cursor = 0


# Call this instead of the old _los_timer / _path_timer checks.
# Returns true when this agent's turn comes up in the rotation.
func is_my_turn(agent: Node) -> bool:
	if _agents.size() <= 1:
		return true
	var idx = _agents.find(agent)
	if idx < 0:
		return true   # unregistered agents always get to run
	return idx == _cursor


func clear() -> void:
	_agents.clear()
	_cursor = 0
