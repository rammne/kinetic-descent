class_name LiveWire
extends OverclockResource
## An Active Reload hit wires nearby enemies together. Shooting one sends a current through the rest.

const HOP_RANGE: float = 300.0
const HOP_DELAY: float = 0.04
const RECHARGE: float = 0.25

var _recharging: bool = false


func _init() -> void:
	id = &"live_wire"
	display_name = "Live Wire"
	tier = OverclockTier.BALANCED
	description = "Active Reload hits wire nearby enemies together. Shoot one and the current runs through up to 5 others."
	upgrade_notes = ["Wires reach further, last longer and carry the current to 8 enemies.", "Huge reach, and the current runs through 12 enemies."]
	accent_color = Color(0.0, 0.960784, 1.0)


func on_active_reload(player: Node, position: Vector2) -> void:
	for enemy: EnemyBase in CombatUtils.get_enemies_in_radius(player.get_tree(), position, scaled(200.0, 250.0, 300.0)):
		wire(enemy)


func wire(enemy: EnemyBase) -> void:
	enemy.apply_wire(scaled(3.0, 4.5, 6.0))


func on_hit(player: Node, enemy: Node, _shot: Node) -> void:
	var target := enemy as EnemyBase
	if _recharging or target.wired_timer <= 0.0:
		return
	_recharging = true
	player.get_tree().create_timer(RECHARGE, false).timeout.connect(func() -> void: _recharging = false)
	_queue_hop(player as Player, target.global_position, int(scaled(5, 8, 12)), [target.get_instance_id()])


func _queue_hop(player: Player, from: Vector2, hops_left: int, struck: Array) -> void:
	player.get_tree().create_timer(HOP_DELAY, false).timeout.connect(_hop.bind(player, from, hops_left, struck))


## Runs to the nearest wired enemy it has not touched yet, then onward from there.
func _hop(player: Player, from: Vector2, hops_left: int, struck: Array) -> void:
	for target: EnemyBase in CombatUtils.get_nearest_enemies(player.get_tree(), from, HOP_RANGE, 999):
		if target.wired_timer <= 0.0 or target.get_instance_id() in struck:
			continue
		struck.append(target.get_instance_id())
		var at: Vector2 = target.global_position
		JuiceManager.trigger_chain_arc(from, at)
		if hops_left > 1:
			_queue_hop(player, at, hops_left - 1, struck)
		target.take_damage(player.weapon.damage * scaled(0.5, 0.65, 0.8), from.direction_to(at))
		return
