class_name EnemyArchitect
extends EnemyBase

## The Architect never chases. It wanders the maze and periodically opens
## or closes walls near its current position — gradually making familiar
## corridors unrecognizable without ever confronting the player directly.
## Its danger is purely psychological: spatial memory becomes unreliable.

@export var shift_interval: float = 3.8

var _shift_timer: float = 0.0

# Visual identity: dull violet — present but not threatening
var _color := Color(0.6, 0.2, 0.9, 0.85)


func _ready() -> void:
	if sprite:
		sprite.modulate = _color


func _on_state_enter(s: State) -> void:
	# Architect ignores ALERT and CHASE — redirect immediately to PATROL.
	# Must call before super so we don't path-to-player via State.CHASE entry.
	if s == State.ALERT or s == State.CHASE:
		set_state(State.PATROL)
		return
	super._on_state_enter(s)


func _state_process(delta: float) -> void:
	_shift_timer += delta
	if _shift_timer >= shift_interval and UpdateScheduler.is_my_turn(self):
		_shift_timer = 0.0
		_do_local_shift()

	match current_state:
		State.PATROL:
			if _path_done():
				_next_patrol_step()
		State.IDLE:
			if _state_timer > 2.5:
				set_state(State.PATROL)
		State.ALERT, State.CHASE:
			set_state(State.PATROL)
		State.SEARCH, State.RETURN:
			set_state(State.PATROL)


func _check_line_of_sight() -> void:
	pass  # Architect never reacts to sight


func _check_hearing() -> void:
	pass  # Architect is deaf to the player


func _do_local_shift() -> void:
	var gen: MazeGenerator = GameManager.maze_generator
	if gen == null:
		return

	var dirs = [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]
	dirs.shuffle()

	for d in dirs:
		var wp = grid_pos + d
		if wp.x < 1 or wp.x >= gen.width - 1 or wp.y < 1 or wp.y >= gen.height - 1:
			continue

		var cell = gen.get_cell(wp.x, wp.y)

		if cell == MazeGenerator.CellType.WALL:
			# Open wall only if it connects two walkable areas (avoids dead stubs)
			var path_neighbors = 0
			for d2 in dirs:
				var np = wp + d2
				if np.x >= 0 and np.x < gen.width and np.y >= 0 and np.y < gen.height:
					if gen.get_cell(np.x, np.y) != MazeGenerator.CellType.WALL:
						path_neighbors += 1
			if path_neighbors >= 2:
				gen.shift_wall(wp.x, wp.y, true)
				AdaptationEngine.wall_shifted.emit(wp, false)
				AdaptationEngine.raise_tension(0.05)
				return

		elif cell == MazeGenerator.CellType.PATH:
			gen.shift_wall(wp.x, wp.y, false)
			AdaptationEngine.wall_shifted.emit(wp, true)
			AdaptationEngine.raise_tension(0.08)
			return
