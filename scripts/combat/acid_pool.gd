class_name AcidPool
extends Node2D
## Lingering acid puddle left by a Spitter orb (#11, GDD §6).

const GROUP_NAME: StringName = &"acid_pools"
const FADE_DURATION: float = 0.5
const FILL_COLOR: Color = Color(0.486275, 0.988235, 0.0, 0.22)
const RIM_COLOR: Color = Color(0.486275, 0.988235, 0.0, 0.75)

@export var radius: float = 58.0
@export var duration: float = 4.0
@export var tick_damage: float = 6.0
@export var tick_interval: float = 0.75

var _age: float = 0.0
# The first tick is delayed so stepping straight back out costs nothing.
var _tick_timer: float = 0.35


func _ready() -> void:
	add_to_group(GROUP_NAME)
	z_index = -2


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= duration:
		queue_free()
		return
	queue_redraw()

	_tick_timer = maxf(_tick_timer - delta, 0.0)
	if _tick_timer > 0.0:
		return
	var player := get_tree().get_first_node_in_group(&"player") as Player
	if player == null or player.is_invulnerable():
		return
	if player.global_position.distance_to(global_position) <= radius:
		player.take_damage(tick_damage, global_position)
		_tick_timer = tick_interval


func _draw() -> void:
	var fade: float = clampf((duration - _age) / FADE_DURATION, 0.0, 1.0)
	var grow: float = clampf(_age / 0.15, 0.2, 1.0)
	var r: float = radius * grow
	draw_circle(Vector2.ZERO, r, Color(FILL_COLOR, FILL_COLOR.a * fade))
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 28, Color(RIM_COLOR, RIM_COLOR.a * fade), 2.0)
	for i: int in 3:
		var bubble_phase: float = fposmod(_age * 0.9 + float(i) / 3.0, 1.0)
		var at: Vector2 = Vector2.from_angle(float(i) * 2.1 + 0.4) * r * 0.55
		draw_circle(at, 7.0 * bubble_phase, Color(RIM_COLOR, (1.0 - bubble_phase) * 0.5 * fade))
