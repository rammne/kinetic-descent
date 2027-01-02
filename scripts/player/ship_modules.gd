class_name ShipModules
extends Node2D
## The parts that installed Overclocks bolt onto the ship. Each one has its own shape, grows with
## its level, and slams into place when it is drafted. Looks only: the hitbox never changes.

const INK: Color = Color(0.02, 0.027, 0.043)
const SLAM_DURATION: float = 0.34
const REDRAW_INTERVAL: float = 0.03
const OUTLINE: float = 1.4
const LEVEL_GROWTH: float = 0.22

# Every part goes out as one batch of triangles.
var _points: PackedVector2Array = PackedVector2Array()
var _colors: PackedColorArray = PackedColorArray()
var _slams: Dictionary[StringName, float] = {}
var _time: float = 0.0
var _redraw_timer: float = 0.0


func _ready() -> void:
	show_behind_parent = true
	EventBus.overclock_installed.connect(_on_overclock_installed)


func _process(delta: float) -> void:
	# The Overclock drops in during slow motion, so its parts move in real time.
	var real_delta: float = minf(delta / maxf(Engine.time_scale, 0.05), 0.05)
	_time += delta
	for id: StringName in _slams.keys():
		_slams[id] -= real_delta
		if _slams[id] <= 0.0:
			_slams.erase(id)
	# About 30 redraws a second is plenty for idle parts. A part slamming in gets every frame.
	_redraw_timer -= delta
	if _redraw_timer <= 0.0 or not _slams.is_empty():
		_redraw_timer = REDRAW_INTERVAL
		queue_redraw()


func _on_overclock_installed(overclock: Resource, _position: Vector2) -> void:
	_slams[(overclock as OverclockResource).id] = SLAM_DURATION


func _draw() -> void:
	_points.clear()
	_colors.clear()
	for resource: Resource in RunState.active_overclocks:
		var mod := resource as OverclockResource
		if mod == null:
			continue
		var size: float = 1.0 + LEVEL_GROWTH * float(mod.level - 1)
		var slam: float = float(_slams.get(mod.id, 0.0)) / SLAM_DURATION
		# Flies in from far outside and lands oversized and white.
		var spread: float = 1.0 + 5.0 * slam * slam
		var color: Color = Color.WHITE if slam > 0.0 else mod.accent_color
		_draw_part(mod, size * (1.0 + 0.7 * slam), spread, color)
	if not _points.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), JuiceManager.get_sequence(_points.size()), _points, _colors)


## Fills a shape from its middle, over a slightly larger ink copy that reads as its outline.
func _fill(outline: PackedVector2Array, color: Color) -> void:
	var center := Vector2.ZERO
	for point: Vector2 in outline:
		center += point / float(outline.size())
	for i: int in outline.size():
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % outline.size()]
		_add(center, a + center.direction_to(a) * OUTLINE, b + center.direction_to(b) * OUTLINE, INK)
	for i: int in outline.size():
		_add(center, outline[i], outline[(i + 1) % outline.size()], color)


func _add(a: Vector2, b: Vector2, c: Vector2, color: Color) -> void:
	_points.append_array(PackedVector2Array([a, b, c]))
	_colors.append_array(PackedColorArray([color, color, color]))


func _line(points: PackedVector2Array, half: float, color: Color) -> void:
	for i: int in points.size() - 1:
		var side: Vector2 = points[i].direction_to(points[i + 1]).orthogonal() * half
		_add(points[i] - side, points[i] + side, points[i + 1] + side, color)
		_add(points[i] - side, points[i + 1] + side, points[i + 1] - side, color)


func _dot(at: Vector2, radius: float, color: Color) -> void:
	for i: int in 10:
		_add(at, at + Vector2.from_angle(TAU * float(i) / 10.0) * radius, at + Vector2.from_angle(TAU * float(i + 1) / 10.0) * radius, color)


func _draw_part(mod: OverclockResource, size: float, spread: float, color: Color) -> void:
	match mod.id:
		&"kinetic_overclock":
			# A second, longer barrel under the nose.
			_shape([Vector2(8, -4.5), Vector2(25, -3), Vector2(29, 0), Vector2(25, 3), Vector2(8, 4.5)], size, Vector2(4.0 * spread, 0.0), color)
		&"splitter_rounds":
			for side: float in [-1.0, 1.0]:
				_shape([Vector2(0, -2.5), Vector2(15, -1.5), Vector2(15, 1.5), Vector2(0, 2.5)], size, Vector2(3.0, 11.0 * side * spread), color, 0.16 * side)
		&"chain_arc":
			for side: float in [-1.0, 1.0]:
				_shape([Vector2(-3, 0), Vector2(7, -3), Vector2(13, 0), Vector2(7, 3)], size, Vector2(-7.0, 17.0 * side * spread), color, 0.25 * side)
			if fmod(_time, 0.28) < 0.16:
				_spark(Vector2(6.0, -17.0), Vector2(6.0, 17.0), color)
		&"live_wire":
			for side: float in [-1.0, 1.0]:
				_tail(Vector2(-9.0, 7.0 * side * spread), 24.0 * size, side, color)
		&"wildfire":
			for i: int in 3:
				var flicker: float = 0.75 + 0.35 * sin(_time * 31.0 + float(i) * 2.1)
				var length: float = (26.0 if i == 1 else 17.0) * size * flicker
				_shape([Vector2(0, -4), Vector2(-length, 0), Vector2(0, 4)], 1.0, Vector2(-8.0 * spread, 7.0 * float(i - 1)), JuiceManager.COLOR_FIRE if i == 1 else color)
		&"starburst":
			# Short muzzles all the way around the hull.
			for i: int in 8:
				var turn: float = TAU * (float(i) + 0.5) / 8.0
				_shape([Vector2(0, -2.6), Vector2(9, 0), Vector2(0, 2.6)], size, Vector2.from_angle(turn) * 19.0 * spread, color, turn)
		&"volatile_shells":
			for side: float in [-1.0, 1.0]:
				_shape([Vector2(-7, -3.5), Vector2(4, -3.5), Vector2(8, 0), Vector2(4, 3.5), Vector2(-7, 3.5)], size, Vector2(2.0, 15.0 * side * spread), color)
		&"shrapnel_burst":
			_saw(Vector2(-14.0 * spread, 0.0), 10.0 * size, color, OverclockFusion.is_active(&"buzzsaw"))
		&"thunderclap":
			_pips(mod, 27.0 * spread, size, color, 1.0)
		&"wrecking_ball":
			_ball(mod, 38.0 * spread, size, color)


func _shape(points: Array[Vector2], size: float, at: Vector2, color: Color, turn: float = 0.0) -> void:
	var outline := PackedVector2Array()
	var xform := Transform2D(turn, Vector2(size, size), 0.0, at)
	for point: Vector2 in points:
		outline.append(xform * point)
	_fill(outline, color)


func _spark(from: Vector2, to: Vector2, color: Color) -> void:
	var points := PackedVector2Array([from])
	for i: int in range(1, 5):
		points.append(from.lerp(to, float(i) / 5.0) + Vector2(sin(_time * 90.0 + float(i) * 2.4) * 6.0 + 7.0, 0.0))
	points.append(to)
	_line(points, 1.6, color)
	_line(points, 0.7, Color.WHITE)


func _tail(from: Vector2, length: float, side: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i: int in 6:
		var along: float = float(i) / 5.0
		points.append(from + Vector2(-length * along, sin(_time * 13.0 + along * 5.0) * 5.0 * along * side))
	_line(points, 2.4, INK)
	_line(points, 1.3, color)
	_dot(points[5], 3.0, Color.WHITE)


func _saw(at: Vector2, radius: float, color: Color, spinning: bool) -> void:
	var blade := PackedVector2Array()
	var turn: float = _time * (19.0 if spinning else 3.0)
	for i: int in 16:
		blade.append(at + Vector2.from_angle(turn + TAU * float(i) / 16.0) * radius * (1.0 if i % 2 == 0 else 0.68))
	_fill(blade, color)


## One light per step toward the next strike. All of them burn white just before it lands.
func _pips(mod: OverclockResource, radius: float, size: float, color: Color, turn_speed: float) -> void:
	const COUNT: int = 6
	var lit: int = int(ceilf(mod.get_charge() * float(COUNT)))
	for i: int in COUNT:
		var at: Vector2 = Vector2.from_angle(_time * turn_speed + TAU * float(i) / float(COUNT) - global_rotation) * radius
		var is_lit: bool = i < lit
		var half: float = (4.2 if is_lit else 2.2) * size
		var tone: Color = color.darkened(0.45) if not is_lit else (Color.WHITE if lit == COUNT else color)
		_shape([Vector2(half, 0), Vector2(0, half), Vector2(-half, 0), Vector2(0, -half)], 1.0, at, tone)


## A ball on an invisible chain. It swells and swings faster as the next launch nears.
func _ball(mod: OverclockResource, radius: float, size: float, color: Color) -> void:
	var charge: float = mod.get_charge()
	var at: Vector2 = Vector2.from_angle(_time * lerpf(1.6, 5.5, charge) - global_rotation) * radius
	var core: float = lerpf(4.0, 7.5, charge) * size
	var spikes := PackedVector2Array()
	for i: int in 14:
		spikes.append(at + Vector2.from_angle(_time * 4.0 + TAU * float(i) / 14.0) * core * (1.6 if i % 2 == 0 else 0.95))
	_fill(spikes, Color.WHITE)
	_dot(at, core, color)
