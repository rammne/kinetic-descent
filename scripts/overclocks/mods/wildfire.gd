class_name Wildfire
extends OverclockResource
## Overcharged hits set enemies on fire, and the fire jumps when one of them dies.

const JUMP_RANGE: float = 150.0
const BURN_DURATION: float = 3.0


func _init() -> void:
	id = &"wildfire"
	display_name = "Wildfire"
	tier = OverclockTier.BALANCED
	description = "Overcharged hits burn enemies for 3 seconds. When a burning enemy dies, the fire jumps to 2 others."
	upgrade_notes = ["Hotter fire that jumps to 3 enemies.", "White-hot fire that jumps to 4 enemies."]
	accent_color = Color(1.0, 0.45, 0.1)


func on_hit(_player: Node, enemy: Node, shot: Node) -> void:
	var bullet := shot as Projectile
	if bullet != null and (bullet.is_overcharged or bullet.ignites):
		ignite(enemy as EnemyBase)


func on_kill(player: Node, enemy: Node, position: Vector2, _overdrive_mult: float) -> void:
	var victim := enemy as EnemyBase
	if victim == null or victim.burn_timer <= 0.0:
		return
	var spread: int = int(scaled(2, 3, 4))
	for target: EnemyBase in CombatUtils.get_nearest_enemies(player.get_tree(), position, JUMP_RANGE, spread, _get_burning(player)):
		ignite(target)
		JuiceManager.trigger_fire_jump(position, target.global_position)


func ignite(enemy: EnemyBase) -> void:
	enemy.apply_burn(BURN_DURATION, scaled(12.0, 18.0, 26.0))


## Fire looks for fresh fuel, so a chain always moves outward.
func _get_burning(player: Node) -> Array:
	return player.get_tree().get_nodes_in_group(EnemyBase.GROUP_NAME).filter(
		func(node: Node) -> bool: return (node as EnemyBase).burn_timer > 0.0)
