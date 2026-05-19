## Autoload singleton — single source of truth for game state.
## Manages the state machine, level flow, and scores.
## Does NOT own scene nodes; the game scene listens to its signals.
extends Node

signal state_changed(new_state: int)
signal level_started(level: int)
signal level_completed(level: int, score: int)
signal player_died(lives: int)
signal score_updated(score: int)

enum State {
	MENU,
	PLAYING,
	PAUSED,
	TRANSITIONING,
	GAME_OVER,
	VICTORY,
}

const BASE_W = 21
const BASE_H = 29
const MAX_W  = 51
const MAX_H  = 71

var current_state: State = State.MENU
var current_level: int   = 1
var score: int           = 0
var lives: int           = 3
var current_seed: int    = 0
var high_score: int      = 0

var maze_generator: MazeGenerator   = null
var astar: AStarPathfinder          = null

var _high_score_key = "high_score"


func _ready() -> void:
	maze_generator = MazeGenerator.new()
	astar          = AStarPathfinder.new()
	_load_high_score()
	process_mode = Node.PROCESS_MODE_ALWAYS  # keep running while paused


func start_new_game(seed_override: int = -1) -> void:
	current_level = 1
	score         = 0
	lives         = 3
	current_seed  = seed_override if seed_override >= 0 else randi()
	PlayerAnalyzer.start_session(0)
	RunRecorder.start()
	_begin_level()


func _begin_level() -> void:
	_set_state(State.TRANSITIONING)
	_generate_level()
	level_started.emit(current_level)
	_set_state(State.PLAYING)


func _generate_level() -> void:
	var w = clampi(BASE_W + (current_level - 1) * 2, BASE_W, MAX_W)
	var h = clampi(BASE_H + (current_level - 1) * 2, BASE_H, MAX_H)

	# Ask AdaptationEngine to tune generator params
	var params = AdaptationEngine.get_params_for_level(current_level)
	maze_generator.loop_ratio    = 0.12 + current_level * 0.01
	maze_generator.room_count    = 2 + int(current_level / 4)
	maze_generator.trap_density  = 0.025 + current_level * 0.003
	maze_generator.reward_density = 0.05

	maze_generator.generate(w, h, current_seed + current_level * 7919)
	AdaptationEngine.apply_maze_modifications(maze_generator)
	astar.setup(maze_generator.grid, maze_generator.width, maze_generator.height)
	PlayerAnalyzer.start_session(maze_generator.count_walkable())


func complete_level() -> void:
	score += (100 * current_level) + (lives * 25)
	score_updated.emit(score)
	PlayerAnalyzer.record_level_complete()
	PlayerAnalyzer.save()

	if score > high_score:
		high_score = score
		_save_high_score()

	level_completed.emit(current_level, score)
	current_level += 1

	if current_level > 10:
		RunRecorder.finish()
		_set_state(State.VICTORY)
	else:
		await get_tree().create_timer(0.8).timeout
		_begin_level()


func player_death() -> void:
	lives -= 1
	player_died.emit(lives)

	if lives <= 0:
		PlayerAnalyzer.save()
		RunRecorder.finish()
		_set_state(State.GAME_OVER)
	else:
		AdaptationEngine.lower_tension(1.0)   # reset tension on death
		await get_tree().create_timer(1.5).timeout
		_begin_level()


func add_score(points: int) -> void:
	score += points
	score_updated.emit(score)


func pause_game() -> void:
	if current_state == State.PLAYING:
		_set_state(State.PAUSED)
		get_tree().paused = true
	elif current_state == State.PAUSED:
		_set_state(State.PLAYING)
		get_tree().paused = false


func return_to_menu() -> void:
	get_tree().paused = false
	_set_state(State.MENU)
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")


func get_seed_string() -> String:
	return "%08X" % current_seed


func _set_state(new_state: State) -> void:
	current_state = new_state
	state_changed.emit(new_state)


func _load_high_score() -> void:
	var cfg = ConfigFile.new()
	if cfg.load("user://save.cfg") == OK:
		high_score = cfg.get_value("game", _high_score_key, 0)


func _save_high_score() -> void:
	var cfg = ConfigFile.new()
	cfg.load("user://save.cfg")
	cfg.set_value("game", _high_score_key, high_score)
	cfg.save("user://save.cfg")
