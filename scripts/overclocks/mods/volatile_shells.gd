class_name VolatileShells
extends OverclockResource
## Enemies killed soon after an overcharged hit explode, chaining through others hit the same way.

## Small gap between links so a chain reads as a ripple instead of one flash.
const CHAIN_DELAY: float = 0.06


func _init() -> void:
	id = &"volatile_shells"
	display_name = "Volatile Shells"
	tier = OverclockTier.CLEAN
	description = "Enemies killed after an overcharged hit explode, chaining to others you hit."
	upgrade_notes = ["Bigger blasts: 110px and 50 damage.", "Huge blasts: 135px and 70 damage."]
	accent_color = Color(1.0, 0.55, 0.15)


func on_kill(player: Node, enemy: Node, position: Vector2, _overdrive_mult: float) -> void:
	var victim := enemy as EnemyBase
	if victim == null:
		return
	var shot: Projectile = Projectile.get_killer(enemy)
	var is_cluster: bool = shot != null and shot.split_generation > 0 and OverclockFusion.is_active(&"cluster_rounds")
	if victim.overcharged_hit_timer <= 0.0 and not is_cluster:
		return
	var tree: SceneTree = player.get_tree()
	var radius: float = scaled(90.0, 110.0, 135.0)
	var damage: float = scaled(35.0, 50.0, 70.0)
	var detonate := func() -> void:
		JuiceManager.trigger_blast(position, radius, accent_color)
		CombatUtils.explode(tree, position, radius, damage)
	tree.create_timer(CHAIN_DELAY, false).timeout.connect(detonate)
