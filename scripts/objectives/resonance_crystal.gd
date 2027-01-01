class_name ResonanceCrystal
extends Area2D
## Shielded crystal from the Shatter Nodes objective. Breaking it stuns nearby Swarmers.
## An Area2D rather than a body, so it never blocks movement or the navmesh.

signal shattered

const GROUP_NAME: StringName = &"crystals"
const LAYER_DESTRUCTIBLE: int = 32
const SHOCKWAVE_RADIUS: float = 220.0
const STUN_DURATION: float = 1.5
const COLOR_CRYSTAL: Color = Color(0.85, 0.45, 1.0, 1.0)

@export var max_hp: float = 90.0

var current_hp: float = 90.0

var _pulse: float = 0.0
var _flash: float = 0.0


func _ready() -> void:
	add_to_group(GROUP_NAME)
	add_to_group(&"destructible")
	add_to_group(MicroObjective.TARGET_GROUP)
	collision_layer = LAYER_DESTRUCTIBLE
	collision_mask = 0
	current_hp = max_hp


func _process(delta: float) -> void:
	_pulse += delta * 3.0
	_flash = maxf(_flash - delta * 8.0, 0.0)
	queue_redraw()


func take_damage(amount: float, _hit_direction: Vector2 = Vector2.ZERO, _is_crit: bool = false) -> void:
	if current_hp <= 0.0 or amount <= 0.0:
		return
	current_hp = maxf(current_hp - amount, 0.0)
	_flash = 1.0
	if current_hp <= 0.0:
		_shatter()


func _shatter() -> void:
	# Leave the group now: the node lives until the end of the frame and would still be targeted.
	remove_from_group(MicroObjective.TARGET_GROUP)
	JuiceManager.trigger_blast(global_position, SHOCKWAVE_RADIUS, COLOR_CRYSTAL)
	for enemy: EnemyBase in CombatUtils.get_enemies_in_radius(get_tree(), global_position, SHOCKWAVE_RADIUS):
		if enemy.archetype == &"swarmer":
			enemy.stun_timer = maxf(enemy.stun_timer, STUN_DURATION)
	shattered.emit()
	queue_free()


func _draw() -> void:
	var bob: float = 1.0 + 0.06 * sin(_pulse)
	var body := PackedVector2Array([
		Vector2(0, -26) * bob, Vector2(14, -6) * bob, Vector2(9, 22) * bob, Vector2(-9, 22) * bob, Vector2(-14, -6) * bob,
	])
	draw_colored_polygon(body, COLOR_CRYSTAL.lerp(Color.WHITE, _flash))
	draw_arc(Vector2.ZERO, 34.0, 0.0, TAU, 32, Color(COLOR_CRYSTAL, 0.25), 2.0)
	draw_arc(Vector2.ZERO, 34.0, -PI * 0.5, -PI * 0.5 + TAU * current_hp / max_hp, 32, Color(COLOR_CRYSTAL, 0.95), 3.0)
