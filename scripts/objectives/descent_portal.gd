class_name DescentPortal
extends Node2D
## Opens at the arena center once the objective is cleared. Stepping in descends a floor.

const COLOR_PORTAL: Color = Color(0.0, 0.960784, 1.0, 1.0)

@export var radius: float = 46.0
## Grace period so a player already standing on the spot still gets to choose when to leave.
@export var arm_delay: float = 0.9

var _age: float = 0.0
var _used: bool = false


func _ready() -> void:
	add_to_group(MicroObjective.FLOOR_OBJECT_GROUP)
	add_to_group(MicroObjective.TARGET_GROUP)
	z_index = -1


func _physics_process(delta: float) -> void:
	_age += delta
	queue_redraw()
	if _used or _age < arm_delay:
		return
	var player := get_tree().get_first_node_in_group(&"player") as Player
	if player != null and not player.is_dead and player.global_position.distance_to(global_position) <= radius:
		_used = true
		RunState.advance_floor()


func _draw() -> void:
	var open: float = clampf(_age / arm_delay, 0.0, 1.0)
	draw_circle(Vector2.ZERO, radius * open, Color(0.01, 0.02, 0.05, 0.95))
	for i: int in 4:
		var r: float = radius * open * (1.0 - float(i) * 0.2)
		var spin: float = _age * (1.6 + float(i) * 0.7) * (1.0 if i % 2 == 0 else -1.0)
		draw_arc(Vector2.ZERO, r, spin, spin + TAU * 0.72, 32, Color(COLOR_PORTAL, 1.0 - float(i) * 0.2), 4.0)
