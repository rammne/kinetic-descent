class_name ArenaData
extends Resource
## Data contract describing a static or procedurally generated 28x18 arena (Slice 0 #04).

@export var grid_size: Vector2i = Vector2i(28, 18)
@export var tile_size: int = 64
@export var floor_index: int = 1
@export var arena_seed: int = 0

@export_group("Key Points")
@export var player_spawn_point: Vector2 = Vector2.ZERO
@export var spawn_points: Array[Vector2] = []
@export var objective_points: Array[Vector2] = []
@export var portal_point: Vector2 = Vector2.ZERO

@export_group("Interactive Elements")
@export var cover_positions: Array[Vector2] = []
@export var hazard_positions: Array[Vector2] = []


func get_world_bounds() -> Rect2:
	return Rect2(Vector2.ZERO, Vector2(grid_size.x * tile_size, grid_size.y * tile_size))
