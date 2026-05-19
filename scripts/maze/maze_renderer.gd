class_name MazeRenderer
extends Node2D

## Draws the maze grid as colored rectangles using CanvasItem draw calls.
## Attach to a Node2D child of the game scene.
## Call render() whenever the grid changes (wall-shift events).

const CELL   = 64          # pixels per cell
const HALF   = CELL / 2

# Neon palette
const C_WALL    = Color(0.05, 0.05, 0.10, 1.0)
const C_PATH    = Color(0.08, 0.08, 0.14, 1.0)
const C_ROOM    = Color(0.07, 0.10, 0.16, 1.0)
const C_ENTRY   = Color(0.00, 1.00, 0.56, 1.0)
const C_EXIT    = Color(0.69, 0.00, 1.00, 1.0)
const C_TRAP    = Color(1.00, 0.20, 0.20, 0.80)
const C_REWARD  = Color(1.00, 0.85, 0.00, 0.90)
const C_BORDER  = Color(0.00, 1.00, 0.88, 0.18)

var _grid: Array = []
var _w: int = 0
var _h: int = 0

# Wall-shift animation tracking
var _flash_cells: Dictionary = {}   # Vector2i -> float (time left)


func render(grid: Array, w: int, h: int) -> void:
	_grid = grid
	_w = w
	_h = h
	queue_redraw()


func flash_cell(pos: Vector2i, duration: float = 0.4) -> void:
	_flash_cells[pos] = duration
	queue_redraw()


func _process(delta: float) -> void:
	if _flash_cells.is_empty():
		return
	var to_remove: Array = []
	for pos in _flash_cells.keys():
		_flash_cells[pos] -= delta
		if _flash_cells[pos] <= 0.0:
			to_remove.append(pos)
	for pos in to_remove:
		_flash_cells.erase(pos)
	queue_redraw()


func _draw() -> void:
	if _grid.is_empty():
		return

	for x in range(_w):
		for y in range(_h):
			var rect = Rect2(x * CELL, y * CELL, CELL, CELL)
			var cell = _grid[x][y]
			var color = _cell_color(cell)

			draw_rect(rect, color)

			# Subtle border on path/room cells only
			if cell != MazeGenerator.CellType.WALL:
				draw_rect(rect, C_BORDER, false, 1.0)

			# Wall-shift flash overlay
			if _flash_cells.has(Vector2i(x, y)):
				var alpha = clampf(_flash_cells[Vector2i(x, y)] / 0.4, 0.0, 1.0)
				draw_rect(rect, Color(0.0, 1.0, 0.88, alpha * 0.5))

	# Draw exit glow pulse using a sine wave
	var exit_cells = []
	for x in range(_w):
		for y in range(_h):
			if _grid[x][y] == MazeGenerator.CellType.EXIT:
				exit_cells.append(Vector2i(x, y))

	var pulse = (sin(Time.get_ticks_msec() / 400.0) + 1.0) / 2.0
	for pos in exit_cells:
		var center = Vector2(pos.x * CELL + HALF, pos.y * CELL + HALF)
		draw_circle(center, HALF * (0.4 + pulse * 0.3), Color(0.69, 0.0, 1.0, 0.4 * pulse))


func _cell_color(cell: int) -> Color:
	match cell:
		MazeGenerator.CellType.PATH:   return C_PATH
		MazeGenerator.CellType.ROOM:   return C_ROOM
		MazeGenerator.CellType.ENTRY:  return C_ENTRY
		MazeGenerator.CellType.EXIT:   return C_EXIT
		MazeGenerator.CellType.TRAP:   return C_TRAP
		MazeGenerator.CellType.REWARD: return C_REWARD
		_:                             return C_WALL


func world_to_cell(world_pos: Vector2) -> Vector2i:
	return Vector2i(int(world_pos.x) / CELL, int(world_pos.y) / CELL)


func cell_to_world(cell_pos: Vector2i) -> Vector2:
	return Vector2(cell_pos.x * CELL + HALF, cell_pos.y * CELL + HALF)
