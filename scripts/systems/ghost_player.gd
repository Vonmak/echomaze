class_name GhostPlayer
extends Node2D

## Replays a previously recorded run as a faded translucent trail.
## Shows where a past version of the player walked — and where they died.
## Attach to the game scene root.  Call load_run() after the maze is ready.

const STEP_INTERVAL = 0.18   # seconds between ghost moves (feels natural at normal speed)
const TRAIL_LENGTH  = 12     # how many past positions to draw as fading dots
const GHOST_ALPHA   = 0.30   # base opacity of the ghost sprite
const TRAIL_ALPHA   = 0.14   # opacity of trail dots

@export var cell_size: int = MazeRenderer.CELL

var _run: Array       = []    # Array[Vector2i] from RunRecorder
var _index: int       = 0
var _timer: float     = 0.0
var _active: bool     = false
var _trail: Array     = []    # ring buffer of recent world positions

@onready var _sprite: Sprite2D = $Sprite


func _ready() -> void:
	visible = false
	if _sprite:
		_sprite.modulate = Color(0.0, 0.85, 1.0, GHOST_ALPHA)


func load_run(run: Array) -> void:
	if run.is_empty():
		return
	_run   = run
	_index = 0
	_trail.clear()
	_active = true
	visible = true
	_snap_to_current()


func _process(delta: float) -> void:
	if not _active or _run.is_empty():
		return

	_timer += delta
	if _timer >= STEP_INTERVAL:
		_timer = 0.0
		_advance()

	queue_redraw()


func _advance() -> void:
	_index += 1
	if _index >= _run.size():
		# Loop the ghost run
		_index = 0
		_trail.clear()

	_trail.append(position)
	if _trail.size() > TRAIL_LENGTH:
		_trail.pop_front()

	_snap_to_current()


func _snap_to_current() -> void:
	if _index >= _run.size():
		return
	var cell: Vector2i = _run[_index]
	position = Vector2(cell.x * cell_size + cell_size / 2,
					   cell.y * cell_size + cell_size / 2)


func _draw() -> void:
	# Draw fading dots for trail positions
	for i in range(_trail.size()):
		var ratio = float(i) / float(max(_trail.size() - 1, 1))
		var alpha = TRAIL_ALPHA * ratio
		var radius = cell_size * 0.18 * ratio
		# Convert world position to local space
		var local_pos = to_local(_trail[i])
		draw_circle(local_pos, radius, Color(0.0, 0.85, 1.0, alpha))


func stop() -> void:
	_active = false
	visible = false
	_trail.clear()
