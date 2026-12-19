class_name DestructibleCover
extends StaticBody2D
## Destructible geometric cover pillar (Issue #08).
## Layer 6 (destructible = 32), group "destructible", cracks at <66% and <33% HP,
## disables collision before emitting EventBus.cover_destroyed for runtime NavMesh rebakes.

const GROUP_NAME: StringName = &"destructible"
const COLOR_FLASH: Color = Color(1.0, 1.0, 1.0, 1.0)
const COLOR_STAGE_CRITICAL: Color = Color(1.0, 0.72, 0.45, 1.0)

@export var max_hp: float = 80.0
@export var current_hp: float = 80.0

var _destroyed: bool = false
var _flash_tween: Tween = null

@onready var _collision_shape: CollisionShape2D = $CollisionShape2D
@onready var _visual_root: Node2D = $VisualRoot
@onready var _crack_stage_1: Line2D = $VisualRoot/CrackStage1
@onready var _crack_stage_2: Line2D = $VisualRoot/CrackStage2
@onready var _inner_polygon: Polygon2D = $VisualRoot/InnerPolygon


func _ready() -> void:
	add_to_group(GROUP_NAME)
	collision_layer = 32
	collision_mask = 0
	max_hp = maxf(max_hp, 1.0)
	current_hp = clampf(current_hp, 0.0, max_hp)
	_update_crack_visuals()


func take_damage(amount: float, hit_direction: Vector2 = Vector2.ZERO, _is_crit: bool = false) -> void:
	if _destroyed or amount <= 0.0:
		return
	current_hp = maxf(current_hp - amount, 0.0)
	_update_crack_visuals()
	if current_hp <= 0.0:
		_shatter(hit_direction)
	else:
		_play_hit_flash()


func get_hp_ratio() -> float:
	return clampf(current_hp / maxf(max_hp, 1.0), 0.0, 1.0)


func _update_crack_visuals() -> void:
	var ratio: float = get_hp_ratio()
	if _crack_stage_1 != null:
		_crack_stage_1.visible = ratio < 0.66
	if _crack_stage_2 != null:
		_crack_stage_2.visible = ratio < 0.33
	if _inner_polygon != null:
		_inner_polygon.color = (
			Color(0.36, 0.32, 0.30, 1.0) if ratio < 0.33
			else Color(0.231373, 0.286275, 0.388235, 1.0)
		)


func _play_hit_flash() -> void:
	if _visual_root == null:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_visual_root.modulate = (
		COLOR_STAGE_CRITICAL if get_hp_ratio() < 0.33 else COLOR_FLASH
	)
	_flash_tween = create_tween()
	_flash_tween.tween_property(_visual_root, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.09)


func _shatter(hit_direction: Vector2) -> void:
	if _destroyed:
		return
	_destroyed = true
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()

	# Clear collision layer immediately and defer disabling shape (safe inside physics signals)
	# so runtime NavMesh rebakes queued after cover_destroyed see the cleared footprint.
	collision_layer = 0
	if _collision_shape != null:
		_collision_shape.set_deferred(&"disabled", true)

	_spawn_shatter_shards(hit_direction)
	EventBus.cover_destroyed.emit(global_position)
	queue_free()


func _spawn_shatter_shards(hit_direction: Vector2) -> void:
	var fx_parent: Node = get_parent()
	if fx_parent == null:
		return

	var origin: Vector2 = global_position
	var base_dir: Vector2 = hit_direction.normalized() if hit_direction.length_squared() > 0.0001 else Vector2.RIGHT
	const SHARD_COUNT: int = 8
	for i: int in SHARD_COUNT:
		var angle: float = (TAU * float(i) / float(SHARD_COUNT)) + 0.22
		var dir: Vector2 = Vector2.from_angle(angle)
		var push: Vector2 = (dir * 0.7 + base_dir * 0.45).normalized()
		var distance: float = 42.0 + float((i * 19) % 34)
		var shard_size: float = 6.0 + float((i * 7) % 6)

		var shard := Polygon2D.new()
		shard.polygon = PackedVector2Array([
			Vector2(shard_size, 0.0),
			Vector2(-shard_size * 0.65, -shard_size * 0.6),
			Vector2(-shard_size * 0.4, shard_size * 0.7),
		])
		shard.color = (
			Color(0.55, 0.65, 0.80, 1.0) if (i % 2 == 0)
			else Color(0.28, 0.36, 0.48, 1.0)
		)
		fx_parent.add_child(shard)
		var start_pos: Vector2 = origin + dir * 10.0
		shard.global_position = start_pos
		shard.global_rotation = angle

		var duration: float = 0.28 + float((i * 5) % 4) * 0.04
		var target_pos: Vector2 = start_pos + push * distance
		var tween := shard.create_tween()
		tween.set_parallel(true)
		tween.tween_property(shard, "global_position", target_pos, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(shard, "global_rotation", angle + (1.8 if i % 2 == 0 else -1.8), duration)
		tween.tween_property(shard, "scale", Vector2(0.25, 0.25), duration)
		tween.tween_property(shard, "modulate:a", 0.0, duration)
		tween.chain().tween_callback(shard.queue_free)
