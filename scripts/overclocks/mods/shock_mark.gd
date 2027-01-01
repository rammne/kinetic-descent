class_name ShockMark
extends OverclockResource
## An Active Reload hit marks nearby enemies. The next shot on each is a guaranteed 2.5x crit.

const MARK_RADIUS: float = 160.0
const MARK_DURATION: float = 2.5


func _init() -> void:
	id = &"shock_mark"
	display_name = "Shock Mark"
	tier = OverclockTier.BALANCED
	description = "Active Reload hits mark nearby enemies. Your next shot on each crits for 2.5x, even through armor."
	accent_color = Color(0.0, 0.960784, 1.0)


func on_active_reload(player: Node, position: Vector2) -> void:
	for enemy: EnemyBase in CombatUtils.get_enemies_in_radius(player.get_tree(), position, MARK_RADIUS):
		enemy.apply_shock_mark(MARK_DURATION)
