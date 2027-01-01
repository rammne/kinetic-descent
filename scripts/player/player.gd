class_name Player
extends CharacterBody2D
## Player movement, Dash i-frames, Shove-Parry cone (#05), and Pulse Carbine /
## OverdriveSystem integration (#06).

## Emitted once per enemy per dash, as the player passes through it.
signal dashed_through(enemy: EnemyBase)

const GROUP_NAME: StringName = &"player"
const DASH_THROUGH_RADIUS: float = 38.0
const WeaponPulseCarbineScript = preload("res://scripts/combat/weapon_pulse_carbine.gd")
const OverdriveSystemScript = preload("res://scripts/combat/overdrive_system.gd")

const LAYER_WORLD: int = 1
const LAYER_ENEMIES: int = 4
const LAYER_ENEMY_PROJECTILES: int = 16
const LAYER_DESTRUCTIBLE: int = 32
const DASH_COLLISION_MASK: int = LAYER_WORLD | LAYER_DESTRUCTIBLE
const SHOVE_QUERY_MASK: int = LAYER_ENEMIES | LAYER_ENEMY_PROJECTILES | LAYER_DESTRUCTIBLE
const SHOVE_MAX_RESULTS: int = 64

const OVERDRIVE_SPEED_BONUS: Array[float] = [0.0, 0.04, 0.08, 0.12, 0.15]

const DASH_AFTERIMAGE_INTERVAL: float = 0.04
const DASH_AFTERIMAGE_LIFETIME: float = 0.18
const DASH_AFTERIMAGE_COLOR: Color = Color(0.0, 0.960784, 1.0, 0.55)

## Threats this close to the aim line (cosine) count as aimed at.
const SHOVE_AIMED_DOT: float = 0.57
const SHOVE_DISTANCE: float = 140.0
const SHOVE_STAGGER_DAMAGE: float = 5.0
const PARRY_PROJECTILE_SPEED_MULT: float = 1.8
const PARRY_PROJECTILE_DAMAGE_MULT: float = 3.0
const PARRY_AMMO_REFILL_RATIO: float = 0.25
const PARRY_OVERDRIVE_BONUS: float = 0.75

const BODY_POSE_DURATION: float = 0.24
const SHOVE_LUNGE_PIXELS: float = 11.0
const RECOIL_PIXELS: float = 4.0
const RECOIL_RECOVERY: float = 14.0

@export_group("Health")
@export var max_hp: float = 100.0
@export var armor_segment_size: float = 25.0

@export_group("Movement & Dash")
@export var base_move_speed: float = 260.0
@export var dash_distance: float = 155.0
@export var dash_duration: float = 0.16
@export var dash_iframes: float = 0.18
@export var dash_cooldown: float = 1.4

@export_group("Shove-Parry")
@export var shove_cooldown: float = 0.85
@export var parry_refund_cooldown: float = 0.25
@export var parry_window: float = 0.15
@export var shove_arc_degrees: float = 360.0
@export var shove_radius: float = 85.0

@export_group("Input Forgiveness")
@export var input_buffer_window: float = 0.1
@export var aim_assist_degrees: float = 6.0
@export var aim_assist_range: float = 620.0

var current_hp: float = 100.0
var overdrive_multiplier: float = 1.0
var is_dead: bool = false
var aim_direction: Vector2 = Vector2.RIGHT

var _invulnerable: bool = false
var _current_ammo: int = 24
var _max_ammo: int = 24

var _virtual_move_input: Vector2 = Vector2.ZERO
var _virtual_aim_active: bool = false
var _virtual_aim_direction: Vector2 = Vector2.RIGHT
var _virtual_fire_pressed: bool = false

var _base_collision_layer: int = 2
var _base_collision_mask: int = 37
var _is_dashing: bool = false
var _dash_direction: Vector2 = Vector2.RIGHT
var _dash_timer: float = 0.0
var _iframe_timer: float = 0.0
var _dash_cooldown_timer: float = 0.0
var _dash_afterimage_timer: float = 0.0
var _dash_hit_ids: Dictionary = {}

var _shove_cooldown_timer: float = 0.0
var _parry_window_timer: float = 0.0
var _active_shove_direction: Vector2 = Vector2.RIGHT
var _shove_aim: Vector2 = Vector2.RIGHT
var _parry_landed_this_shove: bool = false
var _shove_hit_ids: Dictionary = {}

var _dash_buffer_timer: float = 0.0
var _buffered_dash_direction: Vector2 = Vector2.ZERO
var _shove_buffer_timer: float = 0.0

var _shove_query_shape: CircleShape2D = CircleShape2D.new()
var _shove_query_params: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
var _lunge_timer: float = 0.0
var _lunge_strength: float = 0.0
var _recoil: float = 0.0

@onready var weapon: WeaponPulseCarbineScript = get_node_or_null("WeaponPulseCarbine") as WeaponPulseCarbineScript
@onready var overdrive_system: OverdriveSystemScript = get_node_or_null("OverdriveSystem") as OverdriveSystemScript
@onready var _muzzle: Node2D = get_node_or_null("Muzzle") as Node2D
@onready var _body_polygon: Polygon2D = get_node_or_null("BodyPolygon") as Polygon2D
@onready var _accent_polygon: Polygon2D = get_node_or_null("AccentPolygon") as Polygon2D
@onready var _shove_smear: ShoveSmear = get_node_or_null("ShoveSmear") as ShoveSmear


func _ready() -> void:
	add_to_group(GROUP_NAME)
	current_hp = max_hp
	_base_collision_layer = collision_layer
	_base_collision_mask = collision_mask

	_shove_query_shape.radius = shove_radius
	_shove_query_params.shape = _shove_query_shape
	_shove_query_params.collision_mask = SHOVE_QUERY_MASK
	_shove_query_params.collide_with_bodies = true
	_shove_query_params.collide_with_areas = true
	_shove_query_params.exclude = [get_rid()]

	if not EventBus.overdrive_changed.is_connected(_on_overdrive_changed):
		EventBus.overdrive_changed.connect(_on_overdrive_changed)
	if not EventBus.run_started.is_connected(_on_run_started):
		EventBus.run_started.connect(_on_run_started)

	if overdrive_system != null:
		overdrive_multiplier = overdrive_system.get_multiplier()

	if weapon != null:
		weapon.set_muzzle(_muzzle)
		weapon.set_aim_direction(aim_direction)
		weapon.fired.connect(_on_weapon_fired)


func _physics_process(delta: float) -> void:
	if is_dead:
		velocity = Vector2.ZERO
		if weapon != null:
			weapon.set_firing(false)
		return

	_update_timers(delta)
	_update_aim_direction()

	if weapon != null:
		weapon.set_aim_direction(aim_direction)
		weapon.set_firing(_virtual_fire_pressed or (not TouchInput.active and Input.is_action_pressed("fire")))
		if Input.is_action_just_pressed("reload"):
			weapon.request_reload()
		elif not TouchInput.active and Input.is_action_just_pressed("fire"):
			weapon.request_attack_reload()

	var move_input: Vector2 = _get_move_input()

	if Input.is_action_just_pressed("dash"):
		var dash_dir: Vector2 = move_input if move_input.length_squared() > 0.0001 else aim_direction
		perform_dash(dash_dir)

	if Input.is_action_just_pressed("shove_parry"):
		perform_shove_parry(aim_direction)

	_consume_buffered_inputs(delta)

	if _is_dashing:
		var dash_speed: float = dash_distance / maxf(dash_duration, 0.001)
		var step_time: float = minf(delta, _dash_timer)
		var speed_scale: float = step_time / maxf(delta, 0.0001)
		velocity = _dash_direction * (dash_speed * speed_scale)
		if _dash_afterimage_timer <= 0.0:
			_spawn_dash_afterimage()
			_dash_afterimage_timer = DASH_AFTERIMAGE_INTERVAL
		_dash_afterimage_timer -= step_time
		_dash_timer = maxf(_dash_timer - delta, 0.0)
	else:
		velocity = move_input * get_effective_move_speed()

	move_and_slide()

	if _is_dashing:
		_detect_dash_through()
	if _is_dashing and _dash_timer <= 0.0:
		_end_dash()

	if _parry_window_timer > 0.0:
		_evaluate_shove_parry_cone(false)
		_parry_window_timer = maxf(_parry_window_timer - delta, 0.0)

	_lunge_timer = maxf(_lunge_timer - delta, 0.0)
	_recoil = move_toward(_recoil, 0.0, RECOIL_RECOVERY * delta)
	_pose_body()


func _update_timers(delta: float) -> void:
	if _dash_cooldown_timer > 0.0:
		_dash_cooldown_timer = maxf(_dash_cooldown_timer - delta, 0.0)

	if _shove_cooldown_timer > 0.0:
		_shove_cooldown_timer = maxf(_shove_cooldown_timer - delta, 0.0)

	if _iframe_timer > 0.0:
		_iframe_timer = maxf(_iframe_timer - delta, 0.0)
	_invulnerable = _iframe_timer > 0.0


## Fires a Dash/Shove that was pressed up to `input_buffer_window` early (GDD §3).
## Runs after cooldowns tick, so the action lands on the first frame it is legal.
func _consume_buffered_inputs(delta: float) -> void:
	if _dash_buffer_timer > 0.0:
		if can_dash():
			perform_dash(_buffered_dash_direction)
		_dash_buffer_timer = maxf(_dash_buffer_timer - delta, 0.0)

	if _shove_buffer_timer > 0.0:
		if _shove_cooldown_timer <= 0.0:
			perform_shove_parry(aim_direction)
		_shove_buffer_timer = maxf(_shove_buffer_timer - delta, 0.0)


func _get_move_input() -> Vector2:
	if _virtual_move_input.length_squared() > 0.0001:
		return _virtual_move_input
	return Input.get_vector("move_left", "move_right", "move_up", "move_down")


func _update_aim_direction() -> void:
	if _virtual_aim_active:
		aim_direction = _apply_aim_assist(_virtual_aim_direction)
	elif not TouchInput.active and is_inside_tree() and get_viewport() != null:
		var to_mouse: Vector2 = get_global_mouse_position() - global_position
		if to_mouse.length_squared() > 0.0001:
			aim_direction = to_mouse.normalized()
	rotation = aim_direction.angle()


## Touch only: snaps to the enemy closest to the aim line when it is within a few degrees.
func _apply_aim_assist(raw_direction: Vector2) -> Vector2:
	if not GameSettings.aim_assist_enabled:
		return raw_direction
	var best_direction: Vector2 = raw_direction
	var best_angle: float = deg_to_rad(aim_assist_degrees)
	for enemy: EnemyBase in CombatUtils.get_enemies_in_radius(get_tree(), global_position, aim_assist_range):
		var to_enemy: Vector2 = global_position.direction_to(enemy.global_position)
		var angle: float = absf(raw_direction.angle_to(to_enemy))
		if angle <= best_angle:
			best_angle = angle
			best_direction = to_enemy
	return best_direction


func set_virtual_move_input(vec: Vector2) -> void:
	_virtual_move_input = vec.limit_length(1.0)


func set_virtual_aim_direction(dir: Vector2) -> void:
	if dir.length_squared() > 0.0001:
		_virtual_aim_active = true
		_virtual_aim_direction = dir.normalized()
		aim_direction = _virtual_aim_direction
		rotation = aim_direction.angle()
	else:
		_virtual_aim_active = false


func set_virtual_fire_pressed(pressed: bool) -> void:
	_virtual_fire_pressed = pressed
	if weapon != null:
		weapon.set_firing(pressed and not is_dead)


func request_reload() -> void:
	if is_dead or weapon == null:
		return
	weapon.request_reload()


func request_tap_reload() -> void:
	if is_dead or weapon == null:
		return
	weapon.request_tap_reload()


func get_effective_move_speed() -> float:
	var tier: int = clampi(int(floor(overdrive_multiplier)), 1, 5)
	return base_move_speed * (1.0 + OVERDRIVE_SPEED_BONUS[tier - 1])


func take_damage(amount: float, source_position: Vector2 = Vector2.ZERO) -> void:
	if is_dead or _invulnerable or amount <= 0.0:
		return
	current_hp = maxf(current_hp - amount, 0.0)
	EventBus.player_damaged.emit(amount, current_hp, max_hp, source_position)
	# OverdriveSystem listens to EventBus.player_damaged as the single source of truth.
	if overdrive_system == null:
		set_overdrive(overdrive_multiplier - 1.0)
	if current_hp <= 0.0:
		is_dead = true
		_parry_window_timer = 0.0
		_iframe_timer = 0.0
		_invulnerable = false
		if _is_dashing:
			_end_dash()
		if weapon != null:
			weapon.set_firing(false)
		velocity = Vector2.ZERO
		EventBus.player_died.emit()
		# JuiceManager has just broken the ship into pieces.
		visible = false


func perform_dash(direction: Vector2) -> void:
	if not can_dash():
		if not is_dead:
			_buffered_dash_direction = direction
			_dash_buffer_timer = input_buffer_window
		return
	_dash_buffer_timer = 0.0

	var move_input: Vector2 = _get_move_input()
	var resolved_dir: Vector2 = direction
	if resolved_dir.length_squared() <= 0.0001:
		resolved_dir = move_input if move_input.length_squared() > 0.0001 else aim_direction
	if resolved_dir.length_squared() <= 0.0001:
		resolved_dir = Vector2.RIGHT
	else:
		resolved_dir = resolved_dir.normalized()

	_base_collision_layer = collision_layer
	_base_collision_mask = collision_mask
	collision_layer = 0
	collision_mask = _base_collision_mask & DASH_COLLISION_MASK

	_is_dashing = true
	_dash_direction = resolved_dir
	_dash_timer = maxf(dash_duration, 0.001)
	_iframe_timer = maxf(_iframe_timer, dash_iframes)
	_invulnerable = _iframe_timer > 0.0
	_dash_cooldown_timer = dash_cooldown
	_dash_afterimage_timer = 0.0
	_dash_hit_ids.clear()

	EventBus.dash_triggered.emit(global_position, _dash_direction)


func _detect_dash_through() -> void:
	for enemy: EnemyBase in CombatUtils.get_enemies_in_radius(get_tree(), global_position, DASH_THROUGH_RADIUS):
		var id: int = enemy.get_instance_id()
		if not _dash_hit_ids.has(id):
			_dash_hit_ids[id] = true
			dashed_through.emit(enemy)


func _end_dash() -> void:
	_is_dashing = false
	collision_layer = _base_collision_layer
	collision_mask = _base_collision_mask


func _spawn_dash_afterimage() -> void:
	var parent: Node = get_parent()
	if parent == null:
		return

	var ghost := Polygon2D.new()
	if _body_polygon != null and _body_polygon.polygon.size() >= 3:
		ghost.polygon = _body_polygon.polygon
	else:
		ghost.polygon = PackedVector2Array([
			Vector2(16, 0),
			Vector2(-12, -12),
			Vector2(-6, 0),
			Vector2(-12, 12),
		])
	ghost.color = DASH_AFTERIMAGE_COLOR
	parent.add_child(ghost)
	ghost.global_position = global_position
	ghost.global_rotation = global_rotation
	ghost.z_index = z_index - 1

	var tween: Tween = ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, DASH_AFTERIMAGE_LIFETIME)
	tween.tween_callback(ghost.queue_free)


func reset_dash_cooldown() -> void:
	_dash_cooldown_timer = 0.0


func can_dash() -> bool:
	return not is_dead and not _is_dashing and _dash_cooldown_timer <= 0.0


func is_dashing() -> bool:
	return _is_dashing


func get_dash_cooldown_remaining() -> float:
	return _dash_cooldown_timer


func perform_shove_parry(direction: Vector2) -> void:
	if is_dead:
		return
	if _shove_cooldown_timer > 0.0:
		_shove_buffer_timer = input_buffer_window
		return
	_shove_buffer_timer = 0.0

	var resolved_dir: Vector2 = direction
	if resolved_dir.length_squared() <= 0.0001:
		resolved_dir = aim_direction
	if resolved_dir.length_squared() <= 0.0001:
		resolved_dir = Vector2.RIGHT
	else:
		resolved_dir = resolved_dir.normalized()

	_active_shove_direction = _pick_shove_direction(resolved_dir)
	_shove_aim = resolved_dir
	_shove_cooldown_timer = shove_cooldown
	_parry_window_timer = parry_window
	_parry_landed_this_shove = false
	_shove_hit_ids.clear()

	EventBus.shove_triggered.emit(global_position, _active_shove_direction)
	_play_shove_visuals(false)
	_evaluate_shove_parry_cone(true)


## The shove reaches all around the ship. This only decides which way the swing leans: along
## the aim when something is there, otherwise toward the nearest threat.
func _pick_shove_direction(aim: Vector2) -> Vector2:
	var nearest: Vector2 = Vector2.ZERO
	for enemy: EnemyBase in CombatUtils.get_enemies_in_radius(get_tree(), global_position, shove_radius):
		var offset: Vector2 = enemy.global_position - global_position
		if offset.normalized().dot(aim) >= SHOVE_AIMED_DOT:
			return aim
		if nearest == Vector2.ZERO or offset.length_squared() < nearest.length_squared():
			nearest = offset
	return aim if nearest == Vector2.ZERO else nearest.normalized()


## Parried things fly where the player aims, or straight back if they came from elsewhere.
func _get_parry_direction(push_dir: Vector2) -> Vector2:
	return _shove_aim if push_dir.dot(_shove_aim) >= SHOVE_AIMED_DOT else push_dir


func _evaluate_shove_parry_cone(allow_normal_shove: bool) -> void:
	if not is_inside_tree():
		return
	var world_2d: World2D = get_world_2d()
	if world_2d == null:
		return

	_shove_query_shape.radius = shove_radius
	_shove_query_params.transform = Transform2D(0.0, global_position)
	_shove_query_params.collision_mask = SHOVE_QUERY_MASK
	_shove_query_params.exclude = [get_rid()]

	var results: Array[Dictionary] = world_2d.direct_space_state.intersect_shape(
		_shove_query_params,
		SHOVE_MAX_RESULTS
	)
	if results.is_empty():
		return

	var half_angle_rad: float = deg_to_rad(shove_arc_degrees * 0.5)
	var cos_half_angle: float = cos(half_angle_rad)

	var candidates: Array[Dictionary] = []
	for result in results:
		var target: Node = result.get("collider") as Node
		if target == null or target == self or not is_instance_valid(target):
			continue
		if not (target is Node2D):
			continue

		var target_id: int = target.get_instance_id()
		if _shove_hit_ids.has(target_id):
			continue

		var target_node := target as Node2D
		var to_target: Vector2 = target_node.global_position - global_position
		var push_dir: Vector2 = _active_shove_direction
		if to_target.length_squared() > 0.0001:
			push_dir = to_target.normalized()
			if shove_arc_degrees < 360.0 and _active_shove_direction.dot(push_dir) < cos_half_angle:
				continue

		candidates.append({
			"target": target,
			"id": target_id,
			"push_dir": push_dir,
		})

	if candidates.is_empty():
		return

	# Pass 1: Parryable melee enemies and enemy projectiles always take priority
	# before any normal shove (e.g. HazardNode.on_shoved -> synchronous detonate()).
	if _parry_window_timer > 0.0:
		for candidate in candidates:
			var target: Node = candidate["target"] as Node
			if not is_instance_valid(target):
				continue
			var target_id: int = candidate["id"] as int
			if _shove_hit_ids.has(target_id):
				continue

			var parry_dir: Vector2 = _get_parry_direction(candidate["push_dir"] as Vector2)
			if target.has_method("is_parryable") and target.is_parryable():
				_shove_hit_ids[target_id] = true
				if target.has_method("on_parried"):
					target.on_parried(parry_dir)
				if not _parry_landed_this_shove:
					_parry_landed_this_shove = true
					notify_parry_landed(target, parry_dir)
				continue

			if target is Projectile and target.is_parryable and target.faction == Projectile.OwnerFaction.ENEMY:
				_shove_hit_ids[target_id] = true
				target.reflect(
					parry_dir,
					PARRY_PROJECTILE_SPEED_MULT,
					PARRY_PROJECTILE_DAMAGE_MULT
				)
				if not _parry_landed_this_shove:
					_parry_landed_this_shove = true
					notify_parry_landed(target, parry_dir)

	# Pass 2: Normal shove on trigger frame for remaining non-parryable targets.
	if not allow_normal_shove:
		return

	var shoved: Array[EnemyBase] = []
	# Launch speed that decelerates to a stop after exactly SHOVE_DISTANCE.
	var shove_speed: float = sqrt(2.0 * EnemyBase.KNOCKBACK_DECEL * SHOVE_DISTANCE)
	for candidate in candidates:
		var target: Node = candidate["target"] as Node
		if not is_instance_valid(target):
			continue
		var target_id: int = candidate["id"] as int
		if _shove_hit_ids.has(target_id):
			continue
		var push_dir: Vector2 = candidate["push_dir"] as Vector2

		if target is EnemyBase:
			if target.is_dead:
				continue
			_shove_hit_ids[target_id] = true
			target.apply_knockback(push_dir * shove_speed, SHOVE_STAGGER_DAMAGE)
			shoved.append(target)
		elif target.has_method("on_shoved"):
			_shove_hit_ids[target_id] = true
			target.on_shoved(push_dir)
		elif target.is_in_group(&"destructible") and target.has_method("take_damage"):
			_shove_hit_ids[target_id] = true
			target.take_damage(SHOVE_STAGGER_DAMAGE, push_dir, false)

	if not shoved.is_empty():
		JuiceManager.trigger_shove_impact(global_position, _active_shove_direction, shoved)


func notify_parry_landed(parried_target: Node, direction: Vector2) -> void:
	var dir: Vector2 = direction.normalized() if direction.length_squared() > 0.0001 else _active_shove_direction
	EventBus.parry_landed.emit(global_position, dir, parried_target)
	reset_dash_cooldown()
	_shove_cooldown_timer = minf(_shove_cooldown_timer, parry_refund_cooldown)
	if weapon != null:
		weapon.refill_ammo_ratio(PARRY_AMMO_REFILL_RATIO)
	else:
		_current_ammo = mini(_current_ammo + ceili(float(_max_ammo) * PARRY_AMMO_REFILL_RATIO), _max_ammo)
		EventBus.ammo_changed.emit(_current_ammo, _max_ammo, false)
	if overdrive_system == null:
		set_overdrive(overdrive_multiplier + PARRY_OVERDRIVE_BONUS)
	_active_shove_direction = dir
	_play_shove_visuals(true)


func get_shove_cooldown_remaining() -> float:
	return _shove_cooldown_timer


func is_parry_window_active() -> bool:
	return _parry_window_timer > 0.0


func _play_shove_visuals(is_parry: bool) -> void:
	_lunge_strength = 1.5 if is_parry else 1.0
	_lunge_timer = BODY_POSE_DURATION
	_pose_body()
	if _shove_smear != null:
		_shove_smear.play(_active_shove_direction, shove_radius, shove_arc_degrees, is_parry)


func _on_weapon_fired() -> void:
	_recoil = 1.0


## Throws the ship's visual into a shove and kicks it back on each shot. The body never moves.
func _pose_body() -> void:
	var t: float = 1.0 - _lunge_timer / BODY_POSE_DURATION
	var lunge: float = _lunge_strength * cos(t * PI * 1.5) * (1.0 - t)
	var offset: Vector2 = Vector2(SHOVE_LUNGE_PIXELS * lunge, 0.0).rotated(_active_shove_direction.angle() - rotation)
	offset.x -= RECOIL_PIXELS * _recoil
	var stretch := Vector2(1.0 + 0.4 * lunge - 0.12 * _recoil, 1.0 - 0.25 * lunge + 0.1 * _recoil)
	for part: Polygon2D in [_body_polygon, _accent_polygon]:
		if part != null:
			part.position = offset
			part.scale = stretch


func trigger_active_reload(result: StringName) -> void:
	EventBus.active_reload_triggered.emit(result)
	if result == &"hit" and overdrive_system == null:
		set_overdrive(overdrive_multiplier + 0.50)


func set_overdrive(new_multiplier: float) -> void:
	if overdrive_system != null:
		overdrive_system.set_multiplier(new_multiplier)
		overdrive_multiplier = overdrive_system.get_multiplier()
		return
	var clamped: float = clampf(new_multiplier, 1.0, 5.0)
	overdrive_multiplier = clamped
	RunState.overdrive_multiplier = clamped
	var tier: int = clampi(int(floor(clamped)), 1, 5)
	EventBus.overdrive_changed.emit(overdrive_multiplier, tier)


## Instant restart: the same Player instance is reused for the next run.
func _on_run_started(_run_seed: int, _is_daily: bool) -> void:
	if _is_dashing:
		_end_dash()
	current_hp = max_hp
	is_dead = false
	visible = true
	velocity = Vector2.ZERO
	_dash_cooldown_timer = 0.0
	_shove_cooldown_timer = 0.0
	_dash_buffer_timer = 0.0
	_shove_buffer_timer = 0.0
	_parry_window_timer = 0.0
	_iframe_timer = 0.0
	_invulnerable = false


func _on_overdrive_changed(multiplier: float, _tier: int) -> void:
	overdrive_multiplier = multiplier


func get_hp_ratio() -> float:
	return clampf(current_hp / maxf(max_hp, 1.0), 0.0, 1.0)


func get_ammo_ratio() -> float:
	if weapon != null:
		return weapon.get_ammo_ratio()
	return clampf(float(_current_ammo) / float(maxi(_max_ammo, 1)), 0.0, 1.0)


func is_invulnerable() -> bool:
	return _invulnerable
