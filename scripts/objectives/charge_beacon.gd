class_name ChargeBeacon
extends MicroObjective
## Stand inside the ring for 8 seconds in total. Leaving pauses the charge.

const COLOR_RING: Color = Color(0.0, 0.960784, 1.0, 1.0)

@export var radius: float = 140.0
@export var charge_duration: float = 8.0

var _pulse: float = 0.0
var _occupied: bool = false


func _ready() -> void:
	super._ready()
	add_to_group(TARGET_GROUP)
	z_index = -1


func _physics_process(delta: float) -> void:
	if is_complete:
		return
	var player := _get_player()
	_occupied = player != null and not player.is_dead and player.global_position.distance_to(global_position) <= radius
	if _occupied:
		_set_progress(progress + delta / charge_duration)
		if progress >= 1.0:
			_complete()
	_pulse += delta * (6.0 if _occupied else 2.5)
	queue_redraw()


func _draw() -> void:
	var fill_alpha: float = (0.13 if _occupied else 0.06) + 0.03 * sin(_pulse)
	draw_circle(Vector2.ZERO, radius, Color(COLOR_RING, fill_alpha))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(COLOR_RING, 0.45), 2.0)
	if progress > 0.0:
		draw_arc(Vector2.ZERO, radius, -PI * 0.5, -PI * 0.5 + TAU * progress, 48, COLOR_RING, 7.0)
	var core: float = 13.0 + 3.0 * sin(_pulse)
	draw_colored_polygon(PackedVector2Array([
		Vector2(0, -core), Vector2(core, 0), Vector2(0, core), Vector2(-core, 0),
	]), Color(COLOR_RING, 0.9))
