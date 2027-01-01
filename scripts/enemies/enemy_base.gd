class_name EnemyBase
extends CharacterBody2D
## Base enemy contract (Slice 0 #03).
## Subclassed by Swarmer & Pouncer (#07) and Spitter & Bulwark (#11).

const GROUP_NAME: StringName = &"enemies"
const KNOCKBACK_DECEL: float = 1300.0

@export_group("Identity")
@export var archetype: StringName = &"swarmer"
@export var is_special: bool = false
@export var base_points: int = 10

@export_group("Baseline Stats (Floor 1)")
@export var base_hp: float = 28.0
@export var move_speed: float = 185.0
@export var spawn_grace_duration: float = 0.8

var max_hp: float = 28.0
var current_hp: float = 28.0
var is_dead: bool = false
var parryable_window_active: bool = false
var stun_timer: float = 0.0
var shoved_timer: float = 0.0
var blink_mark_timer: float = 0.0
var spawn_grace_timer: float = 0.8
var _knockback_velocity: Vector2 = Vector2.ZERO


func _ready() -> void:
	add_to_group(GROUP_NAME)
	max_hp = base_hp
	current_hp = max_hp
	spawn_grace_timer = spawn_grace_duration

func _get_player() -> Player:
	return get_tree().get_first_node_in_group(&"player") as Player


func apply_floor_scaling(hp_multiplier: float) -> void:
	max_hp = base_hp * maxf(hp_multiplier, 1.0)
	current_hp = max_hp


func take_damage(amount: float, _hit_direction: Vector2 = Vector2.ZERO, _is_crit: bool = false) -> void:
	if is_dead or amount <= 0.0:
		return
	current_hp = maxf(current_hp - amount, 0.0)
	if current_hp <= 0.0:
		die()


## Damage multiplier for a directional hit: 0.0 = deflected by armor, >1.0 = weakpoint crit.
func get_hit_multiplier(_hit_direction: Vector2) -> float:
	return 1.0


func apply_knockback(impulse: Vector2, stagger_damage: float = 0.0) -> void:
	if is_dead:
		return
	_knockback_velocity = impulse
	shoved_timer = 0.6
	if stagger_damage > 0.0:
		take_damage(stagger_damage, impulse.normalized(), false)


func on_parried(parry_direction: Vector2) -> void:
	if is_dead:
		return
	parryable_window_active = false
	stun_timer = 1.5
	_knockback_velocity = parry_direction.normalized() * 520.0


func is_parryable() -> bool:
	return parryable_window_active and not is_dead


func can_deal_damage() -> bool:
	return not is_dead and spawn_grace_timer <= 0.0 and stun_timer <= 0.0


func die() -> void:
	if is_dead:
		return
	is_dead = true
	EventBus.enemy_died.emit(self, archetype, global_position, base_points)
	queue_free()

func _compute_move_velocity(_delta: float) -> Vector2:
	return Vector2.ZERO

func _physics_process(delta: float) -> void:
	if is_dead:
		return
	spawn_grace_timer = maxf(spawn_grace_timer - delta, 0.0)
	stun_timer = maxf(stun_timer - delta, 0.0)
	shoved_timer = maxf(shoved_timer - delta, 0.0)
	blink_mark_timer = maxf(blink_mark_timer - delta, 0.0)
	_knockback_velocity = _knockback_velocity.move_toward(Vector2.ZERO, KNOCKBACK_DECEL * delta)
	var steer: Vector2 = Vector2.ZERO
	if stun_timer <= 0.0 and shoved_timer <= 0.0:
		steer = _compute_move_velocity(delta)
	velocity = steer + _knockback_velocity
	move_and_slide()
