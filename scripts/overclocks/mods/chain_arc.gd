class_name ChainArc
extends OverclockResource
## At 3.0x Overdrive or higher, every kill arcs lightning to 2 nearby enemies.

const REQUIRED_OVERDRIVE: float = 3.0
const ARC_RANGE: float = 200.0
const ARC_TARGETS: int = 2
const DAMAGE_RATIO: float = 0.6


func _init() -> void:
	id = &"chain_arc"
	display_name = "Chain Arc"
	tier = OverclockTier.BALANCED
	description = "At 3.0x Overdrive or higher, kills arc lightning to 2 nearby enemies for 60% weapon damage."
	accent_color = Color(0.35, 0.75, 1.0)


func on_kill(player: Node, enemy: Node, position: Vector2, overdrive_mult: float) -> void:
	if overdrive_mult < REQUIRED_OVERDRIVE:
		return
	var targets: Array[EnemyBase] = CombatUtils.get_enemies_in_radius(player.get_tree(), position, ARC_RANGE, enemy)
	targets.sort_custom(func(a: EnemyBase, b: EnemyBase) -> bool:
		return a.global_position.distance_squared_to(position) < b.global_position.distance_squared_to(position))
	for target: EnemyBase in targets.slice(0, ARC_TARGETS):
		# The first arc can set off kills that already finished the second target.
		if target.is_dead:
			continue
		JuiceManager.trigger_chain_arc(position, target.global_position)
		target.take_damage((player as Player).weapon.damage * DAMAGE_RATIO, position.direction_to(target.global_position))
