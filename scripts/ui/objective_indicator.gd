class_name ObjectiveIndicator
extends CanvasLayer
## Points at the nearest active objective or portal: an edge arrow when it is off-screen,
## a hovering chevron when it is visible (#19).

const EDGE_MARGIN: float = 64.0
## Extra room at the top so the arrow never covers the Overdrive readout.
const TOP_MARGIN: float = 150.0
const COLOR_OBJECTIVE: Color = Color(1.0, 0.82, 0.25)
const COLOR_PORTAL: Color = Color(0.0, 0.960784, 1.0)
const TITLES: Dictionary = {
	&"charge_beacon": "HOLD THE BEACON",
	&"shatter_nodes": "SHATTER THE CRYSTALS",
}

var _title: String = ""
var _color: Color = COLOR_OBJECTIVE
var _pulse: float = 0.0

@onready var _overlay: Control = $Overlay
@onready var _label: Label = $Title


func _ready() -> void:
	_overlay.draw.connect(_on_overlay_draw)
	EventBus.objective_activated.connect(_on_objective_activated)
	EventBus.objective_progress_changed.connect(_on_progress_changed)
	EventBus.descent_portal_opened.connect(_on_portal_opened)
	EventBus.floor_descended.connect(_clear.unbind(1))
	EventBus.run_started.connect(_clear.unbind(2))
	_clear()


func _process(delta: float) -> void:
	if _title.is_empty():
		return
	_pulse += delta * 5.0
	_overlay.queue_redraw()


func _clear() -> void:
	_title = ""
	_label.text = ""
	_overlay.queue_redraw()


func _on_objective_activated(type: StringName, _position: Vector2) -> void:
	_title = TITLES.get(type, "OBJECTIVE")
	_set_color(COLOR_OBJECTIVE)


func _on_progress_changed(progress: float) -> void:
	_label.text = "%s   %d%%" % [_title, roundi(progress * 100.0)]


func _on_portal_opened(_position: Vector2) -> void:
	_title = "DESCENT PORTAL OPEN"
	_label.text = _title
	_set_color(COLOR_PORTAL)


func _set_color(color: Color) -> void:
	_color = color
	_label.add_theme_color_override("font_color", color)


func _get_target() -> Node2D:
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if player == null:
		return null
	var nearest: Node2D = null
	for node: Node in get_tree().get_nodes_in_group(MicroObjective.TARGET_GROUP):
		var target := node as Node2D
		if nearest == null or target.global_position.distance_squared_to(player.global_position) < nearest.global_position.distance_squared_to(player.global_position):
			nearest = target
	return nearest


func _on_overlay_draw() -> void:
	if _title.is_empty():
		return
	var target: Node2D = _get_target()
	if target == null:
		return
	var screen: Vector2 = get_viewport().get_canvas_transform() * target.global_position
	var safe := Rect2(Vector2.ZERO, _overlay.size).grow_individual(-EDGE_MARGIN, -TOP_MARGIN, -EDGE_MARGIN, -EDGE_MARGIN)
	var bob: float = 4.0 * sin(_pulse)
	if safe.has_point(screen):
		_draw_arrow(screen + Vector2(0.0, -58.0 + bob), Vector2.DOWN, 11.0)
		return
	var center: Vector2 = safe.get_center()
	var dir: Vector2 = center.direction_to(screen)
	# Scale the direction until it touches the nearer pair of screen edges.
	var reach: float = minf(
		safe.size.x * 0.5 / maxf(absf(dir.x), 0.0001),
		safe.size.y * 0.5 / maxf(absf(dir.y), 0.0001)
	)
	_draw_arrow(center + dir * (reach + bob), dir, 20.0)


func _draw_arrow(at: Vector2, dir: Vector2, size: float) -> void:
	var side: Vector2 = dir.orthogonal()
	_overlay.draw_colored_polygon(PackedVector2Array([
		at + dir * size,
		at - dir * size * 0.7 + side * size * 0.8,
		at - dir * size * 0.25,
		at - dir * size * 0.7 - side * size * 0.8,
	]), _color)
