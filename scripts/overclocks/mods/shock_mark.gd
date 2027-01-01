class_name ShockMark
extends OverclockResource
## An Active Reload hit marks nearby enemies. The next shot on each is a guaranteed 2.5x crit.


func _init() -> void:
	id = &"shock_mark"
	display_name = "Shock Mark"
	tier = OverclockTier.BALANCED
	description = "Active Reload hits mark nearby enemies. Your next shot on each crits for 2.5x, even through armor."
	upgrade_notes = ["Marks reach 210px and last 4 seconds.", "Marks reach 260px and last 6 seconds."]
	accent_color = Color(0.0, 0.960784, 1.0)


func on_active_reload(player: Node, position: Vector2) -> void:
	for enemy: EnemyBase in CombatUtils.get_enemies_in_radius(player.get_tree(), position, scaled(160.0, 210.0, 260.0)):
		enemy.apply_shock_mark(scaled(2.5, 4.0, 6.0))
