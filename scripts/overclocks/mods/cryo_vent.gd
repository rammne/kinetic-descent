class_name CryoVent
extends OverclockResource
## An Active Reload hit freezes nearby enemies. Frozen ones are brittle, and shatter into more frost.

const FREEZE_DURATION: float = 2.2
const SPREAD_FREEZE_DURATION: float = 1.6
## Small gap between links so the frost visibly creeps through the horde.
const SHATTER_DELAY: float = 0.07


func _init() -> void:
	id = &"cryo_vent"
	display_name = "Cryo Vent"
	tier = OverclockTier.BALANCED
	description = "Active Reload hits freeze nearby enemies. Frozen enemies take 50% more from shots and shatter, freezing others."
	upgrade_notes = ["A wider nova and bigger, harder shatters.", "A huge nova and huge shatters."]
	accent_color = Color(0.6, 0.92, 1.0)


func on_active_reload(player: Node, position: Vector2) -> void:
	var radius: float = scaled(170.0, 215.0, 260.0)
	JuiceManager.trigger_cryo_nova(position, radius)
	for enemy: EnemyBase in CombatUtils.get_enemies_in_radius(player.get_tree(), position, radius):
		enemy.apply_freeze(FREEZE_DURATION)


func on_kill(player: Node, enemy: Node, position: Vector2, _overdrive_mult: float) -> void:
	var victim := enemy as EnemyBase
	if victim == null or victim.freeze_timer <= 0.0:
		return
	player.get_tree().create_timer(SHATTER_DELAY, false).timeout.connect(_shatter.bind(player, position))


func _shatter(player: Player, position: Vector2) -> void:
	var radius: float = scaled(95.0, 115.0, 140.0)
	JuiceManager.trigger_ice_shatter(position, radius)
	# Frozen first, so anyone the shards finish off shatters as well.
	for enemy: EnemyBase in CombatUtils.get_enemies_in_radius(player.get_tree(), position, radius):
		enemy.apply_freeze(SPREAD_FREEZE_DURATION)
	CombatUtils.explode(player.get_tree(), position, radius, scaled(12.0, 18.0, 28.0))
