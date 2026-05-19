class_name EnemyHunter
extends EnemyBase

## The Hunter uses the player's heatmap for patrol, not Markov prediction.
## It ignores where the player is going and goes where the player has BEEN —
## occupying comfort zones and forcing the player out of habitual routes.
## High speed makes avoidance genuinely stressful.

const SPEED_MULT   = 1.55
const WAYPOINT_CAP = 5    # max hot-cells to cycle through


func setup(grid: Array, w: int, h: int, astar: AStarPathfinder,
		player: Player, renderer: MazeRenderer) -> void:
	# Boost speed before super.setup so patrol waypoints use correct radius
	move_speed  *= SPEED_MULT
	chase_speed *= SPEED_MULT
	super.setup(grid, w, h, astar, player, renderer)
	if sprite:
		sprite.modulate = Color(1.0, 0.45, 0.0)   # orange — aggressive


func _build_patrol_route() -> void:
	var hot = PlayerAnalyzer.most_visited(WAYPOINT_CAP + 2)
	if hot.is_empty():
		super._build_patrol_route()
		return

	# Filter to only cells this Hunter can actually reach
	var reachable = _astar.reachable_cells(spawn_pos, patrol_radius)
	var reachable_set: Dictionary = {}
	for c in reachable:
		reachable_set[c] = true

	_patrol_waypoints = []
	for c in hot:
		if reachable_set.has(c):
			_patrol_waypoints.append(c)
			if _patrol_waypoints.size() >= WAYPOINT_CAP:
				break

	if _patrol_waypoints.is_empty():
		super._build_patrol_route()


# Refresh patrol route mid-game when heatmap grows (called from spawner after N moves)
func refresh_patrol() -> void:
	_build_patrol_route()
	_patrol_idx = 0
	_next_patrol_step()
