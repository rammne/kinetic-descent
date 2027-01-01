class_name CryoVent
extends OverclockResource
## An Active Reload hit releases a frost nova. Frozen enemies shatter when killed.

const FREEZE_DURATION: float = 2.2
const SHATTER_RADIUS: float = 85.0


func _init() -> void:
	id = &"cryo_vent"
	display_name = "Cryo Vent"
	tier = OverclockTier.BALANCED
	description = "Active Reload hits release a frost nova. Frozen enemies shatter on death, damaging others."
	upgrade_notes = ["The nova reaches 210px and shatters deal 45 damage.", "The nova reaches 260px and shatters deal 65 damage."]
	accent_color = Color(0.6, 0.92, 1.0)


func on_active_reload(player: Node, position: Vector2) -> void:
	var radius: float = scaled(160.0, 210.0, 260.0)
	JuiceManager.trigger_cryo_nova(position, radius)
	for enemy: EnemyBase in CombatUtils.get_enemies_in_radius(player.get_tree(), position, radius):
		enemy.apply_freeze(FREEZE_DURATION)


func on_kill(player: Node, enemy: Node, position: Vector2, _overdrive_mult: float) -> void:
	var victim := enemy as EnemyBase
	if victim == null or victim.freeze_timer <= 0.0:
		return
	JuiceManager.trigger_blast(position, SHATTER_RADIUS, accent_color)
	CombatUtils.explode(player.get_tree(), position, SHATTER_RADIUS, scaled(30.0, 45.0, 65.0), 0.0, victim)
