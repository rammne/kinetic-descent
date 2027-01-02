class_name WreckingBall
extends OverclockResource
## Every few kills, a spiked ball launches from the body and plows through the horde.

const MAX_LIVE_BALLS: int = 6
const SEEK_RANGE: float = 900.0

var _kills: int = 0


func _init() -> void:
	id = &"wrecking_ball"
	display_name = "Wrecking Ball"
	tier = OverclockTier.CLEAN
	description = "Every 20th kill launches a spiked ball that smashes through the horde and bounces off walls."
	upgrade_notes = ["Every 17th kill launches 2 heavier balls.", "Every 14th kill launches 3 huge balls."]
	accent_color = Color(1.0, 0.36, 0.72)


func on_kill(player: Node, _enemy: Node, position: Vector2, _overdrive_mult: float) -> void:
	# A ball's own kills do not count, or one ball could keep launching the next forever.
	if SpikedBall.is_striking:
		return
	_kills += 1
	if _kills < int(scaled(20, 17, 14)):
		return
	_kills = 0
	_launch.call_deferred(player, position)


func get_charge() -> float:
	return float(_kills) / scaled(20.0, 17.0, 14.0)


func _launch(player: Player, position: Vector2) -> void:
	var tree: SceneTree = player.get_tree()
	var count: int = mini(int(scaled(1, 2, 3)), MAX_LIVE_BALLS - tree.get_node_count_in_group(SpikedBall.GROUP_NAME))
	if count <= 0:
		return
	var targets: Array[EnemyBase] = CombatUtils.get_nearest_enemies(tree, position, SEEK_RANGE, 1)
	var aim: Vector2 = player.aim_direction if targets.is_empty() else position.direction_to(targets[0].global_position)
	for i: int in count:
		var ball := SpikedBall.new()
		ball.position = position
		ball.direction = aim.rotated(TAU * float(i) / float(count))
		ball.radius = scaled(32.0, 36.0, 44.0)
		ball.damage = scaled(50.0, 75.0, 110.0)
		ball.color = accent_color
		ball.shock_damage = player.weapon.damage * 0.6 if OverclockFusion.is_active(&"storm_ball") else 0.0
		player.get_parent().add_child(ball)
	JuiceManager.trigger_ball_launched(position, aim, accent_color)
