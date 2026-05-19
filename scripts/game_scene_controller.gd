## Attached to the root Node2D of game.tscn.
## Wires up all systems on scene load and drives the main game loop.
extends Node2D

@onready var maze_renderer: MazeRenderer  = $MazeRenderer
@onready var player: Player               = $Player
@onready var camera: Camera2D             = $Camera2D
@onready var spawner: EnemySpawner        = $EnemySpawner
@onready var hud: HUD                     = $HUD
@onready var ghost: GhostPlayer           = $GhostPlayer

@export var stalker_scene:   PackedScene
@export var hunter_scene:    PackedScene
@export var architect_scene: PackedScene
@export var parasite_scene:  PackedScene


func _ready() -> void:
	spawner.stalker_scene   = stalker_scene
	spawner.hunter_scene    = hunter_scene
	spawner.architect_scene = architect_scene
	spawner.parasite_scene  = parasite_scene

	GameManager.level_started.connect(_on_level_started)
	GameManager.state_changed.connect(_on_state_changed)
	AdaptationEngine.wall_shifted.connect(_on_wall_shifted)

	player.reached_exit.connect(_on_player_reached_exit)
	player.died.connect(_on_player_died)

	_build_level()
	_start_ghost()


func _build_level() -> void:
	var gen  = GameManager.maze_generator
	var grid = gen.grid
	var w    = gen.width
	var h    = gen.height

	maze_renderer.render(grid, w, h)

	var astar = GameManager.astar
	player.setup(grid, w, h, maze_renderer)
	spawner.setup(grid, w, h, astar, player, maze_renderer)

	var params = AdaptationEngine.get_params_for_level(GameManager.current_level)
	spawner.spawn_for_level(params)

	var maze_center = Vector2(w * MazeRenderer.CELL, h * MazeRenderer.CELL) / 2.0
	camera.position = maze_center


func _start_ghost() -> void:
	if RunRecorder.has_runs():
		ghost.load_run(RunRecorder.latest_run())
	else:
		ghost.stop()


func _on_level_started(_level: int) -> void:
	_build_level()
	_start_ghost()


func _on_state_changed(state: int) -> void:
	if state == GameManager.State.GAME_OVER:
		await get_tree().create_timer(2.0).timeout
		get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
	elif state == GameManager.State.VICTORY:
		hud.flash_message("YOU ESCAPED", 3.0)
		await get_tree().create_timer(3.5).timeout
		get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")


func _on_player_reached_exit() -> void:
	hud.flash_message("ESCAPED!", 1.0)
	AdaptationEngine.lower_tension(0.5)
	GameManager.complete_level()


func _on_player_died() -> void:
	hud.flash_message("CAUGHT", 1.0)
	GameManager.player_death()


func _on_wall_shifted(cell: Vector2i, _is_now_wall: bool) -> void:
	maze_renderer.flash_cell(cell)
	maze_renderer.render(GameManager.maze_generator.grid,
		GameManager.maze_generator.width,
		GameManager.maze_generator.height)
	AudioManager.play_wall_shift()


func _process(_delta: float) -> void:
	if is_instance_valid(player):
		camera.position = camera.position.lerp(player.position, 0.08)
