## Autoload singleton — records the player's cell-by-cell path each run
## and persists the last MAX_RUNS runs to disk for ghost playback.
## Recording granularity is per-move, not per-frame, so files stay small
## (a full 10-minute run on a 51×71 maze ≈ a few thousand positions).
extends Node

const SAVE_PATH = "user://ghost_runs.cfg"
const MAX_RUNS  = 3

# Array of Array[String]  (positions encoded as "x,y" for ConfigFile compat)
var _saved_runs: Array = []

# Current in-progress recording
var _current: Array    = []   # Array[Vector2i]
var _recording: bool   = false


func _ready() -> void:
	_load()


# ── Recording lifecycle ──────────────────────────────────────────────────────

func start() -> void:
	_current.clear()
	_recording = true


func record(cell: Vector2i) -> void:
	if _recording:
		_current.append(cell)


func finish() -> void:
	_recording = false
	if _current.size() < 10:   # discard trivially short runs
		return
	_saved_runs.append(_current.duplicate())
	if _saved_runs.size() > MAX_RUNS:
		_saved_runs.pop_front()
	_save()


# ── Query ────────────────────────────────────────────────────────────────────

# Returns the most recent completed run, or [] if none.
func latest_run() -> Array:
	if _saved_runs.is_empty():
		return []
	return _saved_runs.back()


# Returns all saved runs newest-first.
func all_runs() -> Array:
	var result = _saved_runs.duplicate()
	result.reverse()
	return result


func has_runs() -> bool:
	return not _saved_runs.is_empty()


# ── Persistence ──────────────────────────────────────────────────────────────

func _save() -> void:
	var cfg = ConfigFile.new()
	cfg.set_value("meta", "count", _saved_runs.size())
	for i in range(_saved_runs.size()):
		var encoded: Array = []
		for pos in _saved_runs[i]:
			encoded.append("%d,%d" % [pos.x, pos.y])
		cfg.set_value("run_%d" % i, "positions", PackedStringArray(encoded))
	cfg.save(SAVE_PATH)


func _load() -> void:
	var cfg = ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	var count: int = cfg.get_value("meta", "count", 0)
	_saved_runs.clear()
	for i in range(count):
		var raw = cfg.get_value("run_%d" % i, "positions", PackedStringArray())
		var run: Array = []
		for s in raw:
			var parts = s.split(",")
			if parts.size() == 2:
				run.append(Vector2i(int(parts[0]), int(parts[1])))
		if run.size() >= 10:
			_saved_runs.append(run)


func reset() -> void:
	_saved_runs.clear()
	_current.clear()
	_recording = false
	_save()
