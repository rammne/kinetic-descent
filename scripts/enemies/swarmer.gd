class_name Swarmer
extends EnemyBase

const FLANK_RANGE: float = 300.0
const CONTACT_RADIUS: float = 28.0

@export var contact_damage: float = 5.0
@export var attack_cooldown_duration: float = 0.8

var flank_offset_deg: float = 0.0
var _attack_cooldown: float = 0.0

@onready var _visual: Polygon2D = get_node_or_null("Visual") as Polygon2D


func _ready() -> void:
	super._ready()
	flank_offset_deg = RunState.floor_rng.randf_range(-60.0, 60.0)


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	_try_contact_attack()
	_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
	super._physics_process(delta)


func _compute_move_velocity(delta: float) -> Vector2:
	var player := _get_player()
	if player == null:
		return Vector2.ZERO
	var dir: Vector2 = _steer_toward(player.global_position, delta)
	if _sees_target:
		var dist: float = global_position.distance_to(player.global_position)
		var factor: float = clampf(dist / FLANK_RANGE, 0.0, 1.0)
		dir = dir.rotated(deg_to_rad(flank_offset_deg) * factor)
	if _visual != null and dir.length_squared() > 0.0001:
		_visual.rotation = dir.angle()
	return dir * move_speed


func _try_contact_attack() -> void:
	if not can_deal_damage() or _attack_cooldown > 0.0:
		return
	var player := _get_player()
	if player == null:
		return
	if global_position.distance_to(player.global_position) > CONTACT_RADIUS:
		return
	player.take_damage(contact_damage * damage_multiplier, global_position)
	_attack_cooldown = attack_cooldown_duration
