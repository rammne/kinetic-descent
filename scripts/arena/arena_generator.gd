class_name ArenaGenerator
extends Node2D
## Seeded procedural 28x18 arena (Issue #13).
## Pure layout (static, no nodes) + thin node builder + coalesced NavMesh rebake.

const GRID_SIZE: Vector2i = Vector2i(28, 18)
const TILE_SIZE: int = 64
const CENTER_TILE: Vector2i = Vector2i(14, 9)       # world (928, 608), next to the (896, 576) spawn
const CENTER_RESERVE: Rect2i = Rect2i(12, 7, 4, 4)  # x 12..15, y 7..10, kept clear (spawn/portal)
const CENTER_ZONE: Rect2i = Rect2i(8, 5, 12, 8)     # 96 tiles, scored for "open"
const COVER_MIN: int = 6
const COVER_MAX: int = 10
const HAZARD_MIN: int = 2
const HAZARD_MAX: int = 3
const COVER_AREA: Rect2i = Rect2i(3, 3, 22, 12)     # x 3..24, y 3..14 (keeps a 2-tile wall lane)
const COVER_MIN_GAP: int = 2        # Chebyshev, cover to cover (reject if less)
const HAZARD_COVER_GAP: int = 1     # reject hazards within this Chebyshev distance of a cover
const HAZARD_MIN_GAP: int = 5       # Chebyshev, hazard to hazard (reject if less)
const SPAWN_COUNT: int = 8
const OBJECTIVE_COUNT: int = 3
const OBJECTIVE_CENTER_GAP: int = 5
const OBJECTIVE_MIN_GAP: int = 6
const OBJECTIVE_CLEAR_RADIUS: int = 2  # 5x5 clear around each objective
const MAX_PLACEMENT_ATTEMPTS: int = 50
const MAX_LAYOUT_ATTEMPTS: int = 16
const MIN_OPEN_CENTER_RATIO: float = 0.35
const MIN_FLANK_CLUSTERS: int = 2
const NAV_COLLISION_MASK: int = 33  # world (1) + destructible (32)
const NAV_AGENT_RADIUS: float = 16.0

const FLOOR_COLOR: Color = Color(0.0509804, 0.0627451, 0.0901961, 1.0)  # #0D1017
const GRID_COLOR: Color = Color(0.0862745, 0.109804, 0.156863, 1.0)     # #161C28
const CENTER_RING_COLOR: Color = Color(0.0, 0.960784, 1.0, 0.10)

# One region per spawn: 4 corners, then 4 edge midpoints. All inside the wall lane.
const SPAWN_REGIONS: Array[Rect2i] = [
	Rect2i(1, 1, 2, 2),    # NW corner
	Rect2i(25, 1, 2, 2),   # NE corner
	Rect2i(25, 15, 2, 2),  # SE corner
	Rect2i(1, 15, 2, 2),   # SW corner
	Rect2i(10, 1, 8, 2),   # north middle
	Rect2i(10, 15, 8, 2),  # south middle
	Rect2i(1, 6, 2, 6),    # west middle
	Rect2i(25, 6, 2, 6),   # east middle
]

static var fallback_count: int = 0  # sweep test reads this; target is 0

@export var seed_override: int = -1  # >= 0 forces a seed (sandbox use)
@export var cover_scene: PackedScene = preload("res://scenes/arena/destructible_cover.tscn")
@export var hazard_scene: PackedScene = preload("res://scenes/arena/hazard_node.tscn")

var arena_data: ArenaData = ArenaData.new()

var _build_id: int = 0
var _is_baking: bool = false
var _rebake_queued: bool = false
var _rebake_scheduled: bool = false
var _floor_layer: Node2D = null

@onready var _nav_region: NavigationRegion2D = $NavigationRegion2D
@onready var _covers_root: Node2D = $NavigationRegion2D/Covers
@onready var _hazards_root: Node2D = $NavigationRegion2D/Hazards


## Tile-space layout. Everything is Vector2i until _to_arena_data converts it.
class TileLayout:
	var covers: Array[Vector2i] = []
	var hazards: Array[Vector2i] = []
	var spawns: Array[Vector2i] = []
	var objectives: Array[Vector2i] = []


# ==============================================================================
# Pure layout API (static, no nodes) - used by #22
# ==============================================================================

static func generate_layout(run_seed: int, floor_index: int) -> ArenaData:
	var rng: RandomNumberGenerator = _make_rng(run_seed, floor_index)
	var layout: TileLayout = null

	# Retries keep drawing from the same rng, so the result stays deterministic.
	for _attempt: int in MAX_LAYOUT_ATTEMPTS:
		var candidate: TileLayout = _attempt_layout(rng)
		if validate(candidate):
			layout = candidate
			break

	if layout == null:
		layout = _fallback_layout()
		fallback_count += 1
		push_warning("ArenaGenerator: fallback layout used (seed %d, floor %d)" % [run_seed, floor_index])

	return _to_arena_data(layout, run_seed, floor_index)


static func layout_hash(data: ArenaData) -> int:
	var h: int = 17
	var lists: Array = [
		data.spawn_points,
		data.objective_points,
		data.cover_positions,
		data.hazard_positions,
	]
	for list: Array in lists:
		h = h * 31 + list.size()
		for p: Vector2 in list:
			h = h * 31 + int(p.x)
			h = h * 31 + int(p.y)
	return h


static func validate(layout: TileLayout) -> bool:
	if layout.covers.size() < COVER_MIN or layout.covers.size() > COVER_MAX:
		return false
	if layout.hazards.size() < HAZARD_MIN or layout.hazards.size() > HAZARD_MAX:
		return false
	if layout.spawns.size() != SPAWN_COUNT:
		return false
	if layout.objectives.size() != OBJECTIVE_COUNT:
		return false

	var zone_tiles: int = CENTER_ZONE.size.x * CENTER_ZONE.size.y
	var open_ratio: float = float(_count_open_center(layout)) / float(zone_tiles)
	if open_ratio < MIN_OPEN_CENTER_RATIO:
		return false

	if _count_flank_clusters(layout) < MIN_FLANK_CLUSTERS:
		return false

	return _all_reachable(layout)


# ==============================================================================
# Layout steps (static)
# ==============================================================================

static func _make_rng(run_seed: int, floor_index: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ (floor_index * RunState.FLOOR_HASH_PRIME)
	return rng


static func _attempt_layout(rng: RandomNumberGenerator) -> TileLayout:
	# Order matters for determinism: covers, hazards, spawns, objectives.
	var layout := TileLayout.new()
	_place_covers(rng, layout)
	_place_hazards(rng, layout)
	_place_spawn_points(rng, layout)
	_place_objective_points(rng, layout)
	return layout


static func _place_covers(rng: RandomNumberGenerator, layout: TileLayout) -> void:
	var count: int = rng.randi_range(COVER_MIN, COVER_MAX)
	for _i: int in count:
		for _attempt: int in MAX_PLACEMENT_ATTEMPTS:
			# x is always drawn before y. Swapping the order changes every layout.
			var x: int = rng.randi_range(COVER_AREA.position.x, COVER_AREA.end.x - 1)
			var y: int = rng.randi_range(COVER_AREA.position.y, COVER_AREA.end.y - 1)
			var tile := Vector2i(x, y)

			if CENTER_RESERVE.has_point(tile):
				continue

			var ok: bool = true
			for other: Vector2i in layout.covers:
				if _chebyshev(tile, other) < COVER_MIN_GAP:
					ok = false
					break

			if ok:
				layout.covers.append(tile)
				break


static func _place_hazards(rng: RandomNumberGenerator, layout: TileLayout) -> void:
	var count: int = rng.randi_range(HAZARD_MIN, HAZARD_MAX)
	for _i: int in count:
		for _attempt: int in MAX_PLACEMENT_ATTEMPTS:
			var x: int = rng.randi_range(COVER_AREA.position.x, COVER_AREA.end.x - 1)
			var y: int = rng.randi_range(COVER_AREA.position.y, COVER_AREA.end.y - 1)
			var tile := Vector2i(x, y)

			if CENTER_RESERVE.has_point(tile):
				continue

			var ok: bool = true
			for cover: Vector2i in layout.covers:
				if _chebyshev(tile, cover) <= HAZARD_COVER_GAP:
					ok = false
					break

			if ok:
				for other: Vector2i in layout.hazards:
					if _chebyshev(tile, other) < HAZARD_MIN_GAP:
						ok = false
						break

			if ok:
				layout.hazards.append(tile)
				break


static func _place_spawn_points(rng: RandomNumberGenerator, layout: TileLayout) -> void:
	# The wall lane never contains covers or hazards (COVER_AREA starts 3 tiles in),
	# so no rejection checks are needed here.
	for region: Rect2i in SPAWN_REGIONS:
		var x: int = rng.randi_range(region.position.x, region.end.x - 1)
		var y: int = rng.randi_range(region.position.y, region.end.y - 1)
		layout.spawns.append(Vector2i(x, y))


static func _place_objective_points(rng: RandomNumberGenerator, layout: TileLayout) -> void:
	var blocked: Array[Vector2i] = _blocked_tiles(layout)
	for _i: int in OBJECTIVE_COUNT:
		for _attempt: int in MAX_PLACEMENT_ATTEMPTS:
			var x: int = rng.randi_range(COVER_AREA.position.x, COVER_AREA.end.x - 1)
			var y: int = rng.randi_range(COVER_AREA.position.y, COVER_AREA.end.y - 1)
			var tile := Vector2i(x, y)

			if _chebyshev(tile, CENTER_TILE) < OBJECTIVE_CENTER_GAP:
				continue

			var ok: bool = true
			for b: Vector2i in blocked:
				if _chebyshev(tile, b) <= OBJECTIVE_CLEAR_RADIUS:
					ok = false
					break

			if ok:
				for other: Vector2i in layout.objectives:
					if _chebyshev(tile, other) < OBJECTIVE_MIN_GAP:
						ok = false
						break

			if ok:
				layout.objectives.append(tile)
				break


static func _fallback_layout() -> TileLayout:
	# Hand-checked: 8 covers, 2 hazards, clear center, everything reachable.
	var layout := TileLayout.new()
	layout.covers = [
		Vector2i(4, 4), Vector2i(9, 3), Vector2i(18, 3), Vector2i(23, 4),
		Vector2i(4, 13), Vector2i(9, 14), Vector2i(18, 14), Vector2i(23, 13),
	]
	layout.hazards = [Vector2i(6, 9), Vector2i(21, 9)]
	layout.spawns = [
		Vector2i(1, 1), Vector2i(26, 1), Vector2i(26, 16), Vector2i(1, 16),
		Vector2i(13, 1), Vector2i(13, 16), Vector2i(1, 8), Vector2i(26, 8),
	]
	layout.objectives = [Vector2i(14, 3), Vector2i(14, 14), Vector2i(3, 9)]
	return layout


static func _to_arena_data(layout: TileLayout, run_seed: int, floor_index: int) -> ArenaData:
	var data := ArenaData.new()
	data.grid_size = GRID_SIZE
	data.tile_size = TILE_SIZE
	data.floor_index = maxi(floor_index, 1)
	data.arena_seed = run_seed

	var center := Vector2(GRID_SIZE.x * TILE_SIZE * 0.5, GRID_SIZE.y * TILE_SIZE * 0.5)  # (896, 576)
	data.player_spawn_point = center
	data.portal_point = center

	for tile: Vector2i in layout.spawns:
		data.spawn_points.append(_tile_to_world(tile))
	for tile: Vector2i in layout.objectives:
		data.objective_points.append(_tile_to_world(tile))
	for tile: Vector2i in layout.covers:
		data.cover_positions.append(_tile_to_world(tile))
	for tile: Vector2i in layout.hazards:
		data.hazard_positions.append(_tile_to_world(tile))
	return data


# ==============================================================================
# Validators and tile helpers (static)
# ==============================================================================

static func _count_open_center(layout: TileLayout) -> int:
	# A CENTER_ZONE tile is open if no cover/hazard is in its 3x3 neighborhood.
	var blocked: Array[Vector2i] = _blocked_tiles(layout)
	var open_count: int = 0
	for y: int in range(CENTER_ZONE.position.y, CENTER_ZONE.end.y):
		for x: int in range(CENTER_ZONE.position.x, CENTER_ZONE.end.x):
			var tile := Vector2i(x, y)
			var is_open: bool = true
			for b: Vector2i in blocked:
				if _chebyshev(tile, b) <= 1:
					is_open = false
					break
			if is_open:
				open_count += 1
	return open_count


static func _count_flank_clusters(layout: TileLayout) -> int:
	# 8-connected clusters of blocked tiles that do not touch the wall ring.
	var blocked: Dictionary = {}
	for tile: Vector2i in _blocked_tiles(layout):
		blocked[tile] = true

	var visited: Dictionary = {}
	var clusters: int = 0
	for start: Vector2i in blocked:
		if visited.has(start):
			continue
		visited[start] = true
		var touches_ring: bool = false
		var stack: Array[Vector2i] = [start]
		while not stack.is_empty():
			var current: Vector2i = stack.pop_back()
			if current.x <= 0 or current.x >= GRID_SIZE.x - 1 \
					or current.y <= 0 or current.y >= GRID_SIZE.y - 1:
				touches_ring = true
			for dy: int in range(-1, 2):
				for dx: int in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var neighbor: Vector2i = current + Vector2i(dx, dy)
					if blocked.has(neighbor) and not visited.has(neighbor):
						visited[neighbor] = true
						stack.append(neighbor)
		if not touches_ring:
			clusters += 1
	return clusters


static func _all_reachable(layout: TileLayout) -> bool:
	# 4-connected flood fill from the center over the interior (the wall ring is excluded).
	var blocked: Dictionary = {}
	for tile: Vector2i in _blocked_tiles(layout):
		blocked[tile] = true

	var free_count: int = (GRID_SIZE.x - 2) * (GRID_SIZE.y - 2) - blocked.size()
	var visited: Dictionary = {CENTER_TILE: true}
	var stack: Array[Vector2i] = [CENTER_TILE]
	var dirs: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

	while not stack.is_empty():
		var current: Vector2i = stack.pop_back()
		for dir: Vector2i in dirs:
			var neighbor: Vector2i = current + dir
			if neighbor.x < 1 or neighbor.x > GRID_SIZE.x - 2 \
					or neighbor.y < 1 or neighbor.y > GRID_SIZE.y - 2:
				continue
			if blocked.has(neighbor) or visited.has(neighbor):
				continue
			visited[neighbor] = true
			stack.append(neighbor)

	# Reached count == free count means no sealed pockets anywhere,
	# which also covers hazards (they are blocked tiles with free neighbors).
	if visited.size() != free_count:
		return false
	for tile: Vector2i in layout.spawns:
		if not visited.has(tile):
			return false
	for tile: Vector2i in layout.objectives:
		if not visited.has(tile):
			return false
	return true


static func _blocked_tiles(layout: TileLayout) -> Array[Vector2i]:
	var blocked: Array[Vector2i] = []
	blocked.append_array(layout.covers)
	blocked.append_array(layout.hazards)
	return blocked


static func _chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


static func _tile_to_world(tile: Vector2i) -> Vector2:
	return Vector2((tile.x + 0.5) * TILE_SIZE, (tile.y + 0.5) * TILE_SIZE)


static func _tile_index(tile: Vector2i) -> int:
	return tile.y * GRID_SIZE.x + tile.x


# ==============================================================================
# Node builder + navigation (instance)
# ==============================================================================

func _ready() -> void:
	if not EventBus.cover_destroyed.is_connected(_on_cover_destroyed):
		EventBus.cover_destroyed.connect(_on_cover_destroyed)
	if not EventBus.hazard_detonated.is_connected(_on_hazard_detonated):
		EventBus.hazard_detonated.connect(_on_hazard_detonated)
	if not EventBus.floor_descended.is_connected(_on_floor_descended):
		EventBus.floor_descended.connect(_on_floor_descended)
	if not EventBus.run_started.is_connected(_on_run_started):
		EventBus.run_started.connect(_on_run_started)

	_setup_floor_layer()
	_setup_navigation()
	build_floor(_resolve_seed(RunState.run_seed), RunState.floor_index)


func _exit_tree() -> void:
	if EventBus.cover_destroyed.is_connected(_on_cover_destroyed):
		EventBus.cover_destroyed.disconnect(_on_cover_destroyed)
	if EventBus.hazard_detonated.is_connected(_on_hazard_detonated):
		EventBus.hazard_detonated.disconnect(_on_hazard_detonated)
	if EventBus.floor_descended.is_connected(_on_floor_descended):
		EventBus.floor_descended.disconnect(_on_floor_descended)
	if EventBus.run_started.is_connected(_on_run_started):
		EventBus.run_started.disconnect(_on_run_started)
	if _nav_region != null and _nav_region.bake_finished.is_connected(_on_nav_bake_finished):
		_nav_region.bake_finished.disconnect(_on_nav_bake_finished)


func get_arena_data() -> ArenaData:
	return arena_data


func _resolve_seed(run_seed: int) -> int:
	return seed_override if seed_override >= 0 else run_seed


func build_floor(run_seed: int, floor_index: int) -> void:
	# _build_id lets a newer call cancel an older one that is still waiting on a frame.
	_build_id += 1
	var my_id: int = _build_id

	await _clear_floor()
	if my_id != _build_id:
		return

	arena_data = generate_layout(run_seed, floor_index)
	_spawn_nodes(arena_data)
	request_nav_rebake()

	# Frame 1 runs the deferred bake, frame 2 lets the nav map sync,
	# so the Director never spawns onto an empty mesh.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if my_id != _build_id:
		return

	EventBus.arena_generated.emit(arena_data, arena_data.floor_index)


func _clear_floor() -> void:
	for container: Node2D in [_covers_root, _hazards_root]:
		for child: Node in container.get_children():
			if child is CollisionObject2D:
				(child as CollisionObject2D).collision_layer = 0
			child.queue_free()
	await get_tree().physics_frame


func _spawn_nodes(data: ArenaData) -> void:
	for pos: Vector2 in data.cover_positions:
		var cover: Node2D = cover_scene.instantiate() as Node2D
		cover.position = pos
		_covers_root.add_child(cover)
	for pos: Vector2 in data.hazard_positions:
		var hazard: Node2D = hazard_scene.instantiate() as Node2D
		hazard.position = pos
		_hazards_root.add_child(hazard)


func _setup_floor_layer() -> void:
	_floor_layer = Node2D.new()
	_floor_layer.name = &"FloorLayer"
	_floor_layer.z_index = -10
	_floor_layer.draw.connect(_on_floor_layer_draw)
	add_child(_floor_layer)
	move_child(_floor_layer, 0)
	_floor_layer.queue_redraw()


func _on_floor_layer_draw() -> void:
	if _floor_layer == null:
		return
	var width: float = float(GRID_SIZE.x * TILE_SIZE)
	var height: float = float(GRID_SIZE.y * TILE_SIZE)
	_floor_layer.draw_rect(Rect2(0.0, 0.0, width, height), FLOOR_COLOR, true)

	for x: int in range(GRID_SIZE.x + 1):
		var px: float = float(x * TILE_SIZE)
		_floor_layer.draw_line(Vector2(px, 0.0), Vector2(px, height), GRID_COLOR, 1.0)
	for y: int in range(GRID_SIZE.y + 1):
		var py: float = float(y * TILE_SIZE)
		_floor_layer.draw_line(Vector2(0.0, py), Vector2(width, py), GRID_COLOR, 1.0)

	var center := Vector2(width * 0.5, height * 0.5)
	_floor_layer.draw_arc(center, 68.0, 0.0, TAU, 36, CENTER_RING_COLOR, 2.0)


func _setup_navigation() -> void:
	if _nav_region == null:
		return

	var nav_poly: NavigationPolygon = _nav_region.navigation_polygon
	if nav_poly == null:
		nav_poly = NavigationPolygon.new()
		_nav_region.navigation_polygon = nav_poly

	nav_poly.parsed_geometry_type = NavigationPolygon.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_poly.parsed_collision_mask = NAV_COLLISION_MASK
	nav_poly.source_geometry_mode = NavigationPolygon.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	nav_poly.agent_radius = NAV_AGENT_RADIUS
	nav_poly.clear()

	var inset: float = float(TILE_SIZE)
	var right: float = float(GRID_SIZE.x * TILE_SIZE) - inset
	var bottom: float = float(GRID_SIZE.y * TILE_SIZE) - inset
	nav_poly.add_outline(PackedVector2Array([
		Vector2(inset, inset),
		Vector2(right, inset),
		Vector2(right, bottom),
		Vector2(inset, bottom),
	]))

	if not _nav_region.bake_finished.is_connected(_on_nav_bake_finished):
		_nav_region.bake_finished.connect(_on_nav_bake_finished)
	# No bake here: build_floor owns the first bake.


func request_nav_rebake() -> void:
	_rebake_queued = true
	if _is_baking or _rebake_scheduled:
		return
	_rebake_scheduled = true
	call_deferred(&"_execute_nav_rebake")


func _execute_nav_rebake() -> void:
	_rebake_scheduled = false
	if not is_inside_tree() or not is_instance_valid(_nav_region):
		return
	if _nav_region.is_baking():
		_rebake_queued = true
		return
	if not _rebake_queued:
		return

	_rebake_queued = false
	_is_baking = true
	_nav_region.bake_navigation_polygon(false)
	_is_baking = _nav_region.is_baking()
	if not _is_baking and _rebake_queued:
		_rebake_scheduled = true
		call_deferred(&"_execute_nav_rebake")


func _on_nav_bake_finished() -> void:
	_is_baking = false
	if _rebake_queued and not _rebake_scheduled:
		_rebake_scheduled = true
		call_deferred(&"_execute_nav_rebake")


func _on_cover_destroyed(_pos: Vector2) -> void:
	request_nav_rebake()


func _on_hazard_detonated(_pos: Vector2, _radius: float) -> void:
	# A canister clears its collision but never emits cover_destroyed, so rebake here too.
	request_nav_rebake()


func _on_floor_descended(new_floor: int) -> void:
	build_floor(_resolve_seed(RunState.run_seed), new_floor)


func _on_run_started(run_seed: int, _is_daily: bool) -> void:
	build_floor(_resolve_seed(run_seed), 1)
