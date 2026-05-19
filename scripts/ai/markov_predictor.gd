class_name MarkovPredictor
extends RefCounted

## First-order Markov chain for player direction prediction.
## State = last direction taken.  Observation = next direction.
## Used by the AdaptationEngine to position enemies on likely paths.

# transition_table[from_dir][to_dir] = count
var table: Dictionary = {}
var _last_dir: Vector2i = Vector2i.ZERO

const DIRS = [
	Vector2i( 1,  0),   # right
	Vector2i(-1,  0),   # left
	Vector2i( 0,  1),   # down
	Vector2i( 0, -1),   # up
]


func record(new_dir: Vector2i) -> void:
	if new_dir == Vector2i.ZERO:
		return
	if _last_dir != Vector2i.ZERO:
		if not table.has(_last_dir):
			table[_last_dir] = {}
		var from = table[_last_dir]
		from[new_dir] = from.get(new_dir, 0) + 1
	_last_dir = new_dir


# Returns the most likely next direction, with optional stochastic noise.
# noise_bias 0.0 = deterministic argmax,  0.25 = 25 % chance of non-best choice.
# Default 0.22 keeps the enemy believably imperfect — feels smart, not omniscient.
func predict_next(from_dir: Vector2i, noise_bias: float = 0.22) -> Vector2i:
	if not table.has(from_dir):
		return from_dir
	var counts: Dictionary = table[from_dir]
	if counts.is_empty():
		return from_dir

	# With probability noise_bias sample uniformly from all observed directions
	# rather than always picking argmax.
	if randf() < noise_bias:
		var observed = counts.keys()
		if observed.size() > 1:
			return observed[randi() % observed.size()]

	# Argmax path — most-observed direction
	var best_dir   = from_dir
	var best_count = 0
	for d in counts:
		if counts[d] > best_count:
			best_count = counts[d]
			best_dir   = d
	return best_dir


# Returns probability distribution over DIRS from a given direction.
# Keys are Vector2i, values are floats summing to 1.0.
func distribution(from_dir: Vector2i) -> Dictionary:
	var result: Dictionary = {}
	for d in DIRS:
		result[d] = 0.0
	if not table.has(from_dir):
		result[from_dir] = 1.0
		return result
	var counts: Dictionary = table[from_dir]
	var total = 0
	for d in counts:
		total += counts[d]
	if total == 0:
		result[from_dir] = 1.0
		return result
	for d in counts:
		result[d] = float(counts[d]) / float(total)
	return result


# Given the player's current cell and facing direction, returns a list
# of cells they are likely to visit in the next `depth` steps.
func predict_path(from_cell: Vector2i, facing: Vector2i,
		grid: Array, grid_w: int, grid_h: int, depth: int = 5) -> Array:
	var path: Array = [from_cell]
	var cur_cell = from_cell
	var cur_dir  = facing

	for _i in range(depth):
		var next_dir = predict_next(cur_dir)
		var candidate = cur_cell + next_dir
		# Stay walkable
		if candidate.x >= 0 and candidate.x < grid_w \
				and candidate.y >= 0 and candidate.y < grid_h \
				and grid[candidate.x][candidate.y] != MazeGenerator.CellType.WALL:
			cur_cell = candidate
			cur_dir  = next_dir
		else:
			# Predicted move is blocked — try straight then give up
			var straight = cur_cell + cur_dir
			if straight.x >= 0 and straight.x < grid_w \
					and straight.y >= 0 and straight.y < grid_h \
					and grid[straight.x][straight.y] != MazeGenerator.CellType.WALL:
				cur_cell = straight
			else:
				break
		path.append(cur_cell)

	return path


func reset() -> void:
	table.clear()
	_last_dir = Vector2i.ZERO
