class_name Player
extends CharacterBody2D
## Player, Weapon & Overdrive contract stub (Slice 0 #02).
## Full movement, Dash i-frames, and Shove-Parry land in #05; Pulse Carbine & Overdrive in #06.

const GROUP_NAME: StringName = &"player"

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
@export var shove_arc_degrees: float = 110.0
@export var shove_radius: float = 85.0

var current_hp: float = 100.0
var overdrive_multiplier: float = 1.0
var is_dead: bool = false
var _invulnerable: bool = false
var _current_ammo: int = 24
var _max_ammo: int = 24


func _ready() -> void:
	add_to_group(GROUP_NAME)
	current_hp = max_hp


func take_damage(amount: float, source_position: Vector2 = Vector2.ZERO) -> void:
	if is_dead or _invulnerable or amount <= 0.0:
		return
	current_hp = maxf(current_hp - amount, 0.0)
	EventBus.player_damaged.emit(amount, current_hp, max_hp, source_position)
	# Taking damage drops 1 full Overdrive tier (-1.0x).
	set_overdrive(overdrive_multiplier - 1.0)
	if current_hp <= 0.0:
		is_dead = true
		EventBus.player_died.emit()


func perform_dash(direction: Vector2) -> void:
	EventBus.dash_triggered.emit(global_position, direction.normalized())


func perform_shove_parry(direction: Vector2) -> void:
	EventBus.shove_triggered.emit(global_position, direction.normalized())


func notify_parry_landed(parried_target: Node, direction: Vector2) -> void:
	EventBus.parry_landed.emit(global_position, direction.normalized(), parried_target)
	set_overdrive(overdrive_multiplier + 0.75)


func trigger_active_reload(result: StringName) -> void:
	EventBus.active_reload_triggered.emit(result)
	if result == &"hit":
		set_overdrive(overdrive_multiplier + 0.50)


func set_overdrive(new_multiplier: float) -> void:
	var clamped: float = clampf(new_multiplier, 1.0, 5.0)
	overdrive_multiplier = clamped
	RunState.overdrive_multiplier = clamped
	var tier: int = clampi(int(floor(clamped)), 1, 5)
	EventBus.overdrive_changed.emit(overdrive_multiplier, tier)


func get_hp_ratio() -> float:
	return clampf(current_hp / maxf(max_hp, 1.0), 0.0, 1.0)


func get_ammo_ratio() -> float:
	return clampf(float(_current_ammo) / float(maxi(_max_ammo, 1)), 0.0, 1.0)


func is_invulnerable() -> bool:
	return _invulnerable
