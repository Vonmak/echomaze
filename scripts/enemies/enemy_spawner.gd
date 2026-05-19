class_name EnemySpawner
extends Node

@export var stalker_scene:   PackedScene
@export var hunter_scene:    PackedScene
@export var architect_scene: PackedScene
@export var parasite_scene:  PackedScene

var _grid: Array   = []
var _grid_w: int   = 0
var _grid_h: int   = 0
var _astar: AStarPathfinder = null
var _player: Player = null
var _renderer: MazeRenderer = null
var _spawned: Array = []

# Enemy type roster per level — each string maps to a scene export.
# Levels beyond this list repeat the last entry.
const ROSTERS: Array = [
	["stalker"],                                # level 1
	["stalker"],                                # level 2
	["stalker", "hunter"],                      # level 3
	["stalker", "hunter"],                      # level 4
	["stalker", "hunter", "architect"],         # level 5
	["stalker", "hunter", "architect"],         # level 6
	["stalker", "hunter", "parasite"],          # level 7
	["stalker", "hunter", "parasite"],          # level 8
	["stalker", "hunter", "architect", "parasite"],  # level 9
	["stalker", "hunter", "architect", "parasite"],  # level 10
]


func setup(grid: Array, w: int, h: int, astar: AStarPathfinder,
		player: Player, renderer: MazeRenderer) -> void:
	_grid     = grid
	_grid_w   = w
	_grid_h   = h
	_astar    = astar
	_player   = player
	_renderer = renderer
	_clear_existing()


func spawn_for_level(params: Dictionary) -> void:
	_clear_existing()

	var level   = GameManager.current_level
	var roster  = _roster_for_level(level)
	var candidates = _spawn_candidates()

	for i in range(min(roster.size(), candidates.size())):
		_spawn_enemy(roster[i], candidates[i], params)


func _roster_for_level(level: int) -> Array:
	if ROSTERS.is_empty():
		return ["stalker"]
	var idx = clampi(level - 1, 0, ROSTERS.size() - 1)
	return ROSTERS[idx]


func _spawn_candidates() -> Array:
	var candidates: Array = []
	for x in range(_grid_w):
		for y in range(_grid_h):
			if _grid[x][y] == MazeGenerator.CellType.WALL:
				continue
			var cell = Vector2i(x, y)
			if cell.distance_to(_player.grid_pos) > 8:
				candidates.append(cell)
	candidates.shuffle()
	return candidates


func _spawn_enemy(type: String, cell: Vector2i, params: Dictionary) -> void:
	var scene: PackedScene = _scene_for_type(type)
	if scene == null:
		push_warning("EnemySpawner: no scene assigned for type '%s'" % type)
		return

	var enemy: EnemyBase = scene.instantiate()
	get_parent().add_child(enemy)
	enemy.grid_pos = cell
	enemy.position = _renderer.cell_to_world(cell)
	enemy.setup(_grid, _grid_w, _grid_h, _astar, _player, _renderer)

	# Apply adaptive params to Stalker
	if enemy is EnemyStalker:
		(enemy as EnemyStalker).setup_adaptive(params)

	# Hunter gets speed from params too
	if enemy is EnemyHunter:
		var spd_mult = params.get("enemy_speed", 1.0)
		enemy.move_speed  *= spd_mult
		enemy.chase_speed *= spd_mult

	enemy.caught_player.connect(_on_caught_player)
	_spawned.append(enemy)


func _scene_for_type(type: String) -> PackedScene:
	match type:
		"stalker":   return stalker_scene
		"hunter":    return hunter_scene
		"architect": return architect_scene
		"parasite":  return parasite_scene
	return stalker_scene


func _on_caught_player() -> void:
	GameManager.player_death()


func _clear_existing() -> void:
	UpdateScheduler.clear()
	for e in _spawned:
		if is_instance_valid(e):
			e.queue_free()
	_spawned.clear()
