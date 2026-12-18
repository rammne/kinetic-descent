class_name Projectile
extends Area2D
## Base projectile contract shared by Pulse Carbine (#06), Spitter orbs (#11), and Parry reflection (#10).

enum OwnerFaction {
	PLAYER,
	ENEMY,
}

const LAYER_PLAYER_PROJECTILES: int = 8
const LAYER_ENEMY_PROJECTILES: int = 16
const MASK_PLAYER_HIT: int = 37 # world (1) + enemies (4) + destructible (32)
const MASK_ENEMY_HIT: int = 35 # world (1) + player (2) + destructible (32)

@export var faction: OwnerFaction = OwnerFaction.PLAYER
@export var speed: float = 950.0
@export var damage: float = 18.0
@export var pierce_remaining: int = 0
@export var lifetime: float = 2.0
@export var is_overcharged: bool = false
@export var is_parryable: bool = false

var direction: Vector2 = Vector2.RIGHT
var is_reflected: bool = false


func initialize(
	spawn_direction: Vector2,
	new_faction: OwnerFaction = OwnerFaction.PLAYER,
	new_speed: float = 950.0,
	new_damage: float = 18.0,
	new_pierce: int = 0,
	overcharged: bool = false,
	parryable: bool = false
) -> void:
	direction = spawn_direction.normalized()
	rotation = direction.angle()
	faction = new_faction
	speed = new_speed
	damage = new_damage
	pierce_remaining = new_pierce
	is_overcharged = overcharged
	is_parryable = parryable
	is_reflected = false
	_apply_collision_profile()


func reflect(new_direction: Vector2, speed_mult: float = 1.8, damage_mult: float = 3.0) -> void:
	faction = OwnerFaction.PLAYER
	direction = new_direction.normalized()
	rotation = direction.angle()
	speed *= speed_mult
	damage *= damage_mult
	is_parryable = false
	is_reflected = true
	_apply_collision_profile()


func _apply_collision_profile() -> void:
	if faction == OwnerFaction.PLAYER:
		collision_layer = LAYER_PLAYER_PROJECTILES
		collision_mask = MASK_PLAYER_HIT
	else:
		collision_layer = LAYER_ENEMY_PROJECTILES
		collision_mask = MASK_ENEMY_HIT
