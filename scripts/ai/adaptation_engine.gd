## Autoload singleton — reads PlayerAnalyzer and modifies the game world
## in response to observed player patterns.  All changes are driven by
## clear behavioral triggers so the maze "feels alive" without being unfair.
extends Node

signal wall_shifted(cell: Vector2i, is_now_wall: bool)
signal enemy_behavior_updated(params: Dictionary)
signal tension_changed(level: float)   # 0..1

# Current tension scalar read by AudioManager and visual effects
var tension: float = 0.0

# Params snapshot passed to EnemySpawner each level
var _current_params: Dictionary = {
	"enemy_count":   1,
	"enemy_speed":   1.0,
	"patrol_radius": 6,
	"predictive":    false,
}

var _maze_ref: MazeGenerator = null
var _shift_timer: float = 0.0
const SHIFT_INTERVAL_MIN = 8.0
const SHIFT_INTERVAL_MAX = 20.0
var _next_shift_at: float = 12.0


func _ready() -> void:
	pass


func bind_maze(gen: MazeGenerator) -> void:
	_maze_ref = gen
	_shift_timer = 0.0
	_next_shift_at = _rand_shift_interval()


func _process(delta: float) -> void:
	_update_tension(delta)
	_tick_wall_shift(delta)


# ── Per-level parameter calculation ────────────────────────────────────────

func get_params_for_level(level: int) -> Dictionary:
	var p = PlayerAnalyzer.profile
	var params = _current_params.duplicate()

	# Base scaling with level
	params["enemy_count"]   = 1 + int(level / 3)
	params["enemy_speed"]   = 1.0 + level * 0.06
	params["patrol_radius"] = 6 + level

	# Rusher → enemies park on shortest paths
	if PlayerAnalyzer.is_rusher():
		params["enemy_speed"] = minf(params["enemy_speed"] * 1.2, 2.5)
		params["predictive"]  = true

	# Explorer → more enemies, wider patrols
	if PlayerAnalyzer.is_explorer():
		params["enemy_count"]   += 1
		params["patrol_radius"] += 4

	# Pattern player → enemies teleport to habitual corridors
	if PlayerAnalyzer.is_pattern_player():
		params["predictive"] = true

	# Cautious player → slightly fewer enemies but they're faster
	if PlayerAnalyzer.is_cautious():
		params["enemy_count"] = max(1, params["enemy_count"] - 1)
		params["enemy_speed"] = minf(params["enemy_speed"] * 1.15, 2.5)

	_current_params = params
	enemy_behavior_updated.emit(params)
	return params


func apply_maze_modifications(gen: MazeGenerator) -> void:
	bind_maze(gen)

	# Soft lure near exit — attracts rushers off the shortest path
	if PlayerAnalyzer.is_rusher():
		_block_direct_corridor(gen)

	# Trap turn junctions the player naturally drifts toward
	if PlayerAnalyzer.prefers_left():
		_bias_traps_on_side(gen, -1)
	elif PlayerAnalyzer.prefers_right():
		_bias_traps_on_side(gen, 1)

	# Open deceptive branches near worn paths (never close habitual cells)
	if PlayerAnalyzer.is_pattern_player():
		_disrupt_habitual_paths(gen)

	# Explorers find a deep bonus — rewards the behavior
	if PlayerAnalyzer.is_explorer():
		_place_deep_reward(gen)

	# False safety — betray cells the player visited once and feels safe about.
	# Only activates after the player has built up a heatmap (session 2+).
	if PlayerAnalyzer.profile["sessions"] >= 2:
		_place_false_safety_traps(gen)


# ── Tension system ──────────────────────────────────────────────────────────

func raise_tension(amount: float) -> void:
	tension = clampf(tension + amount, 0.0, 1.0)
	tension_changed.emit(tension)


func lower_tension(amount: float) -> void:
	tension = clampf(tension - amount, 0.0, 1.0)
	tension_changed.emit(tension)


func _update_tension(delta: float) -> void:
	# Natural decay
	var new_t = clampf(tension - delta * 0.03, 0.0, 1.0)
	if abs(new_t - tension) > 0.001:
		tension = new_t
		tension_changed.emit(tension)


# ── Wall-shift (the "living maze" mechanic) ─────────────────────────────────

func _tick_wall_shift(delta: float) -> void:
	if _maze_ref == null:
		return
	_shift_timer += delta
	if _shift_timer < _next_shift_at:
		return
	_shift_timer = 0.0
	_next_shift_at = _rand_shift_interval()

	# Only shift when the player is likely not watching (high tension = don't shift)
	if tension > 0.7:
		return

	_do_wall_shift()
	raise_tension(0.1)


func _do_wall_shift() -> void:
	var habitual = PlayerAnalyzer.most_visited(8)
	if habitual.is_empty():
		return

	# Pick a wall-adjacent cell near a habitual path
	for pos in habitual:
		for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
			var wp = pos + d
			if _maze_ref.get_cell(wp.x, wp.y) == MazeGenerator.CellType.WALL:
				# Open it — creates a new confusing route
				_maze_ref.shift_wall(wp.x, wp.y, true)
				wall_shifted.emit(wp, false)
				return

		# Or close a cell near the habitual path
		if _maze_ref.get_cell(pos.x, pos.y) == MazeGenerator.CellType.PATH:
			_maze_ref.shift_wall(pos.x, pos.y, false)
			wall_shifted.emit(pos, true)
			return


func _rand_shift_interval() -> float:
	return randf_range(SHIFT_INTERVAL_MIN, SHIFT_INTERVAL_MAX)


# ── Maze modification helpers ───────────────────────────────────────────────
# All modifications use SOFT manipulation: the player should suspect the maze
# is intelligent, not be able to prove it is unfair.  Direct punishments
# (blocking a path mid-run, flooding a side with traps) create "it cheats"
# feelings.  Indirect lures and delayed traps do not.

func _block_direct_corridor(gen: MazeGenerator) -> void:
	# Soft version: place an attractive reward 3–4 cells off the direct line,
	# then place a trap one cell before it.  Rushers are lured into a detour
	# rather than having their route forcibly closed.
	var exits = gen.get_all_cells_of_type(MazeGenerator.CellType.EXIT)
	if exits.is_empty():
		return
	var goal: Vector2i = exits[0]

	# Find a dead-end branch near the exit quadrant to put the lure
	var lure_pos = Vector2i(-1, -1)
	var trap_pos = Vector2i(-1, -1)
	for x in range(goal.x - 6, min(goal.x + 2, gen.width - 1)):
		for y in range(goal.y - 6, min(goal.y + 2, gen.height - 1)):
			if x < 1 or y < 1:
				continue
			if gen.get_cell(x, y) != MazeGenerator.CellType.PATH:
				continue
			# Count exits from this cell
			var exits_count = 0
			var dead_neighbor = Vector2i(-1, -1)
			for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
				var np = Vector2i(x + d.x, y + d.y)
				if gen.get_cell(np.x, np.y) != MazeGenerator.CellType.WALL:
					exits_count += 1
					dead_neighbor = np
			if exits_count == 1 and dead_neighbor != Vector2i(-1, -1):
				lure_pos = Vector2i(x, y)
				trap_pos = dead_neighbor
				break
		if lure_pos != Vector2i(-1, -1):
			break

	if lure_pos != Vector2i(-1, -1):
		gen.set_cell(lure_pos.x, lure_pos.y, MazeGenerator.CellType.REWARD)
	if trap_pos != Vector2i(-1, -1) and \
			gen.get_cell(trap_pos.x, trap_pos.y) == MazeGenerator.CellType.PATH:
		gen.set_cell(trap_pos.x, trap_pos.y, MazeGenerator.CellType.TRAP)


func _bias_traps_on_side(gen: MazeGenerator, side: int) -> void:
	# Soft version: instead of flooding a fixed column, find PATH cells that
	# specifically sit at a left-turn or right-turn junction and place traps
	# on a subset of them (max 3 per level so it's never obvious).
	var dirs_forward = [Vector2i(0,-1), Vector2i(0,1), Vector2i(1,0), Vector2i(-1,0)]
	var turn_dir = Vector2i(-1, 0) if side < 0 else Vector2i(1, 0)
	var candidates: Array = []

	for x in range(1, gen.width - 1):
		for y in range(1, gen.height - 1):
			if gen.get_cell(x, y) != MazeGenerator.CellType.PATH:
				continue
			var pos = Vector2i(x, y)
			# A turn junction: the turn direction is open AND at least one
			# forward direction is also open.
			var turn_open = gen.get_cell(x + turn_dir.x, y + turn_dir.y) != MazeGenerator.CellType.WALL
			var fwd_open  = false
			for fwd in dirs_forward:
				if fwd != turn_dir and gen.get_cell(x + fwd.x, y + fwd.y) != MazeGenerator.CellType.WALL:
					fwd_open = true
					break
			if turn_open and fwd_open:
				candidates.append(pos)

	candidates.shuffle()
	var place_count = min(3, candidates.size())
	for i in range(place_count):
		gen.set_cell(candidates[i].x, candidates[i].y, MazeGenerator.CellType.TRAP)


func _disrupt_habitual_paths(gen: MazeGenerator) -> void:
	# Soft version: open a NEW adjacent wall next to habitual cells, creating
	# a deceptive-looking shortcut.  The player's memory says "I go this way"
	# but the layout has quietly changed around them.
	var habitual = PlayerAnalyzer.most_visited(4)
	var opened = 0
	for pos in habitual:
		if opened >= 2:   # shift at most 2 walls per level
			break
		for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
			var wp = Vector2i(pos.x + d.x, pos.y + d.y)
			if gen.get_cell(wp.x, wp.y) == MazeGenerator.CellType.WALL:
				# Open it — creates a new branch the player doesn't expect
				gen.shift_wall(wp.x, wp.y, true)
				opened += 1
				break


func _place_deep_reward(gen: MazeGenerator) -> void:
	# Walk to a dead-end (exactly one walkable neighbor) and place bonus
	for x in range(1, gen.width - 1):
		for y in range(1, gen.height - 1):
			if gen.get_cell(x, y) != MazeGenerator.CellType.PATH:
				continue
			var walkable_nb = 0
			for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
				if gen.get_cell(x + d.x, y + d.y) != MazeGenerator.CellType.WALL:
					walkable_nb += 1
			if walkable_nb == 1:
				gen.set_cell(x, y, MazeGenerator.CellType.REWARD)
				return


# False safety: cells the player visited only once feel "explored and safe."
# Placing a trap there creates betrayal without feeling random — the player
# walked past it once before, so it feels like the maze "remembered."
func _place_false_safety_traps(gen: MazeGenerator) -> void:
	var safe_feeling = PlayerAnalyzer.low_frequency_cells(8)
	if safe_feeling.is_empty():
		return
	safe_feeling.shuffle()
	var placed = 0
	for pos in safe_feeling:
		if placed >= 2:
			break
		if gen.get_cell(pos.x, pos.y) == MazeGenerator.CellType.PATH:
			gen.set_cell(pos.x, pos.y, MazeGenerator.CellType.TRAP)
			placed += 1
