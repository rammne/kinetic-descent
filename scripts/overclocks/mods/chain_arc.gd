class_name ChainArc
extends OverclockResource
## At 2.0x Overdrive or higher, every kill arcs lightning to nearby enemies.

const REQUIRED_OVERDRIVE: float = 2.0
const ARC_RANGE: float = 200.0
const DAMAGE_RATIO: float = 0.6


func _init() -> void:
	id = &"chain_arc"
	display_name = "Chain Arc"
	tier = OverclockTier.BALANCED
	description = "At 2.0x Overdrive or higher, kills arc lightning to 2 nearby enemies for 60% weapon damage."
	upgrade_notes = ["Kills arc to 3 enemies instead of 2.", "Every arc jumps onward to one more enemy."]
	accent_color = Color(0.35, 0.75, 1.0)


func on_kill(player: Node, enemy: Node, position: Vector2, overdrive_mult: float) -> void:
	if overdrive_mult < REQUIRED_OVERDRIVE:
		return
	var targets: Array[EnemyBase] = CombatUtils.get_nearest_enemies(player.get_tree(), position, ARC_RANGE, int(scaled(2, 3, 3)), [enemy])
	var struck: Array = [enemy]
	struck.append_array(targets)
	for target: Variant in targets:
		# The first arc can set off kills that already finished the next target.
		if not is_instance_valid(target) or (target as EnemyBase).is_dead:
			continue
		var at: Vector2 = (target as EnemyBase).global_position
		_arc(player as Player, position, target as EnemyBase)
		if level < MAX_LEVEL:
			continue
		for onward: EnemyBase in CombatUtils.get_nearest_enemies(player.get_tree(), at, ARC_RANGE, 1, struck):
			struck.append(onward)
			_arc(player as Player, at, onward)


func _arc(player: Player, from: Vector2, target: EnemyBase) -> void:
	JuiceManager.trigger_chain_arc(from, target.global_position)
	target.take_damage(player.weapon.damage * DAMAGE_RATIO, from.direction_to(target.global_position))
