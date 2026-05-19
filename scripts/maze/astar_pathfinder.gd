class_name AStarPathfinder
extends RefCounted

## Hand-rolled A* — owns a reference to the live maze grid so
## paths stay accurate after the adaptation engine shifts walls.

class _Node:
	var pos: Vector2i
	var g: float
	var h: float
	var f: float
	var parent: _Node

	func _init(p: Vector2i, g_cost: float, h_cost: float, par: _Node) -> void:
		pos    = p
		g      = g_cost
		h      = h_cost
		f      = g_cost + h_cost
		parent = par


var _grid: Array   # reference to MazeGenerator.grid
var _w: int
var _h: int


func setup(grid: Array, w: int, h: int) -> void:
	_grid = grid
	_w    = w
	_h    = h


func find_path(start: Vector2i, goal: Vector2i) -> Array:
	if start == goal:
		return [start]

	var open_list: Array   = []
	var closed_set: Dictionary = {}
	var open_map: Dictionary   = {}   # pos -> _Node for O(1) lookup

	var first = _Node.new(start, 0.0, _h(start, goal), null)
	open_list.append(first)
	open_map[start] = first

	while open_list.size() > 0:
		var idx   = _min_f_index(open_list)
		var cur   = open_list[idx]
		open_list.remove_at(idx)
		open_map.erase(cur.pos)
		closed_set[cur.pos] = true

		if cur.pos == goal:
			return _build_path(cur)

		for nb in _neighbors(cur.pos):
			if closed_set.has(nb):
				continue
			var new_g = cur.g + 1.0
			if open_map.has(nb):
				var existing: _Node = open_map[nb]
				if new_g < existing.g:
					existing.g = new_g
					existing.f = new_g + existing.h
					existing.parent = cur
			else:
				var node = _Node.new(nb, new_g, _h(nb, goal), cur)
				open_list.append(node)
				open_map[nb] = node

	return []  # unreachable


# Finds all cells reachable within max_steps using BFS — used for
# enemy patrol range and "safe zone" heat calculation.
func reachable_cells(origin: Vector2i, max_steps: int) -> Array:
	var visited: Dictionary = {}
	var queue: Array = [[origin, 0]]
	visited[origin] = true
	var result: Array = [origin]

	while queue.size() > 0:
		var item = queue.pop_front()
		var pos: Vector2i = item[0]
		var depth: int    = item[1]
		if depth >= max_steps:
			continue
		for nb in _neighbors(pos):
			if not visited.has(nb):
				visited[nb] = true
				result.append(nb)
				queue.append([nb, depth + 1])

	return result


func _neighbors(pos: Vector2i) -> Array:
	var result: Array = []
	for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
		var np = pos + d
		if np.x >= 0 and np.x < _w and np.y >= 0 and np.y < _h:
			if _grid[np.x][np.y] != MazeGenerator.CellType.WALL:
				result.append(np)
	return result


func _h(a: Vector2i, b: Vector2i) -> float:
	return abs(a.x - b.x) + abs(a.y - b.y)


func _min_f_index(list: Array) -> int:
	var best = 0
	for i in range(1, list.size()):
		if list[i].f < list[best].f:
			best = i
	return best


func _build_path(end_node: _Node) -> Array:
	var path: Array = []
	var cur = end_node
	while cur != null:
		path.push_front(cur.pos)
		cur = cur.parent
	return path
