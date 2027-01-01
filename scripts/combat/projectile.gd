class_name Projectile
extends Area2D
## Base projectile contract shared by Pulse Carbine (#06), Spitter orbs (#11), and Parry reflection (#10).

signal hit_target(target: Node, hit_position: Vector2, dealt_damage: float)

enum OwnerFaction {
	PLAYER,
	ENEMY,
}

const LAYER_PLAYER_PROJECTILES: int = 8
const LAYER_ENEMY_PROJECTILES: int = 16
const MASK_PLAYER_HIT: int = 37 # world (1) + enemies (4) + destructible (32)
const MASK_ENEMY_HIT: int = 35 # world (1) + player (2) + destructible (32)

const MAX_TRAIL_POINTS_NORMAL: int = 5
const MAX_TRAIL_POINTS_OVERCHARGED: int = 8

const GROUP_NAME: StringName = &"projectiles"
const REFLECTED_BLAST_RADIUS: float = 95.0
const REFLECTED_BLAST_DAMAGE_RATIO: float = 0.6
const REFLECTED_BLAST_KNOCKBACK: float = 320.0
const REFLECTED_LIFETIME: float = 2.0

const COLOR_PLAYER_NORMAL: Color = Color(0.88, 0.98, 1.0, 1.0)
const COLOR_PLAYER_NORMAL_TRAIL: Color = Color(0.55, 0.92, 1.0, 0.45)
const COLOR_OVERCHARGED: Color = Color(0.0, 0.960784, 1.0, 1.0) # #00F5FF
const COLOR_OVERCHARGED_TRAIL: Color = Color(0.0, 0.960784, 1.0, 0.85)
const COLOR_REFLECTED: Color = Color(1.0, 1.0, 1.0, 1.0)
const COLOR_REFLECTED_TRAIL: Color = Color(0.25, 0.98, 1.0, 0.95)
const COLOR_ENEMY: Color = Color(0.486275, 0.988235, 0.0, 1.0) # #7CFC00
const COLOR_ENEMY_TRAIL: Color = Color(0.486275, 0.988235, 0.0, 0.55)

@export var faction: OwnerFaction = OwnerFaction.PLAYER
@export var speed: float = 950.0
@export var damage: float = 18.0
@export var pierce_remaining: int = 0
@export var lifetime: float = 2.0
@export var is_overcharged: bool = false
@export var is_parryable: bool = false

var direction: Vector2 = Vector2.RIGHT
var is_reflected: bool = false

var _hit_ids: Dictionary = {}
var _destroyed: bool = false
var _trail_points: PackedVector2Array = PackedVector2Array()
var _max_trail_points: int = MAX_TRAIL_POINTS_NORMAL
var _trail_curve: Curve = null

@onready var _visual: Polygon2D = get_node_or_null("Visual") as Polygon2D
@onready var _tracer: Line2D = get_node_or_null("Tracer") as Line2D


func _ready() -> void:
	add_to_group(GROUP_NAME)
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)
	_apply_collision_profile()
	_configure_tracer()
	_apply_visuals()


func _physics_process(delta: float) -> void:
	if _destroyed:
		return

	if _trail_points.is_empty():
		_append_trail_point(global_position)

	global_position += direction * speed * delta
	_append_trail_point(global_position)

	lifetime -= delta
	if lifetime <= 0.0:
		_destroy(false, false)


func initialize(
	spawn_direction: Vector2,
	new_faction: OwnerFaction = OwnerFaction.PLAYER,
	new_speed: float = 950.0,
	new_damage: float = 18.0,
	new_pierce: int = 0,
	overcharged: bool = false,
	parryable: bool = false
) -> void:
	direction = spawn_direction.normalized() if spawn_direction.length_squared() > 0.0001 else Vector2.RIGHT
	rotation = direction.angle()
	faction = new_faction
	speed = new_speed
	damage = new_damage
	pierce_remaining = new_pierce
	is_overcharged = overcharged
	is_parryable = parryable
	is_reflected = false
	_hit_ids.clear()
	_destroyed = false
	_clear_trail()
	if is_inside_tree():
		visible = true
		set_physics_process(true)
	_apply_collision_profile()
	_configure_tracer()
	_apply_visuals()


func reflect(new_direction: Vector2, speed_mult: float = 1.8, damage_mult: float = 3.0) -> void:
	faction = OwnerFaction.PLAYER
	direction = new_direction.normalized() if new_direction.length_squared() > 0.0001 else Vector2.RIGHT
	rotation = direction.angle()
	speed *= speed_mult
	damage *= damage_mult
	is_parryable = false
	is_reflected = true
	lifetime = REFLECTED_LIFETIME
	_hit_ids.clear()
	_clear_trail()
	_apply_collision_profile()
	_configure_tracer()
	_apply_visuals()


func _apply_collision_profile() -> void:
	if faction == OwnerFaction.PLAYER:
		collision_layer = LAYER_PLAYER_PROJECTILES
		collision_mask = MASK_PLAYER_HIT
	else:
		collision_layer = LAYER_ENEMY_PROJECTILES
		collision_mask = MASK_ENEMY_HIT


func _on_body_entered(body: Node2D) -> void:
	_handle_hit(body)


func _on_area_entered(area: Area2D) -> void:
	_handle_hit(area)


func _handle_hit(target: Node) -> void:
	if _destroyed or target == null or not is_instance_valid(target) or target == self:
		return
	if target.is_queued_for_deletion():
		return

	if _is_world_wall(target):
		_destroy(true, true)
		return

	if faction == OwnerFaction.PLAYER:
		_handle_player_projectile_hit(target)
	else:
		_handle_enemy_projectile_hit(target)


func _is_world_wall(target: Node) -> bool:
	if not (target is PhysicsBody2D):
		return false
	var body: PhysicsBody2D = target as PhysicsBody2D
	if (body.collision_layer & 1) == 0:
		return false
	if body is EnemyBase or body is Player:
		return false
	if body.is_in_group(&"player") or body.is_in_group(&"destructible"):
		return false
	return true


func _handle_player_projectile_hit(target: Node) -> void:
	if target is EnemyBase:
		var enemy: EnemyBase = target as EnemyBase
		if enemy.is_dead:
			return
		var target_id: int = enemy.get_instance_id()
		if _hit_ids.has(target_id):
			return
		_hit_ids[target_id] = true

		var hit_pos: Vector2 = global_position
		var multiplier: float = enemy.get_hit_multiplier(direction)
		if enemy.consume_blink_mark():
			# A marked target always takes the crit, even through frontal armor.
			multiplier = maxf(multiplier, EnemyBase.BLINK_CRIT_MULTIPLIER)
			JuiceManager.trigger_hitstop(30.0)
		if multiplier <= 0.0 and not is_reflected:
			_deflect_off_armor(hit_pos)
			return

		var dealt: float = damage * maxf(multiplier, 1.0 if is_reflected else 0.0)
		enemy.take_damage(dealt, direction, multiplier > 1.0)
		var flash_target: Node = enemy if is_instance_valid(enemy) and not enemy.is_dead else null
		JuiceManager.trigger_bullet_hit(hit_pos, direction, flash_target)

		var tree: SceneTree = get_tree()
		if tree != null:
			tree.call_group(&"overdrive_system", &"notify_damage_dealt")

		hit_target.emit(enemy, hit_pos, dealt)
		_spawn_impact_sparks()
		# Reflected shots plow through Swarmers and detonate on anything tougher.
		if is_reflected and not enemy.is_special:
			return
		_consume_pierce_or_destroy()
		return

	if target is Player or target.is_in_group(&"player"):
		return

	if target.is_in_group(&"destructible") or target.has_method(&"take_damage"):
		var target_id: int = target.get_instance_id()
		if _hit_ids.has(target_id):
			return
		_hit_ids[target_id] = true

		if target.has_method(&"take_damage"):
			target.call(&"take_damage", damage, direction, false)
		JuiceManager.trigger_bullet_hit(global_position, direction, null)

		_spawn_impact_sparks()
		_consume_pierce_or_destroy()


func _handle_enemy_projectile_hit(target: Node) -> void:
	if target.is_in_group(&"player") or target is Player:
		if target.has_method(&"is_invulnerable") and bool(target.call(&"is_invulnerable")):
			return
		var target_id: int = target.get_instance_id()
		if _hit_ids.has(target_id):
			return
		_hit_ids[target_id] = true

		if target.has_method(&"take_damage"):
			target.call(&"take_damage", damage, global_position)
		_destroy(true, true)
		return

	if target.is_in_group(&"destructible"):
		var target_id: int = target.get_instance_id()
		if _hit_ids.has(target_id):
			return
		_hit_ids[target_id] = true

		if target.has_method(&"take_damage"):
			target.call(&"take_damage", damage, direction, false)
		_destroy(true, true)


func _deflect_off_armor(hit_pos: Vector2) -> void:
	JuiceManager.trigger_armor_deflect(hit_pos, direction)
	_destroy(false, true)


func _consume_pierce_or_destroy() -> void:
	if _destroyed:
		return
	if pierce_remaining > 0:
		pierce_remaining -= 1
	else:
		_destroy(false, true)


func _destroy(spawn_sparks: bool, fade_tracer: bool) -> void:
	if _destroyed:
		return
	_destroyed = true

	_on_impact()
	if spawn_sparks:
		_spawn_impact_sparks()
	if fade_tracer:
		_spawn_tracer_fade()

	_clear_trail()
	collision_layer = 0
	collision_mask = 0
	set_deferred(&"monitoring", false)
	set_deferred(&"monitorable", false)
	visible = false
	set_physics_process(false)
	queue_free()


## Called once when the projectile ends, for any reason. Subclasses extend this.
func _on_impact() -> void:
	if not is_reflected or not is_inside_tree():
		return
	CombatUtils.explode(
		get_tree(),
		global_position,
		REFLECTED_BLAST_RADIUS,
		damage * REFLECTED_BLAST_DAMAGE_RATIO,
		REFLECTED_BLAST_KNOCKBACK
	)
	JuiceManager.trigger_blast(global_position, REFLECTED_BLAST_RADIUS, COLOR_REFLECTED_TRAIL)


func _get_bolt_color() -> Color:
	if is_reflected:
		return COLOR_REFLECTED
	if faction == OwnerFaction.ENEMY:
		return COLOR_ENEMY
	if is_overcharged:
		return COLOR_OVERCHARGED
	return COLOR_PLAYER_NORMAL


func _get_trail_color() -> Color:
	if is_reflected:
		return COLOR_REFLECTED_TRAIL
	if faction == OwnerFaction.ENEMY:
		return COLOR_ENEMY_TRAIL
	if is_overcharged:
		return COLOR_OVERCHARGED_TRAIL
	return COLOR_PLAYER_NORMAL_TRAIL


func _apply_visuals() -> void:
	if _visual == null:
		return
	_visual.color = _get_bolt_color()
	if is_reflected:
		_visual.scale = Vector2(1.45, 1.35)
	elif faction == OwnerFaction.ENEMY:
		_visual.scale = Vector2(1.15, 1.15)
	elif is_overcharged:
		_visual.scale = Vector2(1.3, 1.25)
	else:
		_visual.scale = Vector2.ONE


func _configure_tracer() -> void:
	if is_reflected:
		_max_trail_points = MAX_TRAIL_POINTS_OVERCHARGED
	elif is_overcharged and faction == OwnerFaction.PLAYER:
		_max_trail_points = MAX_TRAIL_POINTS_OVERCHARGED
	else:
		_max_trail_points = MAX_TRAIL_POINTS_NORMAL

	if _tracer == null:
		return

	_tracer.top_level = true
	_tracer.global_position = Vector2.ZERO
	_tracer.global_rotation = 0.0
	_tracer.joint_mode = Line2D.LINE_JOINT_ROUND
	_tracer.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_tracer.end_cap_mode = Line2D.LINE_CAP_ROUND

	if is_reflected:
		_tracer.width = 4.5
	elif faction == OwnerFaction.ENEMY:
		_tracer.width = 2.5
	elif is_overcharged:
		_tracer.width = 4.0
	else:
		_tracer.width = 2.0

	var trail_color: Color = _get_trail_color()
	var grad := Gradient.new()
	grad.set_color(0, Color(trail_color.r, trail_color.g, trail_color.b, 0.0))
	grad.set_color(1, trail_color)
	_tracer.gradient = grad

	if _trail_curve == null:
		_trail_curve = Curve.new()
		_trail_curve.add_point(Vector2(0.0, 0.1))
		_trail_curve.add_point(Vector2(1.0, 1.0))
	_tracer.width_curve = _trail_curve


func _clear_trail() -> void:
	_trail_points.clear()
	if _tracer != null:
		_tracer.clear_points()


func _append_trail_point(world_pos: Vector2) -> void:
	_trail_points.append(world_pos)
	while _trail_points.size() > _max_trail_points:
		_trail_points.remove_at(0)
	if _tracer != null:
		_tracer.points = _trail_points


func _spawn_tracer_fade() -> void:
	if _tracer == null or _trail_points.size() < 2 or not is_inside_tree():
		return
	var fx_parent: Node = get_parent()
	if fx_parent == null:
		return

	var trail_fx := Line2D.new()
	trail_fx.top_level = true
	trail_fx.z_index = _tracer.z_index
	trail_fx.width = _tracer.width
	trail_fx.joint_mode = Line2D.LINE_JOINT_ROUND
	trail_fx.begin_cap_mode = Line2D.LINE_CAP_ROUND
	trail_fx.end_cap_mode = Line2D.LINE_CAP_ROUND
	trail_fx.gradient = _tracer.gradient
	trail_fx.width_curve = _tracer.width_curve
	trail_fx.points = _trail_points
	fx_parent.add_child(trail_fx)

	var tween: Tween = trail_fx.create_tween()
	tween.set_parallel(true)
	tween.tween_property(trail_fx, "modulate:a", 0.0, 0.10)
	tween.tween_property(trail_fx, "width", 0.0, 0.10)
	tween.chain().tween_callback(trail_fx.queue_free)


func _spawn_impact_sparks() -> void:
	if not is_inside_tree():
		return
	var fx_parent: Node = get_parent()
	if fx_parent == null:
		return

	var back_dir: Vector2 = -direction.normalized() if direction.length_squared() > 0.0001 else Vector2.LEFT
	var base_angle: float = back_dir.angle()
	var is_boosted: bool = is_overcharged or is_reflected
	var spark_count: int = 5 if is_boosted else 3
	var spark_color: Color = _get_bolt_color()
	var origin: Vector2 = global_position

	for i: int in spark_count:
		var spread_offset: float = (float(i) - float(spark_count - 1) * 0.5) * 0.42
		var spark_angle: float = base_angle + spread_offset
		var spark_dir: Vector2 = Vector2.from_angle(spark_angle)
		var spark_len: float = 5.0 if is_boosted else 3.5
		var spark_dist: float = (20.0 if is_boosted else 14.0) + float((i * 7) % 10)

		var spark := Polygon2D.new()
		spark.polygon = PackedVector2Array([
			Vector2(spark_len, 0.0),
			Vector2(-spark_len * 0.6, -spark_len * 0.38),
			Vector2(-spark_len * 0.6, spark_len * 0.38),
		])
		spark.color = spark_color
		fx_parent.add_child(spark)
		spark.global_position = origin
		spark.global_rotation = spark_angle

		var duration: float = 0.12 + float(i % 2) * 0.04
		var target_pos: Vector2 = origin + spark_dir * spark_dist
		var tween: Tween = spark.create_tween()
		tween.set_parallel(true)
		tween.tween_property(spark, "global_position", target_pos, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(spark, "scale", Vector2(0.2, 0.2), duration)
		tween.tween_property(spark, "modulate:a", 0.0, duration)
		tween.chain().tween_callback(spark.queue_free)
