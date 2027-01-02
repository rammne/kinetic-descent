class_name Thunderclap
extends OverclockResource
## Every few kills, lightning strikes the thickest crowd on screen.

const SEARCH_RADIUS: float = 560.0
const STRIKE_DELAY: float = 0.1

var _kills: int = 0


func _init() -> void:
	id = &"thunderclap"
	display_name = "Thunderclap"
	tier = OverclockTier.CLEAN
	description = "Every 20th kill drops lightning on the thickest crowd."
	upgrade_notes = ["Every 17th kill, with a wider and harder strike.", "Every 14th kill, with a huge strike."]
	accent_color = Color(0.72, 0.62, 1.0)


func on_kill(player: Node, _enemy: Node, _position: Vector2, _overdrive_mult: float) -> void:
	_kills += 1
	if _kills < int(scaled(20, 17, 14)):
		return
	_kills = 0
	player.get_tree().create_timer(STRIKE_DELAY, false).timeout.connect(_strike.bind(player))


func get_charge() -> float:
	return float(_kills) / scaled(20.0, 17.0, 14.0)


func _strike(player: Player) -> void:
	var radius: float = scaled(120.0, 145.0, 175.0)
	var target: EnemyBase = _find_thickest_crowd(player, radius)
	if target == null:
		# Nobody left to hit: the next kill calls it again.
		_kills = int(scaled(20, 17, 14)) - 1
		return
	var at: Vector2 = target.global_position
	var victims: Array[EnemyBase] = CombatUtils.get_enemies_in_radius(player.get_tree(), at, radius)
	JuiceManager.trigger_thunderclap(at, radius, accent_color, victims)
	if OverclockFusion.is_active(&"hailstorm"):
		JuiceManager.trigger_ice_shatter(at, radius)
		for enemy: EnemyBase in victims:
			enemy.apply_freeze(CryoVent.FREEZE_DURATION)
	CombatUtils.explode(player.get_tree(), at, radius, scaled(60.0, 85.0, 120.0))


func _find_thickest_crowd(player: Player, radius: float) -> EnemyBase:
	var candidates: Array[EnemyBase] = CombatUtils.get_enemies_in_radius(player.get_tree(), player.global_position, SEARCH_RADIUS)
	var best: EnemyBase = null
	var best_count: int = 0
	for enemy: EnemyBase in candidates:
		var count: int = 0
		for other: EnemyBase in candidates:
			if enemy.global_position.distance_squared_to(other.global_position) <= radius * radius:
				count += 1
		if count > best_count:
			best_count = count
			best = enemy
	return best
