class_name ArenaGenerator
extends Node2D
## Seeded procedural 28x18 arena (Issue #13).
## Pure layout (static, no nodes) + thin node builder + coalesced NavMesh rebake.

const GRID_SIZE: Vector2i = Vector2i(28, 18)
const TILE_SIZE: int = 64
const CENTER_RESERVE: Rect2i = Rect2i(12, 7, 4, 4)  # x 12..15, y 7..10, kept clear (spawn/portal)
const CENTER_ZONE: Rect2i = Rect2i(8, 5, 12, 8)     # 96 tiles, scored for "open"
const COVER_MIN: int = 6
const COVER_MAX: int = 10
const HAZARD_MIN: int = 2
const HAZARD_MAX: int = 3
const COVER_AREA: Rect2i = Rect2i(3, 3, 22, 12)     # x 3..24, y 3..14 (2-tile wall lane)
const COVER_MIN_GAP: int = 2        # Chebyshev, cover to cover
const HAZARD_COVER_GAP: int = 1     # Chebyshev, hazard to cover
const HAZARD_MIN_GAP: int = 5       # Chebyshev, hazard to hazard
const OBJECTIVE_COUNT: int = 3
const OBJECTIVE_CENTER_GAP: int = 5
const OBJECTIVE_MIN_GAP: int = 6
const MAX_PLACEMENT_ATTEMPTS: int = 50
const MAX_LAYOUT_ATTEMPTS: int = 16
const MIN_OPEN_CENTER_RATIO: float = 0.35
const MIN_FLANK_CLUSTERS: int = 2
const NAV_COLLISION_MASK: int = 33  # world (1) + destructible (32)
const NAV_AGENT_RADIUS: float = 16.0

static var fallback_count: int = 0  # sweep test reads this; target is 0

@export var seed_override: int = -1  # >= 0 forces a seed (sandbox use)
@export var cover_scene: PackedScene = preload("res://scenes/arena/destructible_cover.tscn")
@export var hazard_scene: PackedScene = preload("res://scenes/arena/hazard_node.tscn")

var arena_data: ArenaData = ArenaData.new()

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


static func generate_layout(run_seed: int, floor_index: int) -> ArenaData:
	return ArenaData.new()


static func layout_hash(_data: ArenaData) -> int:
	return 0


static func validate(_layout: TileLayout) -> bool:
	return false


static func _make_rng(_run_seed: int, _floor_index: int) -> RandomNumberGenerator:
	return RandomNumberGenerator.new()


static func _attempt_layout(_rng: RandomNumberGenerator) -> TileLayout:
	return TileLayout.new()


static func _place_covers(_rng: RandomNumberGenerator, _layout: TileLayout) -> void:
	pass


static func _place_hazards(_rng: RandomNumberGenerator, _layout: TileLayout) -> void:
	pass


static func _place_spawn_points(_rng: RandomNumberGenerator, _layout: TileLayout) -> void:
	pass


static func _place_objective_points(_rng: RandomNumberGenerator, _layout: TileLayout) -> void:
	pass


static func _fallback_layout() -> TileLayout:
	return TileLayout.new()


static func _to_arena_data(_layout: TileLayout, _run_seed: int, _floor_index: int) -> ArenaData:
	return ArenaData.new()


static func _count_open_center(_layout: TileLayout) -> int:
	return 0


static func _count_flank_clusters(_layout: TileLayout) -> int:
	return 0


static func _all_reachable(_layout: TileLayout) -> bool:
	return false


static func _chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


static func _tile_to_world(tile: Vector2i) -> Vector2:
	return Vector2((tile.x + 0.5) * TILE_SIZE, (tile.y + 0.5) * TILE_SIZE)


static func _tile_index(tile: Vector2i) -> int:
	return tile.y * GRID_SIZE.x + tile.x


func _ready() -> void:
	pass


func _exit_tree() -> void:
	pass


func get_arena_data() -> ArenaData:
	return arena_data


func build_floor(_run_seed: int, _floor_index: int) -> void:
	pass


func _clear_floor() -> void:
	pass


func _spawn_nodes(_data: ArenaData) -> void:
	pass


func _setup_floor_layer() -> void:
	pass


func _on_floor_layer_draw() -> void:
	pass


func _setup_navigation() -> void:
	pass


func request_nav_rebake() -> void:
	pass


func _execute_nav_rebake() -> void:
	pass


func _on_nav_bake_finished() -> void:
	pass


func _on_cover_destroyed(_pos: Vector2) -> void:
	request_nav_rebake()


func _on_hazard_detonated(_pos: Vector2, _radius: float) -> void:
	request_nav_rebake()


func _on_floor_descended(_new_floor: int) -> void:
	pass


func _on_run_started(_run_seed: int, _is_daily: bool) -> void:
	pass
