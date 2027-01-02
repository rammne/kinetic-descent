class_name ChainArc
extends OverclockResource
## At 2.0x Overdrive or higher, every kill arcs lightning to nearby enemies.

const REQUIRED_OVERDRIVE: float = 2.0
const ARC_RANGE: float = 200.0
const DAMAGE_RATIO: float = 0.6
## Each link waits a moment, so a chain ripples through the horde and can be heard climbing.
const LINK_DELAY: float = 0.05


func _init() -> void:
	id = &"chain_arc"
	display_name = "Chain Arc"
	tier = OverclockTier.BALANCED
	description = "At 2.0x Overdrive or higher, kills arc lightning to 2 nearby enemies for 60% weapon damage."
	upgrade_notes = ["Kills arc to 3 enemies instead of 2.", "Every arc jumps onward to one more enemy."]
	accent_color = Color(0.35, 0.75, 1.0)


func on_kill(player: Node, _enemy: Node, position: Vector2, overdrive_mult: float) -> void:
	if overdrive_mult < REQUIRED_OVERDRIVE:
		return
	player.get_tree().create_timer(LINK_DELAY, false).timeout.connect(_discharge.bind(player, position))


func _discharge(player: Player, position: Vector2) -> void:
	var tree: SceneTree = player.get_tree()
	var struck: Array = []
	struck.append_array(CombatUtils.get_nearest_enemies(tree, position, ARC_RANGE, int(scaled(2, 3, 3))))
	for target: EnemyBase in struck.duplicate():
		if target.is_dead:
			continue
		var at: Vector2 = target.global_position
		_arc(player, position, target)
		if level < MAX_LEVEL:
			continue
		for onward: EnemyBase in CombatUtils.get_nearest_enemies(tree, at, ARC_RANGE, 1, struck):
			struck.append(onward)
			_arc(player, at, onward)


func _arc(player: Player, from: Vector2, target: EnemyBase) -> void:
	var is_firestorm: bool = OverclockFusion.is_active(&"firestorm")
	JuiceManager.trigger_chain_arc(from, target.global_position, JuiceManager.COLOR_FIRE if is_firestorm else accent_color)
	# Applied before the damage, so a target the arc kills still passes the effect on.
	if is_firestorm:
		(OverclockFusion.get_owned(&"wildfire") as Wildfire).ignite(target)
	if OverclockFusion.is_active(&"power_grid"):
		(OverclockFusion.get_owned(&"live_wire") as LiveWire).wire(target)
	target.take_damage(player.weapon.damage * DAMAGE_RATIO, from.direction_to(target.global_position))
