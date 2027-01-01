class_name SplitterRounds
extends OverclockResource
## A kill by a bullet splits it into seeking shots that hunt nearby enemies.

const SEEK_RANGE: float = 320.0
const SPLIT_SPEED: float = 780.0
const SPLIT_LIFETIME: float = 0.7
const DAMAGE_RATIO: float = 0.7
## Keeps a chain through a full horde from flooding the screen.
const MAX_LIVE_SHOTS: int = 48


func _init() -> void:
	id = &"splitter_rounds"
	display_name = "Splitter Rounds"
	tier = OverclockTier.CLEAN
	description = "A kill splits the bullet into 2 seeking shots that hunt nearby enemies."
	upgrade_notes = ["Kills split into 3 seeking shots.", "Kills split into 4, and split shots can split once more."]
	accent_color = Color(1.0, 0.86, 0.3)


func on_kill(player: Node, enemy: Node, position: Vector2, _overdrive_mult: float) -> void:
	var shot: Projectile = Projectile.get_killer(enemy)
	var generations: int = 2 if level == MAX_LEVEL else 1
	if shot == null or shot.split_generation >= generations:
		return
	# Kills are reported from physics callbacks, where new bodies cannot be added yet.
	_split.call_deferred(player, position, shot.direction, shot.damage * DAMAGE_RATIO, shot.is_overcharged, shot.split_generation + 1)


func _split(player: Player, position: Vector2, direction: Vector2, damage: float, overcharged: bool, generation: int) -> void:
	var tree: SceneTree = player.get_tree()
	if tree.get_node_count_in_group(Projectile.GROUP_NAME) >= MAX_LIVE_SHOTS:
		return
	var targets: Array[EnemyBase] = CombatUtils.get_nearest_enemies(tree, position, SEEK_RANGE, int(scaled(2, 3, 4)))
	if targets.is_empty():
		return
	# Loaded on use: a preload here would be circular (projectile -> player -> overclocks).
	var scene := load("res://scenes/combat/projectile.tscn") as PackedScene
	for i: int in targets.size():
		var shot := scene.instantiate() as Projectile
		player.get_parent().add_child(shot)
		shot.global_position = position
		# Fans out before curving in, so the split itself can be seen.
		var fan: float = deg_to_rad(50.0) * (float(i) - float(targets.size() - 1) * 0.5)
		shot.initialize(direction.rotated(fan), Projectile.OwnerFaction.PLAYER, SPLIT_SPEED, damage, 0, overcharged)
		shot.set_look(accent_color, 1.5)
		shot.lifetime = SPLIT_LIFETIME
		shot.split_generation = generation
		shot.seek_target = targets[i]
	JuiceManager.trigger_split(position, direction, accent_color)
