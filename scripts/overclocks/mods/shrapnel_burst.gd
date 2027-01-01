class_name ShrapnelBurst
extends OverclockResource
## Killing a Special blasts 5 piercing shards onward in a 90 degree cone.

const SHARD_SPEED: float = 900.0
const SHARD_PIERCE: int = 3


func _init() -> void:
	id = &"shrapnel_burst"
	display_name = "Shrapnel Burst"
	tier = OverclockTier.CLEAN
	description = "Killing a Special blasts 5 piercing shards onward in a 90° cone."
	upgrade_notes = ["8 shards in a 130° cone.", "14 shards in every direction."]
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
	var count: int = int(scaled(5, 8, 14))
	var cone: float = deg_to_rad(scaled(90.0, 130.0, 360.0))
	# A full circle must not stack its first and last shard.
	var gaps: int = count if level == MAX_LEVEL else count - 1
	for i: int in count:
		var offset: float = -cone * 0.5 + cone * float(i) / float(gaps)
		var shard := scene.instantiate() as Projectile
		source.get_parent().add_child(shard)
		shard.global_position = position
		shard.initialize(direction.rotated(offset), Projectile.OwnerFaction.PLAYER, SHARD_SPEED, source.weapon.damage, SHARD_PIERCE, true)
