class_name VolatileShells
extends OverclockResource
## Enemies killed soon after an overcharged hit explode, chaining through others hit the same way.

const BLAST_RADIUS: float = 90.0
const BLAST_DAMAGE: float = 35.0
## Small gap between links so a chain reads as a ripple instead of one flash.
const CHAIN_DELAY: float = 0.06


func _init() -> void:
	id = &"volatile_shells"
	display_name = "Volatile Shells"
	tier = OverclockTier.CLEAN
	description = "Enemies killed after an overcharged hit explode, chaining to others you hit."
	accent_color = Color(1.0, 0.55, 0.15)


func on_kill(player: Node, enemy: Node, position: Vector2, _overdrive_mult: float) -> void:
	var victim := enemy as EnemyBase
	if victim == null or victim.overcharged_hit_timer <= 0.0:
		return
	var tree: SceneTree = player.get_tree()
	var detonate := func() -> void:
		JuiceManager.trigger_blast(position, BLAST_RADIUS, accent_color)
		CombatUtils.explode(tree, position, BLAST_RADIUS, BLAST_DAMAGE)
	tree.create_timer(CHAIN_DELAY, false).timeout.connect(detonate)
