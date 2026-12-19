class_name TestArena
extends Node2D
## Static 28x18 test arena (Issue #08).
## Floor #0D1017 with #161C28 64px grid lines, layer-1 perimeter walls,
## 4 symmetric DestructibleCover pillars, 2 HazardNode amber canisters,
## NavigationRegion2D with coalesced runtime rebaking on EventBus.cover_destroyed,
## and ArenaData populated & broadcast via EventBus.arena_generated.

const GRID_SIZE: Vector2i = Vector2i(28, 18)
const TILE_SIZE: int = 64
const FLOOR_COLOR: Color = Color(0.0509804, 0.0627451, 0.0901961, 1.0) # #0D1017
const GRID_COLOR: Color = Color(0.0862745, 0.109804, 0.156863, 1.0) # #161C28
const CENTER_RING_COLOR: Color = Color(0.0, 0.960784, 1.0, 0.10)
const NAV_COLLISION_MASK: int = 33 # world (1) + destructible (32)
const NAV_AGENT_RADIUS: float = 16.0

var arena_data: ArenaData = ArenaData.new()

var _is_baking: bool = false
var _rebake_queued: bool = false
var _rebake_scheduled: bool = false
var _floor_layer: Node2D = null

@onready var _nav_region: NavigationRegion2D = $NavigationRegion2D
@onready var _covers_root: Node2D = $NavigationRegion2D/Covers
@onready var _hazards_root: Node2D = $NavigationRegion2D/Hazards


func _ready() -> void:
	_setup_floor_layer()
	_populate_arena_data()
	_setup_navigation()
	if not EventBus.cover_destroyed.is_connected(_on_cover_destroyed):
		EventBus.cover_destroyed.connect(_on_cover_destroyed)
	EventBus.arena_generated.emit(arena_data, arena_data.floor_index)


func _exit_tree() -> void:
	if EventBus.cover_destroyed.is_connected(_on_cover_destroyed):
		EventBus.cover_destroyed.disconnect(_on_cover_destroyed)
	if _nav_region != null and _nav_region.bake_finished.is_connected(_on_nav_bake_finished):
		_nav_region.bake_finished.disconnect(_on_nav_bake_finished)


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

	# Subtle spawn-center visual anchor so open arena center reads immediately.
	var center: Vector2 = Vector2(width * 0.5, height * 0.5)
	_floor_layer.draw_arc(center, 68.0, 0.0, TAU, 36, CENTER_RING_COLOR, 2.0)


func get_arena_data() -> ArenaData:
	return arena_data


func request_nav_rebake() -> void:
	_rebake_queued = true
	if _is_baking or _rebake_scheduled:
		return
	_rebake_scheduled = true
	call_deferred(&"_execute_nav_rebake")


func _populate_arena_data() -> void:
	var data := ArenaData.new()
	data.grid_size = GRID_SIZE
	data.tile_size = TILE_SIZE
	data.floor_index = maxi(RunState.floor_index, 1)
	data.arena_seed = RunState.run_seed

	var world_w: float = float(GRID_SIZE.x * TILE_SIZE)
	var world_h: float = float(GRID_SIZE.y * TILE_SIZE)
	data.player_spawn_point = Vector2(world_w * 0.5, world_h * 0.5) # (896, 576)
	data.portal_point = Vector2(world_w * 0.5, world_h * 0.5)

	data.spawn_points = [
		Vector2(192.0, 192.0),
		Vector2(896.0, 160.0),
		Vector2(1600.0, 192.0),
		Vector2(1632.0, 576.0),
		Vector2(1600.0, 960.0),
		Vector2(896.0, 992.0),
		Vector2(192.0, 960.0),
		Vector2(160.0, 576.0),
	]

	data.objective_points = [
		Vector2(896.0, 320.0),
		Vector2(352.0, 576.0),
		Vector2(1440.0, 576.0),
	]

	data.cover_positions = []
	if _covers_root != null:
		for child: Node in _covers_root.get_children():
			if child is Node2D:
				data.cover_positions.append((child as Node2D).position)

	data.hazard_positions = []
	if _hazards_root != null:
		for child: Node in _hazards_root.get_children():
			if child is Node2D:
				data.hazard_positions.append((child as Node2D).position)

	arena_data = data


func _setup_navigation() -> void:
	if _nav_region == null:
		return

	var nav_poly := _nav_region.navigation_polygon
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

	request_nav_rebake()


func _on_cover_destroyed(_pos: Vector2) -> void:
	request_nav_rebake()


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
