class_name Player
extends CharacterBody2D

signal died
signal reached_exit
signal collected_reward(points: int)
signal moved_to_cell(cell: Vector2i)

const CELL       = MazeRenderer.CELL
const BASE_SPEED = 320.0   # px / sec

@export var dash_distance: int   = 2    # cells
@export var dash_cooldown: float = 2.0

@onready var sprite: Sprite2D          = $Sprite
@onready var trail: GPUParticles2D     = $Trail
@onready var death_particles: GPUParticles2D = $DeathParticles
@onready var dash_timer: Timer         = $DashTimer

var _grid: Array         = []
var _grid_w: int         = 0
var _grid_h: int         = 0
var _maze_renderer: MazeRenderer = null

var grid_pos: Vector2i   = Vector2i(1, 1)
var _target_world: Vector2 = Vector2.ZERO
var _moving: bool          = false
var _queued_dir: Vector2i  = Vector2i.ZERO
var _facing: Vector2i      = Vector2i(1, 0)

var _speed_multiplier: float  = 1.0
var _can_dash: bool           = true
var _move_start_time: float   = 0.0
var _hesitation_timer: float  = 0.0
const HESITATION_THRESHOLD    = 1.5   # seconds standing still

var _markov: MarkovPredictor


func _ready() -> void:
	_markov = MarkovPredictor.new()
	_target_world = position


func setup(grid: Array, w: int, h: int, renderer: MazeRenderer) -> void:
	_grid = grid
	_grid_w = w
	_grid_h = h
	_maze_renderer = renderer
	grid_pos = Vector2i(1, 1)
	position = renderer.cell_to_world(grid_pos)
	_target_world = position
	_moving = false


func _physics_process(delta: float) -> void:
	_handle_input()
	_move_toward_target(delta)
	_track_hesitation(delta)


func _handle_input() -> void:
	if Input.is_action_just_pressed("pause"):
		GameManager.pause_game()
		return

	if Input.is_action_just_pressed("dash") and _can_dash:
		_do_dash()
		return

	var dir = Vector2i.ZERO
	if Input.is_action_pressed("move_up"):    dir = Vector2i( 0, -1)
	elif Input.is_action_pressed("move_down"): dir = Vector2i( 0,  1)
	elif Input.is_action_pressed("move_left"): dir = Vector2i(-1,  0)
	elif Input.is_action_pressed("move_right"):dir = Vector2i( 1,  0)

	if dir != Vector2i.ZERO:
		_queued_dir = dir

	# Commit queued move when idle
	if not _moving and _queued_dir != Vector2i.ZERO:
		_try_move(_queued_dir)
		_queued_dir = Vector2i.ZERO


func _try_move(dir: Vector2i) -> void:
	var next = grid_pos + dir
	if not _walkable(next):
		return

	var old_pos = grid_pos
	grid_pos = next
	_facing  = dir
	_target_world = _maze_renderer.cell_to_world(grid_pos)
	_moving = true
	_move_start_time = Time.get_ticks_msec() / 1000.0
	_hesitation_timer = 0.0

	PlayerAnalyzer.record_move(grid_pos, _speed_multiplier)
	RunRecorder.record(grid_pos)
	_markov.record(dir)
	moved_to_cell.emit(grid_pos)

	# Trigger cell events
	_on_entered_cell(grid_pos)


func _do_dash() -> void:
	if not _can_dash:
		return
	var steps = 0
	var cur = grid_pos
	while steps < dash_distance:
		var next = cur + _facing
		if not _walkable(next):
			break
		cur = next
		steps += 1

	if steps == 0:
		return

	grid_pos = cur
	_target_world = _maze_renderer.cell_to_world(grid_pos)
	_moving = true
	_speed_multiplier = 2.0
	_can_dash = false
	dash_timer.start(dash_cooldown)
	PlayerAnalyzer.record_move(grid_pos, 1.0)
	moved_to_cell.emit(grid_pos)
	_on_entered_cell(grid_pos)
	AdaptationEngine.raise_tension(0.05)


func _move_toward_target(delta: float) -> void:
	if not _moving:
		return
	var speed = BASE_SPEED * _speed_multiplier
	var dist  = position.distance_to(_target_world)
	if dist < 4.0:
		position = _target_world
		_moving = false
		_speed_multiplier = 1.0
	else:
		velocity = position.direction_to(_target_world) * speed
		move_and_slide()


func _on_entered_cell(cell: Vector2i) -> void:
	var cell_type = _grid[cell.x][cell.y]
	match cell_type:
		MazeGenerator.CellType.EXIT:
			reached_exit.emit()
		MazeGenerator.CellType.REWARD:
			_grid[cell.x][cell.y] = MazeGenerator.CellType.PATH
			collected_reward.emit(10)
			PlayerAnalyzer.record_reward(true)
			GameManager.add_score(10)
			AdaptationEngine.lower_tension(0.05)
		MazeGenerator.CellType.TRAP:
			_trigger_trap(cell)


func _trigger_trap(cell: Vector2i) -> void:
	_grid[cell.x][cell.y] = MazeGenerator.CellType.PATH
	PlayerAnalyzer.record_death(cell)
	AdaptationEngine.raise_tension(0.3)
	death_particles.emitting = true
	await get_tree().create_timer(0.3).timeout
	died.emit()


func _track_hesitation(delta: float) -> void:
	if _moving:
		_hesitation_timer = 0.0
		return
	_hesitation_timer += delta
	if _hesitation_timer > HESITATION_THRESHOLD:
		PlayerAnalyzer.record_hesitation(_hesitation_timer)
		AdaptationEngine.raise_tension(0.02)


func _walkable(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= _grid_w or cell.y < 0 or cell.y >= _grid_h:
		return false
	return _grid[cell.x][cell.y] != MazeGenerator.CellType.WALL


func get_facing() -> Vector2i:
	return _facing


func get_markov() -> MarkovPredictor:
	return _markov


func _on_DashTimer_timeout() -> void:
	_can_dash = true
