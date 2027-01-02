class_name Swarmer
extends EnemyBase

const FLANK_RANGE: float = 300.0
const CONTACT_RADIUS: float = 28.0
const PANIC_SPEED: float = 1.3
## On fire, a Swarmer runs faster but can't keep a straight line.
const FLAIL_SPEED: float = 1.2
const FLAIL_ANGLE: float = deg_to_rad(65.0)
const FLAIL_RATE: float = 11.0

@export var contact_damage: float = 7.0
@export var attack_cooldown_duration: float = 0.8

var flank_offset_deg: float = 0.0
## Running from the player after a rout.
var panic_timer: float = 0.0
var _attack_cooldown: float = 0.0

@onready var _visual: Polygon2D = get_node_or_null("Visual") as Polygon2D


func _ready() -> void:
	super._ready()
	flank_offset_deg = RunState.floor_rng.randf_range(-60.0, 60.0)


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	panic_timer = maxf(panic_timer - delta, 0.0)
	_try_contact_attack()
	_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
	super._physics_process(delta)


func _compute_move_velocity(delta: float) -> Vector2:
	var player := _get_player()
	if player == null:
		return Vector2.ZERO
	if panic_timer > 0.0:
		# Each one bolts at its own angle, so the crowd bursts apart instead of filing away.
		var away: Vector2 = player.global_position.direction_to(global_position).rotated(deg_to_rad(flank_offset_deg * 0.5))
		if _visual != null:
			_visual.rotation = away.angle()
		return away * move_speed * PANIC_SPEED
	var dir: Vector2 = _steer_toward(player.global_position, delta)
	if _sees_target:
		var dist: float = global_position.distance_to(player.global_position)
		var factor: float = clampf(dist / FLANK_RANGE, 0.0, 1.0)
		dir = dir.rotated(deg_to_rad(flank_offset_deg) * factor)
	var speed: float = move_speed
	if burn_timer > 0.0:
		dir = dir.rotated(sin(burn_timer * FLAIL_RATE + flank_offset_deg) * FLAIL_ANGLE)
		speed *= FLAIL_SPEED
	if _visual != null and dir.length_squared() > 0.0001:
		_visual.rotation = dir.angle()
	return dir * speed


func panic(duration: float) -> void:
	panic_timer = maxf(panic_timer, duration)


func _on_shot(direction: Vector2, side: float) -> void:
	if side != 0.0:
		topple(direction * 260.0, 0.45, side)
	elif stun_timer <= 0.0:
		_knockback_velocity = direction * 200.0
		knocked_timer = maxf(knocked_timer, 0.14)


func _try_contact_attack() -> void:
	if not can_deal_damage() or panic_timer > 0.0 or _attack_cooldown > 0.0:
		return
	var player := _get_player()
	if player == null:
		return
	if global_position.distance_to(player.global_position) > CONTACT_RADIUS:
		return
	player.take_damage(contact_damage * damage_multiplier, global_position)
	_attack_cooldown = attack_cooldown_duration
