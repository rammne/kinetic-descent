class_name EdgeFrame
extends Control
## Hard-edged screen border: red teeth biting in from the side a hit came from,
## and corner brackets while the player holds the top Overdrive tier.

const TOOTH_SPACING: float = 46.0
const TOOTH_MAX_LENGTH: float = 76.0
const POSE_DURATION: float = 0.05
const BRACKET_LENGTH: float = 64.0
const BRACKET_WIDTH: float = 7.0
const COLOR_DAMAGE: Color = Color(0.93, 0.07, 0.22)
const COLOR_OVERDRIVE: Color = Color(1.0, 0.117647, 0.337255)

var _damage_direction: Vector2 = Vector2.ZERO
var _damage_age: float = 1.0
var _damage_duration: float = 0.3
var _overdrive: bool = false
var _time: float = 0.0
var _last_pose: int = -1


func show_damage(source_direction: Vector2, duration: float) -> void:
	_damage_direction = source_direction
	_damage_duration = duration
	_damage_age = 0.0
	queue_redraw()


func set_overdrive(active: bool) -> void:
	if active != _overdrive:
		_overdrive = active
		queue_redraw()


func clear() -> void:
	_damage_age = _damage_duration
	_overdrive = false
	queue_redraw()


func advance(real_delta: float) -> void:
	var was_hurt: bool = _damage_age < _damage_duration
	if not was_hurt and not _overdrive:
		return
	_damage_age = minf(_damage_age + real_delta, _damage_duration)
	_time += real_delta
	# Redrawn a few times per second on purpose: stepped poses, not smooth fades.
	var pose: int = int(_time / POSE_DURATION)
	if pose != _last_pose or (was_hurt and _damage_age >= _damage_duration):
		_last_pose = pose
		queue_redraw()


func _draw() -> void:
	if _damage_age < _damage_duration:
		var remaining: float = 1.0 - _damage_age / _damage_duration
		_draw_teeth(Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, size.x, remaining)
		_draw_teeth(Vector2(0.0, size.y), Vector2.RIGHT, Vector2.UP, size.x, remaining)
		_draw_teeth(Vector2.ZERO, Vector2.DOWN, Vector2.RIGHT, size.y, remaining)
		_draw_teeth(Vector2(size.x, 0.0), Vector2.DOWN, Vector2.LEFT, size.y, remaining)
	if _overdrive:
		_draw_brackets()


func _draw_teeth(origin: Vector2, along: Vector2, inward: Vector2, length: float, remaining: float) -> void:
	var facing: float = maxf(_damage_direction.dot(-inward), 0.0)
	var reach: float = TOOTH_MAX_LENGTH * (0.16 + 0.84 * facing) * remaining
	if reach < 1.0:
		return # too flat to triangulate
	var count: int = ceili(length / TOOTH_SPACING)
	for i: int in count:
		var jitter: float = fposmod(sin(float(i) * 91.7 + origin.x + origin.y + float(_last_pose / 2)) * 437.5, 1.0)
		var base: Vector2 = origin + along * float(i) * TOOTH_SPACING
		var tip: Vector2 = base + along * TOOTH_SPACING * lerpf(0.25, 0.75, jitter) + inward * reach * lerpf(0.35, 1.0, jitter)
		draw_colored_polygon(PackedVector2Array([base, base + along * TOOTH_SPACING, tip]), COLOR_DAMAGE)


func _draw_brackets() -> void:

	var arm: float = BRACKET_LENGTH + (10.0 if _last_pose % 8 < 2 else 0.0)
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var inward := Vector2(1.0 - 2.0 * corner.x, 1.0 - 2.0 * corner.y)
		var at: Vector2 = corner * size
		draw_rect(Rect2(at, Vector2(arm, BRACKET_WIDTH) * inward).abs(), COLOR_OVERDRIVE)
		draw_rect(Rect2(at, Vector2(BRACKET_WIDTH, arm) * inward).abs(), COLOR_OVERDRIVE)
