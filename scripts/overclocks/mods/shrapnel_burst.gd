class_name ShrapnelBurst
extends OverclockResource
## Every kill throws the enemy's pieces onward along the killing shot, tearing into whoever is behind.

const BURST_DELAY: float = 0.05
const SPECIAL_SCALE: float = 1.5
const BUZZSAW_REACH: float = 2.0
const BUZZSAW_DAMAGE: float = 1.5


func _init() -> void:
	id = &"shrapnel_burst"
	display_name = "Shrapnel Burst"
	tier = OverclockTier.CLEAN
	description = "Killed enemies burst into shrapnel that tears through up to 3 enemies behind them."
	upgrade_notes = ["Wider, harder shrapnel that hits up to 5 enemies.", "Shrapnel flies in every direction and hits up to 8 enemies."]
	accent_color = Color(1.0, 0.92, 0.8)


func on_kill(player: Node, enemy: Node, position: Vector2, _overdrive_mult: float) -> void:
	var victim := enemy as EnemyBase
	if victim == null:
		return
	var direction: Vector2 = victim.last_hit_direction
	if direction == Vector2.ZERO:
		direction = (player as Player).global_position.direction_to(position)
	# The small gap makes a chain topple through the horde instead of landing all at once.
	player.get_tree().create_timer(BURST_DELAY, false).timeout.connect(
		_burst.bind(player, position, direction, SPECIAL_SCALE if victim.is_special else 1.0))


func _burst(player: Player, position: Vector2, direction: Vector2, size: float) -> void:
	var buzzsaw: bool = OverclockFusion.is_active(&"buzzsaw")
	var reach: float = scaled(120.0, 140.0, 160.0) * size * (BUZZSAW_REACH if buzzsaw else 1.0)
	var damage: float = scaled(20.0, 28.0, 38.0) * size * (BUZZSAW_DAMAGE if buzzsaw else 1.0)
	var half_cone: float = deg_to_rad(scaled(45.0, 65.0, 180.0))
	JuiceManager.trigger_shrapnel(position, direction, reach, half_cone, buzzsaw)
	var left: int = int(scaled(3, 5, 8))
	for target: EnemyBase in CombatUtils.get_nearest_enemies(player.get_tree(), position, reach, 999):
		var toward: Vector2 = position.direction_to(target.global_position)
		if target.is_dead or absf(direction.angle_to(toward)) > half_cone + 0.01:
			continue
		JuiceManager.trigger_shrapnel_hit(position, target.global_position)
		target.take_damage(damage, toward)
		left -= 1
		if left == 0:
			return
