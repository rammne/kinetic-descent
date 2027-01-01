class_name RicochetShove
extends OverclockResource
## Perfect Parry blasts 5 piercing kinetic shards in a 90 degree cone.

const SHARD_COUNT: int = 5
const CONE: float = deg_to_rad(90.0)
const SHARD_SPEED: float = 900.0
const SHARD_PIERCE: int = 3


func _init() -> void:
	id = &"ricochet_shove"
	display_name = "Ricochet Shove"
	tier = OverclockTier.CLEAN
	description = "Perfect Parry blasts 5 piercing shards in a 90° cone."
	accent_color = Color(1.0, 1.0, 1.0)


func on_parry(player: Node, position: Vector2, direction: Vector2, _target: Node) -> void:
	var source := player as Player
	# Loaded on use: a preload here would be circular (projectile -> player -> overclocks).
	var scene := load("res://scenes/combat/projectile.tscn") as PackedScene
	for i: int in SHARD_COUNT:
		var offset: float = lerpf(-CONE * 0.5, CONE * 0.5, float(i) / float(SHARD_COUNT - 1))
		var shard := scene.instantiate() as Projectile
		source.get_parent().add_child(shard)
		shard.global_position = position
		shard.initialize(direction.rotated(offset), Projectile.OwnerFaction.PLAYER, SHARD_SPEED, source.weapon.damage, SHARD_PIERCE, true)
