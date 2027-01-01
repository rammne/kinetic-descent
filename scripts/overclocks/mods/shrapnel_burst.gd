class_name ShrapnelBurst
extends OverclockResource
## Killing a Special blasts 5 piercing shards onward in a 90 degree cone.

const SHARD_COUNT: int = 5
const CONE: float = deg_to_rad(90.0)
const SHARD_SPEED: float = 900.0
const SHARD_PIERCE: int = 3


func _init() -> void:
	id = &"shrapnel_burst"
	display_name = "Shrapnel Burst"
	tier = OverclockTier.CLEAN
	description = "Killing a Special blasts 5 piercing shards onward in a 90° cone."
	accent_color = Color(1.0, 1.0, 1.0)


func on_kill(player: Node, enemy: Node, position: Vector2, _overdrive_mult: float) -> void:
	var victim := enemy as EnemyBase
	if victim == null or not victim.is_special:
		return
	var direction: Vector2 = victim.last_hit_direction
	if direction == Vector2.ZERO:
		direction = (player as Player).global_position.direction_to(position)
	# Kills are reported from physics callbacks, where new bodies cannot be added yet.
	_burst.call_deferred(player, position, direction)


func _burst(source: Player, position: Vector2, direction: Vector2) -> void:
	# Loaded on use: a preload here would be circular (projectile -> player -> overclocks).
	var scene := load("res://scenes/combat/projectile.tscn") as PackedScene
	for i: int in SHARD_COUNT:
		var offset: float = lerpf(-CONE * 0.5, CONE * 0.5, float(i) / float(SHARD_COUNT - 1))
		var shard := scene.instantiate() as Projectile
		source.get_parent().add_child(shard)
		shard.global_position = position
		shard.initialize(direction.rotated(offset), Projectile.OwnerFaction.PLAYER, SHARD_SPEED, source.weapon.damage, SHARD_PIERCE, true)
