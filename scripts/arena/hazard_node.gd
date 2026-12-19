class_name HazardNode
extends StaticBody2D
## Volatile amber diamond canister (Issue #08, GDD §8.1).
## Groups "destructible" + "hazards", layer 6 (32).
## Detonates on HP <= 0, player shove, or collision with a shoved/stunned enemy.

const GROUP_DESTRUCTIBLE: StringName = &"destructible"
const GROUP_HAZARDS: StringName = &"hazards"
const BLAST_QUERY_MASK: int = 36 # enemies (4) + destructible (32)
const RING_SEGMENTS: int = 28

@export var max_hp: float = 25.0
@export var explosion_radius: float = 180.0
@export var explosion_damage: float = 85.0
@export var knockback_impulse: float = 520.0
@export var cover_damage: float = 45.0
@export var chain_delay: float = 0.08

var current_hp: float = 25.0
var _detonated: bool = false
var _chain_queued: bool = false
var _pulse_time: float = 0.0
var _flash_tween: Tween = null

@onready var _collision_shape: CollisionShape2D = $CollisionShape2D
@onready var _contact_sensor: Area2D = $ContactSensor
@onready var _contact_shape: CollisionShape2D = $ContactSensor/CollisionShape2D
@onready var _core_polygon: Polygon2D = $VisualRoot/CorePolygon
@onready var _visual_root: Node2D = $VisualRoot


func _ready() -> void:
	add_to_group(GROUP_DESTRUCTIBLE)
	add_to_group(GROUP_HAZARDS)
	collision_layer = 32
	collision_mask = 0
	max_hp = maxf(max_hp, 1.0)
	current_hp = max_hp
	if _contact_sensor != null:
		_contact_sensor.collision_layer = 0
		_contact_sensor.collision_mask = 4 # enemies
		_contact_sensor.body_entered.connect(_on_contact_sensor_body_entered)


func _process(delta: float) -> void:
	if _detonated or _core_polygon == null:
		return
	_pulse_time += delta * 5.0
	var s: float = 1.0 + sin(_pulse_time) * 0.14
	_core_polygon.scale = Vector2(s, s)


func take_damage(amount: float, _hit_direction: Vector2 = Vector2.ZERO, _is_crit: bool = false) -> void:
	if _detonated or amount <= 0.0:
		return
	current_hp = maxf(current_hp - amount, 0.0)
	if current_hp <= 0.0:
		detonate()
	else:
		_play_hit_flash()


func on_shoved(_direction: Vector2) -> void:
	if _detonated:
		return
	detonate()


func get_hp_ratio() -> float:
	return clampf(current_hp / maxf(max_hp, 1.0), 0.0, 1.0)


func queue_chain_detonation(delay: float) -> void:
	if _detonated or _chain_queued:
		return
	_chain_queued = true
	if _visual_root != null:
		_visual_root.modulate = Color(1.0, 1.0, 1.0, 1.0)
	var wait_time: float = maxf(delay, 0.01)
	var timer := get_tree().create_timer(wait_time)
	timer.timeout.connect(_on_chain_timer_timeout)


func detonate() -> void:
	if _detonated:
		return
	_detonated = true
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()

	collision_layer = 0
	if _collision_shape != null:
		_collision_shape.set_deferred(&"disabled", true)
	if _contact_shape != null:
		_contact_shape.set_deferred(&"disabled", true)
	if _contact_sensor != null:
		_contact_sensor.set_deferred(&"monitoring", false)

	var blast_origin: Vector2 = global_position
	EventBus.hazard_detonated.emit(blast_origin, explosion_radius)
	_apply_blast_effects(blast_origin)
	_spawn_shockwave_fx(blast_origin)
	queue_free()


func _on_chain_timer_timeout() -> void:
	detonate()


func _on_contact_sensor_body_entered(body: Node2D) -> void:
	if _detonated or body == null:
		return
	if body is EnemyBase:
		var enemy: EnemyBase = body
		if enemy.shoved_timer > 0.0 or enemy.stun_timer > 0.0:
			detonate()


func _apply_blast_effects(blast_origin: Vector2) -> void:
	var world: World2D = get_world_2d()
	if world == null:
		return
	var space_state: PhysicsDirectSpaceState2D = world.direct_space_state
	var circle := CircleShape2D.new()
	circle.radius = explosion_radius

	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = circle
	params.transform = Transform2D(0.0, blast_origin)
	params.collision_mask = BLAST_QUERY_MASK
	params.collide_with_bodies = true
	params.collide_with_areas = false
	params.exclude = [get_rid()]

	var hits: Array[Dictionary] = space_state.intersect_shape(params, 64)
	var seen_ids: Dictionary = {}
	for hit: Dictionary in hits:
		var collider_variant: Variant = hit.get("collider")
		if not (collider_variant is Node2D):
			continue
		var collider: Node2D = collider_variant
		if not is_instance_valid(collider) or collider == self:
			continue
		var instance_id: int = collider.get_instance_id()
		if seen_ids.has(instance_id):
			continue
		seen_ids[instance_id] = true

		var offset: Vector2 = collider.global_position - blast_origin
		var dist: float = offset.length()
		var dir: Vector2 = offset / dist if dist > 0.001 else Vector2.RIGHT

		if collider is HazardNode:
			(collider as HazardNode).queue_chain_detonation(chain_delay)
		elif collider is DestructibleCover:
			(collider as DestructibleCover).take_damage(cover_damage, dir, false)
		elif collider is EnemyBase:
			var falloff: float = lerpf(1.0, 0.65, clampf(dist / maxf(explosion_radius, 1.0), 0.0, 1.0))
			var enemy: EnemyBase = collider
			enemy.apply_knockback(dir * knockback_impulse)
			enemy.take_damage(explosion_damage * falloff, dir, false)
		else:
			if collider.has_method(&"apply_knockback"):
				collider.call(&"apply_knockback", dir * knockback_impulse)
			if collider.has_method(&"take_damage"):
				collider.call(&"take_damage", cover_damage, dir, false)


func _play_hit_flash() -> void:
	if _visual_root == null:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_visual_root.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_flash_tween = create_tween()
	_flash_tween.tween_property(_visual_root, "modulate", Color(1.0, 0.85, 0.6, 1.0), 0.08)


func _spawn_shockwave_fx(blast_origin: Vector2) -> void:
	var fx_parent: Node = get_parent()
	if fx_parent == null:
		return

	var fx_root := Node2D.new()
	fx_root.z_index = 20
	fx_parent.add_child(fx_root)
	fx_root.global_position = blast_origin
	fx_root.global_rotation = 0.0

	var ring_points := PackedVector2Array()
	for i: int in RING_SEGMENTS:
		var angle: float = TAU * float(i) / float(RING_SEGMENTS)
		ring_points.append(Vector2.from_angle(angle) * explosion_radius)

	var fill := Polygon2D.new()
	fill.polygon = ring_points
	fill.color = Color(1.0, 0.62, 0.08, 0.34)
	fill.scale = Vector2(0.14, 0.14)
	fx_root.add_child(fill)

	var ring := Line2D.new()
	ring.closed = true
	ring.width = 7.0
	ring.default_color = Color(1.0, 0.82, 0.25, 1.0)
	ring.points = ring_points
	ring.scale = Vector2(0.14, 0.14)
	fx_root.add_child(ring)

	var core_flash := Polygon2D.new()
	core_flash.polygon = PackedVector2Array([
		Vector2(0.0, -34.0),
		Vector2(34.0, 0.0),
		Vector2(0.0, 34.0),
		Vector2(-34.0, 0.0),
	])
	core_flash.color = Color(1.0, 0.96, 0.78, 1.0)
	fx_root.add_child(core_flash)

	var tween := fx_root.create_tween()
	tween.set_parallel(true)
	tween.tween_property(fill, "scale", Vector2.ONE, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(fill, "modulate:a", 0.0, 0.30)
	tween.tween_property(ring, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(ring, "width", 1.5, 0.32)
	tween.tween_property(ring, "modulate:a", 0.0, 0.32)
	tween.tween_property(core_flash, "scale", Vector2(2.1, 2.1), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(core_flash, "modulate:a", 0.0, 0.16)
	tween.chain().tween_callback(fx_root.queue_free)
