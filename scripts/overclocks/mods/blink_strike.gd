class_name BlinkStrike
extends OverclockResource
## Dodging through an enemy marks it. The next shot on it is a guaranteed 2.5x crit.

const MARK_DURATION: float = 2.5


func _init() -> void:
	id = &"blink_strike"
	display_name = "Blink-Strike"
	tier = OverclockTier.BALANCED
	description = "Dodge through an enemy to mark it. Your next shot on it crits for 2.5x, even through armor."
	accent_color = Color(0.0, 0.960784, 1.0)


func on_dash_through(_player: Node, enemy: Node) -> void:
	(enemy as EnemyBase).apply_blink_mark(MARK_DURATION)
