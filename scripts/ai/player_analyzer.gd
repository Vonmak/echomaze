## Autoload singleton — tracks and persists player behavioral patterns.
## Other systems read from `profile` to adapt the game to this specific player.
extends Node

const SAVE_PATH      = "user://player_profile.cfg"
const HISTORY_SIZE   = 60
const HEATMAP_CAP    = 500   # max stored positions to keep memory bounded

var profile: Dictionary = {
	"sessions":              0,
	"turn_left":             0,
	"turn_right":            0,
	"go_straight":           0,
	"avg_speed":             0.5,
	"exploration_ratio":     0.5,
	"aggression":            0.3,
	"caution":               0.5,
	"pattern_repeat":        0.0,
	"panic_score":           0.0,
	"reward_rate":           0.0,
	"hesitation_avg":        0.0,
	"death_positions":       [],
	"levels_completed":      0,
}

var heatmap: Dictionary = {}        # Vector2i -> visit_count
var _pos_history: Array  = []       # ring buffer of last N positions
var _last_pos: Vector2i  = Vector2i(-1, -1)
var _last_dir: Vector2i  = Vector2i.ZERO
var _total_cells: int    = 1
var _visited_unique: int = 0


func _ready() -> void:
	_load()


func start_session(total_maze_cells: int) -> void:
	_total_cells     = max(1, total_maze_cells)
	_visited_unique  = 0
	heatmap.clear()
	_pos_history.clear()
	_last_pos = Vector2i(-1, -1)
	_last_dir = Vector2i.ZERO
	profile["sessions"] += 1


func record_move(new_cell: Vector2i, speed_normalized: float) -> void:
	if new_cell == _last_pos:
		return

	# Heatmap
	if not heatmap.has(new_cell):
		_visited_unique += 1
		if heatmap.size() < HEATMAP_CAP:
			heatmap[new_cell] = 0
	if heatmap.has(new_cell):
		heatmap[new_cell] += 1

	# Turn classification
	if _last_dir != Vector2i.ZERO and _last_pos != Vector2i(-1, -1):
		var new_dir = new_cell - _last_pos
		_classify_turn(_last_dir, new_dir)

	# Speed EMA
	profile["avg_speed"] = lerp(profile["avg_speed"], speed_normalized, 0.04)

	# Exploration ratio
	profile["exploration_ratio"] = clampf(
		float(_visited_unique) / float(_total_cells), 0.0, 1.0)

	# Position history for repetition detection
	_pos_history.append(new_cell)
	if _pos_history.size() > HISTORY_SIZE:
		_pos_history.pop_front()
	_update_pattern_repeat()

	_last_dir = new_cell - _last_pos if _last_pos != Vector2i(-1, -1) else Vector2i.ZERO
	_last_pos = new_cell


func record_death(cell: Vector2i) -> void:
	profile["death_positions"].append(cell)
	if profile["death_positions"].size() > 30:
		profile["death_positions"].pop_front()
	profile["panic_score"] = minf(1.0, profile["panic_score"] + 0.08)


func record_enemy_encounter(fled: bool) -> void:
	if fled:
		profile["caution"]    = minf(1.0, profile["caution"]    + 0.03)
		profile["aggression"] = maxf(0.0, profile["aggression"] - 0.02)
	else:
		profile["aggression"] = minf(1.0, profile["aggression"] + 0.03)
		profile["caution"]    = maxf(0.0, profile["caution"]    - 0.02)


func record_reward(collected: bool) -> void:
	var delta = 0.04 if collected else -0.01
	profile["reward_rate"] = clampf(profile["reward_rate"] + delta, 0.0, 1.0)


func record_hesitation(seconds: float) -> void:
	profile["hesitation_avg"] = lerp(profile["hesitation_avg"], seconds, 0.1)


func record_level_complete() -> void:
	profile["levels_completed"] += 1
	profile["panic_score"] = maxf(0.0, profile["panic_score"] - 0.05)


# ── Query helpers used by AdaptationEngine ─────────────────────────────────

func is_rusher() -> bool:
	return profile["avg_speed"] > 0.68 and profile["exploration_ratio"] < 0.4


func is_explorer() -> bool:
	return profile["exploration_ratio"] > 0.65


func prefers_left() -> bool:
	var total = profile["turn_left"] + profile["turn_right"]
	if total < 15:
		return false
	return float(profile["turn_left"]) / total > 0.55


func prefers_right() -> bool:
	var total = profile["turn_left"] + profile["turn_right"]
	if total < 15:
		return false
	return float(profile["turn_right"]) / total > 0.55


func is_pattern_player() -> bool:
	return profile["pattern_repeat"] > 0.55


func is_cautious() -> bool:
	return profile["caution"] > 0.65


func is_aggressive() -> bool:
	return profile["aggression"] > 0.6


# Top-N most visited cells — good candidates for enemy patrol waypoints
func most_visited(n: int = 10) -> Array:
	var pairs: Array = []
	for pos in heatmap.keys():
		pairs.append([heatmap[pos], pos])
	pairs.sort_custom(func(a, b): return a[0] > b[0])
	var result: Array = []
	for i in range(min(n, pairs.size())):
		result.append(pairs[i][1])
	return result


# Cells visited only once — player considers these "explored and safe"
func low_frequency_cells(n: int = 10) -> Array:
	var result: Array = []
	for pos in heatmap.keys():
		if heatmap[pos] == 1:
			result.append(pos)
			if result.size() >= n:
				break
	return result


# ── Internal helpers ────────────────────────────────────────────────────────

func _classify_turn(old_dir: Vector2i, new_dir: Vector2i) -> void:
	if new_dir == Vector2i.ZERO:
		return
	var cross = old_dir.x * new_dir.y - old_dir.y * new_dir.x
	if cross < 0:
		profile["turn_right"] += 1
	elif cross > 0:
		profile["turn_left"]  += 1
	else:
		profile["go_straight"] += 1


func _update_pattern_repeat() -> void:
	if _pos_history.size() < 12:
		return
	var recent = _pos_history.slice(-12)
	var unique: Dictionary = {}
	for p in recent:
		unique[p] = true
	var uniqueness = float(unique.size()) / 12.0
	profile["pattern_repeat"] = lerp(profile["pattern_repeat"], 1.0 - uniqueness, 0.08)


# ── Persistence ─────────────────────────────────────────────────────────────

func save() -> void:
	var cfg = ConfigFile.new()
	for key in profile:
		if typeof(profile[key]) == TYPE_ARRAY:
			# Encode array as PackedStringArray of stringified elements
			var encoded: Array = []
			for elem in profile[key]:
				encoded.append(str(elem))
			cfg.set_value("profile", key, PackedStringArray(encoded))
		else:
			cfg.set_value("profile", key, profile[key])
	cfg.save(SAVE_PATH)


func _load() -> void:
	var cfg = ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	for key in profile:
		if cfg.has_section_key("profile", key):
			if typeof(profile[key]) == TYPE_ARRAY:
				var raw = cfg.get_value("profile", key, PackedStringArray())
				var arr: Array = []
				for s in raw:
					arr.append(s)   # store as strings; callers cast if needed
				profile[key] = arr
			else:
				profile[key] = cfg.get_value("profile", key, profile[key])


func reset() -> void:
	for key in profile:
		if typeof(profile[key]) == TYPE_ARRAY:
			profile[key] = []
		elif typeof(profile[key]) == TYPE_INT:
			profile[key] = 0
		else:
			profile[key] = 0.0
	heatmap.clear()
	save()
