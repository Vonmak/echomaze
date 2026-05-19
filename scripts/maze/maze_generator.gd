class_name MazeGenerator
extends RefCounted

## Procedural maze using Recursive Backtracking (DFS).
## Grid uses odd dimensions so walls always sit on even coords
## and paths on odd coords — this keeps the maze structurally clean.

enum CellType {
	WALL   = 0,
	PATH   = 1,
	ROOM   = 2,
	ENTRY  = 3,
	EXIT   = 4,
	TRAP   = 5,
	REWARD = 6,
}

var width: int
var height: int
var grid: Array        # Array[Array[int]]  grid[x][y]
var rng: RandomNumberGenerator
var seed_used: int = 0

# Exposed so the adaptation engine can override before generation
var loop_ratio: float = 0.15
var room_count: int = 3
var trap_density: float = 0.033
var reward_density: float = 0.05


func generate(w: int, h: int, seed: int = -1) -> Array:
	# Force odd dimensions so the DFS grid stays valid
	width  = w if w % 2 == 1 else w + 1
	height = h if h % 2 == 1 else h + 1

	rng = RandomNumberGenerator.new()
	if seed >= 0:
		rng.seed = seed
		seed_used = seed
	else:
		rng.randomize()
		seed_used = rng.seed

	_init_grid()
	_carve_passage(1, 1)
	_add_loops()
	_add_rooms()
	_place_entry_exit()
	_scatter_pickups()
	return grid


func _init_grid() -> void:
	grid = []
	for x in range(width):
		var col: Array = []
		for _y in range(height):
			col.append(CellType.WALL)
		grid.append(col)


# Iterative DFS to avoid stack overflow on large mazes
func _carve_passage(start_x: int, start_y: int) -> void:
	var stack: Array = [Vector2i(start_x, start_y)]
	grid[start_x][start_y] = CellType.PATH

	while stack.size() > 0:
		var current: Vector2i = stack.back()
		var neighbors = _unvisited_neighbors(current.x, current.y)

		if neighbors.is_empty():
			stack.pop_back()
		else:
			var chosen: Vector2i = neighbors[rng.randi_range(0, neighbors.size() - 1)]
			# Remove wall between current and chosen
			var wall_x = current.x + (chosen.x - current.x) / 2
			var wall_y = current.y + (chosen.y - current.y) / 2
			grid[wall_x][wall_y] = CellType.PATH
			grid[chosen.x][chosen.y] = CellType.PATH
			stack.append(chosen)


func _unvisited_neighbors(x: int, y: int) -> Array:
	var result: Array = []
	var dirs = [Vector2i(0, -2), Vector2i(0, 2), Vector2i(-2, 0), Vector2i(2, 0)]
	for d in dirs:
		var nx = x + d.x
		var ny = y + d.y
		if nx > 0 and nx < width - 1 and ny > 0 and ny < height - 1:
			if grid[nx][ny] == CellType.WALL:
				result.append(Vector2i(nx, ny))
	return result


# Punch extra openings in walls to create non-perfect loops
func _add_loops() -> void:
	var candidates: Array = []
	for x in range(1, width - 1):
		for y in range(1, height - 1):
			if grid[x][y] != CellType.WALL:
				continue
			var path_count = 0
			for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
				var nx = x + d.x
				var ny = y + d.y
				if nx >= 0 and nx < width and ny >= 0 and ny < height:
					if grid[nx][ny] != CellType.WALL:
						path_count += 1
			if path_count >= 2:
				candidates.append(Vector2i(x, y))

	_shuffle(candidates)
	var remove_count = int(candidates.size() * loop_ratio)
	for i in range(min(remove_count, candidates.size())):
		grid[candidates[i].x][candidates[i].y] = CellType.PATH


func _add_rooms() -> void:
	for _i in range(room_count):
		var rx = rng.randi_range(2, width - 6)
		var ry = rng.randi_range(2, height - 6)
		var rw = rng.randi_range(3, 6)
		var rh = rng.randi_range(3, 5)
		for x in range(rx, min(rx + rw, width - 1)):
			for y in range(ry, min(ry + rh, height - 1)):
				grid[x][y] = CellType.ROOM


func _place_entry_exit() -> void:
	# Entry top-left, exit bottom-right — both on guaranteed path cells
	grid[1][1] = CellType.ENTRY
	grid[width - 2][height - 2] = CellType.EXIT


func _scatter_pickups() -> void:
	var path_cells: Array = []
	for x in range(1, width - 1):
		for y in range(1, height - 1):
			if grid[x][y] == CellType.PATH or grid[x][y] == CellType.ROOM:
				path_cells.append(Vector2i(x, y))

	_shuffle(path_cells)

	var reward_count = int(path_cells.size() * reward_density)
	for i in range(reward_count):
		grid[path_cells[i].x][path_cells[i].y] = CellType.REWARD

	var trap_count = int(path_cells.size() * trap_density)
	for i in range(reward_count, reward_count + trap_count):
		if i < path_cells.size():
			grid[path_cells[i].x][path_cells[i].y] = CellType.TRAP


# Called by AdaptationEngine after initial generation to shift walls
func shift_wall(x: int, y: int, to_path: bool) -> void:
	if x <= 0 or x >= width - 1 or y <= 0 or y >= height - 1:
		return
	if to_path:
		if grid[x][y] == CellType.WALL:
			grid[x][y] = CellType.PATH
	else:
		if grid[x][y] == CellType.PATH:
			# Only block if it doesn't strand a neighbor
			if not _would_isolate(x, y):
				grid[x][y] = CellType.WALL


func _would_isolate(x: int, y: int) -> bool:
	# Simple connectivity check — don't block if only one exit from adjacent cell
	for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
		var nx = x + d.x
		var ny = y + d.y
		if nx < 0 or nx >= width or ny < 0 or ny >= height:
			continue
		if grid[nx][ny] == CellType.WALL:
			continue
		var exits = 0
		for d2 in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
			var nx2 = nx + d2.x
			var ny2 = ny + d2.y
			if nx2 < 0 or nx2 >= width or ny2 < 0 or ny2 >= height:
				continue
			if (nx2 != x or ny2 != y) and grid[nx2][ny2] != CellType.WALL:
				exits += 1
		if exits == 0:
			return true
	return false


func get_cell(x: int, y: int) -> int:
	if x < 0 or x >= width or y < 0 or y >= height:
		return CellType.WALL
	return grid[x][y]


func set_cell(x: int, y: int, value: int) -> void:
	if x >= 0 and x < width and y >= 0 and y < height:
		grid[x][y] = value


func get_all_cells_of_type(type: int) -> Array:
	var result: Array = []
	for x in range(width):
		for y in range(height):
			if grid[x][y] == type:
				result.append(Vector2i(x, y))
	return result


func get_walkable_cells() -> Array:
	var result: Array = []
	for x in range(width):
		for y in range(height):
			if grid[x][y] != CellType.WALL:
				result.append(Vector2i(x, y))
	return result


func count_walkable() -> int:
	var count = 0
	for x in range(width):
		for y in range(height):
			if grid[x][y] != CellType.WALL:
				count += 1
	return count


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j = rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
