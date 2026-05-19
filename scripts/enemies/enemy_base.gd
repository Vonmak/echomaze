class_name EnemyBase
extends CharacterBody2D

## State machine base for all enemy types.
## Subclasses override _on_state_enter / _on_state_exit / _state_process.

enum State {
	IDLE,
	PATROL,
	ALERT,        # heard something, turning to investigate
	CHASE,
	SEARCH,       # lost the player, checking last known position
	RETURN,       # going back to spawn
}

signal caught_player
signal state_changed(new_state: State)

const CELL = MazeRenderer.CELL

@export var move_speed:    float = 180.0
@export var chase_speed:   float = 260.0
@export var sight_range:   int   = 5     # cells
@export var hearing_range: int   = 3     # cells for sound events
@export var patrol_radius: int   = 6

@onready var sprite: Sprite2D = $Sprite

var current_state: State = State.IDLE
var grid_pos: Vector2i   = Vector2i.ZERO
var spawn_pos: Vector2i  = Vector2i.ZERO

var _grid: Array   = []
var _grid_w: int   = 0
var _grid_h: int   = 0
var _astar: AStarPathfinder = null
var _player_ref: Player    = null
var _renderer: MazeRenderer = null

var _path: Array          = []      # current movement path (Vector2i list)
var _path_index: int      = 0
var _target_world: Vector2 = Vector2.ZERO
var _moving: bool          = false

var _last_known_player: Vector2i = Vector2i(-1, -1)
var _state_timer: float   = 0.0
var _patrol_waypoints: Array = []
var _patrol_idx: int      = 0

var _path_timer: float = 0.0     # throttles A* recalculation
var _los_timer: float  = 0.0     # throttles line-of-sight checks
const PATH_INTERVAL = 0.25
const LOS_INTERVAL  = 0.10

# UpdateScheduler slot — assigned in setup(), used to stagger expensive ops
var _sched_slot: int = -1


func setup(grid: Array, w: int, h: int, astar: AStarPathfinder,
		player: Player, renderer: MazeRenderer) -> void:
	_grid     = grid
	_grid_w   = w
	_grid_h   = h
	_astar    = astar
	_player_ref = player
	_renderer  = renderer
	spawn_pos  = grid_pos
	_sched_slot = UpdateScheduler.register(self)
	_build_patrol_route()
	set_state(State.PATROL)


func _physics_process(delta: float) -> void:
	_state_timer  += delta
	_path_timer   += delta
	_los_timer    += delta
	_follow_path(delta)
	_state_process(delta)


# ── State machine ────────────────────────────────────────────────────────────

func set_state(new_state: State) -> void:
	if new_state == current_state:
		return
	_on_state_exit(current_state)
	current_state = new_state
	_state_timer  = 0.0
	state_changed.emit(new_state)
	_on_state_enter(new_state)


func _on_state_enter(s: State) -> void:
	match s:
		State.IDLE:
			_path.clear()
		State.PATROL:
			_next_patrol_step()
		State.ALERT:
			_path.clear()
		State.CHASE:
			_path_to_player()
		State.SEARCH:
			if _last_known_player != Vector2i(-1, -1):
				_path = _astar.find_path(grid_pos, _last_known_player)
				_path_index = 0
		State.RETURN:
			_path = _astar.find_path(grid_pos, spawn_pos)
			_path_index = 0


func _on_state_exit(_s: State) -> void:
	pass  # subclasses may override


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		UpdateScheduler.unregister(self)


func _state_process(delta: float) -> void:
	match current_state:
		State.IDLE:
			if _state_timer > 1.5:
				set_state(State.PATROL)
			_check_line_of_sight()

		State.PATROL:
			_check_line_of_sight()
			_check_hearing()
			if _path_done():
				_next_patrol_step()

		State.ALERT:
			if _state_timer > 0.8:
				set_state(State.CHASE)

		State.CHASE:
			if _path_timer >= PATH_INTERVAL and UpdateScheduler.is_my_turn(self):
				_path_timer = 0.0
				_path_to_player()
			_check_player_caught()
			if _los_timer >= LOS_INTERVAL and UpdateScheduler.is_my_turn(self):
				_los_timer = 0.0
				if not _can_see_player():
					_last_known_player = _player_ref.grid_pos
					set_state(State.SEARCH)

		State.SEARCH:
			if _path_done():
				set_state(State.RETURN)
			_check_line_of_sight()

		State.RETURN:
			if _path_done():
				grid_pos = spawn_pos
				position = _renderer.cell_to_world(grid_pos)
				set_state(State.IDLE)


# ── Movement ─────────────────────────────────────────────────────────────────

func _follow_path(delta: float) -> void:
	if _path.is_empty() or _path_index >= _path.size():
		_moving = false
		return

	var target_cell: Vector2i = _path[_path_index]
	_target_world = _renderer.cell_to_world(target_cell)

	var spd = chase_speed if current_state == State.CHASE else move_speed
	var dist = position.distance_to(_target_world)

	if dist < 4.0:
		position  = _target_world
		grid_pos  = target_cell
		_path_index += 1
		_moving = false
	else:
		velocity = position.direction_to(_target_world) * spd
		move_and_slide()
		_moving = true


func _path_done() -> bool:
	return _path.is_empty() or _path_index >= _path.size()


func _path_to_player() -> void:
	if _player_ref == null:
		return
	_path = _astar.find_path(grid_pos, _player_ref.grid_pos)
	_path_index = 0


# ── Perception ───────────────────────────────────────────────────────────────

func _can_see_player() -> bool:
	if _player_ref == null:
		return false
	var d = grid_pos.distance_to(_player_ref.grid_pos)
	if d > sight_range:
		return false
	# Raycast along cells
	return _los_clear(grid_pos, _player_ref.grid_pos)


func _check_line_of_sight() -> void:
	if _los_timer < LOS_INTERVAL or not UpdateScheduler.is_my_turn(self):
		return
	_los_timer = 0.0
	if _can_see_player():
		AdaptationEngine.raise_tension(0.15)
		set_state(State.ALERT)


func _check_hearing() -> void:
	if _player_ref == null:
		return
	if _los_timer < LOS_INTERVAL or not UpdateScheduler.is_my_turn(self):
		return
	if grid_pos.distance_to(_player_ref.grid_pos) <= hearing_range:
		if not _can_see_player():
			set_state(State.ALERT)


func _check_player_caught() -> void:
	if _player_ref == null:
		return
	if grid_pos == _player_ref.grid_pos or \
			position.distance_to(_player_ref.position) < CELL * 0.4:
		PlayerAnalyzer.record_death(_player_ref.grid_pos)
		AdaptationEngine.raise_tension(0.4)
		caught_player.emit()


func _los_clear(from: Vector2i, to: Vector2i) -> bool:
	# Bresenham line walk through grid cells
	var dx = abs(to.x - from.x)
	var dy = abs(to.y - from.y)
	var sx = 1 if to.x > from.x else -1
	var sy = 1 if to.y > from.y else -1
	var err = dx - dy
	var cx = from.x
	var cy = from.y

	while cx != to.x or cy != to.y:
		if _grid[cx][cy] == MazeGenerator.CellType.WALL:
			return false
		var e2 = 2 * err
		if e2 > -dy:
			err -= dy
			cx  += sx
		if e2 < dx:
			err += dx
			cy  += sy
	return true


# ── Patrol ───────────────────────────────────────────────────────────────────

func _build_patrol_route() -> void:
	var reachable = _astar.reachable_cells(spawn_pos, patrol_radius)
	if reachable.is_empty():
		_patrol_waypoints = [spawn_pos]
		return
	# Pick a few random waypoints within range
	reachable.shuffle()
	_patrol_waypoints = reachable.slice(0, min(4, reachable.size()))
	_patrol_idx = 0


func _next_patrol_step() -> void:
	if _patrol_waypoints.is_empty():
		set_state(State.IDLE)
		return
	var wp: Vector2i = _patrol_waypoints[_patrol_idx % _patrol_waypoints.size()]
	_path = _astar.find_path(grid_pos, wp)
	_path_index = 0
	_patrol_idx += 1
