class_name EnemyStalker
extends EnemyBase

## Adaptive stalker: combines Markov-chain prediction with heatmap awareness.
## Intercepts the player rather than blindly chasing — once PlayerAnalyzer
## has enough data it stops following and starts *waiting* on the predicted path.

@export var intercept_distance: int = 3   # how far ahead to project intercept

var _predictive_mode: bool   = false
var _intercept_pos: Vector2i = Vector2i(-1, -1)
var _last_routed_intercept: Vector2i = Vector2i(-2, -2)  # sentinel ≠ any valid cell
var _prediction_refresh: float = 0.0
const PREDICT_INTERVAL = 0.6   # seconds between intercept recalculations

# Visual: stalker flickers its color based on danger state
var _color_idle    = Color(0.0, 1.0, 0.88)
var _color_alert   = Color(1.0, 0.85, 0.0)
var _color_chase   = Color(1.0, 0.1,  0.1)


func _ready() -> void:
	if sprite:
		sprite.modulate = _color_idle


func setup_adaptive(params: Dictionary) -> void:
	move_speed   = BASE_MOVE_SPEED * params.get("enemy_speed", 1.0)
	chase_speed  = move_speed * 1.4
	patrol_radius = params.get("patrol_radius", patrol_radius)
	_predictive_mode = params.get("predictive", false)


func _on_state_enter(s: State) -> void:
	super._on_state_enter(s)
	_update_color(s)


func _state_process(delta: float) -> void:
	if _predictive_mode and current_state == State.CHASE:
		_prediction_refresh += delta
		if _prediction_refresh >= PREDICT_INTERVAL:
			_prediction_refresh = 0.0
			_recalculate_intercept()

		# Rebuild path only when intercept target changed — not every frame.
		# Done here, before super, so base-class _path_to_player is skipped via
		# the early return below (we own the CHASE state entirely in predictive mode).
		if _intercept_pos != Vector2i(-1, -1) and _intercept_pos != _last_routed_intercept:
			_last_routed_intercept = _intercept_pos
			_path = _astar.find_path(grid_pos, _intercept_pos)
			_path_index = 0

		# Handle the rest of CHASE ourselves — don't let super overwrite _path.
		_check_player_caught()
		if _los_timer >= LOS_INTERVAL:
			_los_timer = 0.0
			if not _can_see_player():
				_last_known_player = _player_ref.grid_pos
				_last_routed_intercept = Vector2i(-2, -2)
				set_state(State.SEARCH)
		return

	super._state_process(delta)


func _recalculate_intercept() -> void:
	if _player_ref == null:
		return
	var markov: MarkovPredictor = _player_ref.get_markov()
	if markov == null:
		return

	var predicted = markov.predict_path(
		_player_ref.grid_pos,
		_player_ref.get_facing(),
		_grid, _grid_w, _grid_h,
		intercept_distance
	)

	if predicted.size() < 2:
		_intercept_pos = _player_ref.grid_pos
		return

	# Pick the cell furthest along the predicted path that the stalker
	# can reach in fewer steps than the player — if any.
	var best = _player_ref.grid_pos
	for i in range(predicted.size() - 1, 0, -1):
		var candidate: Vector2i = predicted[i]
		var enemy_path_len = _astar.find_path(grid_pos, candidate).size()
		if enemy_path_len <= i + 1:   # enemy arrives first or same time
			best = candidate
			break

	_intercept_pos = best


# Patrol waypoints are re-seeded with the player's most visited cells
func _build_patrol_route() -> void:
	var hot = PlayerAnalyzer.most_visited(4)
	if hot.is_empty():
		super._build_patrol_route()
		return
	# Filter to only cells reachable from spawn
	var reachable = _astar.reachable_cells(spawn_pos, patrol_radius)
	var reachable_set: Dictionary = {}
	for c in reachable:
		reachable_set[c] = true

	_patrol_waypoints = []
	for c in hot:
		if reachable_set.has(c):
			_patrol_waypoints.append(c)

	if _patrol_waypoints.is_empty():
		super._build_patrol_route()


func _update_color(s: State) -> void:
	if sprite == null:
		return
	match s:
		State.IDLE, State.RETURN:
			sprite.modulate = _color_idle
		State.PATROL, State.SEARCH:
			sprite.modulate = _color_idle.lerp(_color_alert, 0.5)
		State.ALERT:
			sprite.modulate = _color_alert
		State.CHASE:
			sprite.modulate = _color_chase


const BASE_MOVE_SPEED = 180.0
