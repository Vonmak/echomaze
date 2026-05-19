class_name EnemyParasite
extends EnemyBase

## The Parasite lurks near reward clusters and weaponizes the player's greed.
## When the player collects any reward, the Parasite infects nearby uncollected
## rewards — converting them to traps silently.  The player only discovers
## this on the NEXT collection.  No direct chase; all damage is betrayal.

signal cell_infected(cell: Vector2i)

const INFECT_RADIUS = 4
const MAX_INFECT_PER_EVENT = 3   # cap so the maze doesn't flood with traps


func setup(grid: Array, w: int, h: int, astar: AStarPathfinder,
		player: Player, renderer: MazeRenderer) -> void:
	super.setup(grid, w, h, astar, player, renderer)
	if sprite:
		sprite.modulate = Color(0.2, 0.9, 0.2)    # sickly green
	_player_ref.collected_reward.connect(_on_player_collected)
	_seek_reward_cluster()


func _on_player_collected(_points: int) -> void:
	_infect_nearby(_player_ref.grid_pos)
	_seek_reward_cluster()   # drift toward the next cluster


func _infect_nearby(center: Vector2i) -> void:
	var infected = 0
	for x in range(center.x - INFECT_RADIUS, center.x + INFECT_RADIUS + 1):
		for y in range(center.y - INFECT_RADIUS, center.y + INFECT_RADIUS + 1):
			if infected >= MAX_INFECT_PER_EVENT:
				return
			if x < 0 or x >= _grid_w or y < 0 or y >= _grid_h:
				continue
			if _grid[x][y] == MazeGenerator.CellType.REWARD:
				_grid[x][y] = MazeGenerator.CellType.TRAP
				cell_infected.emit(Vector2i(x, y))
				AdaptationEngine.raise_tension(0.04)
				infected += 1


func _seek_reward_cluster() -> void:
	var rewards: Array = []
	for x in range(_grid_w):
		for y in range(_grid_h):
			if _grid[x][y] == MazeGenerator.CellType.REWARD:
				rewards.append(Vector2i(x, y))

	if rewards.is_empty():
		# No rewards left — fall back to normal patrol near player history
		_patrol_waypoints = PlayerAnalyzer.most_visited(3)
		_patrol_idx = 0
		set_state(State.PATROL)
		return

	# Sort by proximity and take the 3 closest clusters
	rewards.sort_custom(func(a, b):
		return a.distance_to(grid_pos) < b.distance_to(grid_pos))
	_patrol_waypoints = rewards.slice(0, min(3, rewards.size()))
	_patrol_idx = 0

	if current_state != State.CHASE:
		_next_patrol_step()
		set_state(State.PATROL)


# Parasite never initiates chase — it's passive danger
func _check_line_of_sight() -> void:
	pass


func _check_hearing() -> void:
	pass
