class_name ShoveSmear
extends Node2D
## Shove-Parry swing drawn as a few held poses, like a hand-drawn smear frame: a solid
## crescent that thins outward and breaks into slivers. Solid shapes only, no fading.

const POSE_DURATION: float = 0.036
const SEGMENTS: int = 20
## A full turn stops short of closing, so the crescent keeps its two pointed ends.
const MAX_HALF_ANGLE: float = 2.95
## Keeps the swing off the ship, which sits in the middle of it.
const MIN_INNER: float = 0.4
const INK: Color = Color(0.02, 0.027, 0.043)
const WHITE: Color = Color.WHITE
const CYAN: Color = Color(0.0, 0.960784, 1.0)

## Each pose: inner radius, outer radius (both relative to the shove radius), sliver count.
const POSES: Array[Vector3] = [
	Vector3(0.22, 0.94, 1),
	Vector3(0.58, 1.06, 1),
	Vector3(0.84, 1.13, 1),
	Vector3(1.0, 1.18, 5),
	Vector3(1.1, 1.2, 7),
]

var _age: float = 0.0
var _radius: float = 85.0
var _half_angle: float = 1.0
var _is_parry: bool = false


func _ready() -> void:
	top_level = true
	visible = false


func play(direction: Vector2, radius: float, arc_degrees: float, is_parry: bool) -> void:
	global_rotation = direction.angle()
	_radius = radius * (1.3 if is_parry else 1.0)
	_half_angle = minf(deg_to_rad(arc_degrees * 0.5), MAX_HALF_ANGLE)
	_is_parry = is_parry
	_age = 0.0
	visible = true
	_follow()
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_follow()
	var pose: int = int(_age / POSE_DURATION)
	# Scaled time, so hitstop holds the contact pose on screen.
	_age += delta
	var next: int = int(_age / POSE_DURATION)
	if next >= POSES.size():
		visible = false
	elif next != pose:
		queue_redraw()


func _follow() -> void:
	global_position = (get_parent() as Node2D).global_position


func _draw() -> void:
	var index: int = mini(int(_age / POSE_DURATION), POSES.size() - 1)
	var pose: Vector3 = POSES[index]
	pose.x = maxf(pose.x, MIN_INNER)
	if index < 3:
		_crescent(pose.x - 0.07, pose.y + 0.06, _half_angle + 0.07, INK)
	if _is_parry and index < 3:
		_crescent(pose.x, pose.y, _half_angle, CYAN)
		_crescent(lerpf(pose.x, pose.y, 0.45), pose.y, _half_angle * 0.94, WHITE)
	elif index < 2:
		# Cyan body with a white leading edge, so white contact stars still read on top of it.
		_crescent(pose.x, pose.y, _half_angle, CYAN)
		_crescent(lerpf(pose.x, pose.y, 0.78), pose.y, _half_angle * 0.96, WHITE)
	else:
		var slivers: int = int(pose.z * (2.0 if _half_angle > PI * 0.5 else 1.0)) if pose.z > 1.0 else 1
		var step: float = _half_angle * 2.0 / float(slivers)
		for i: int in slivers:
			var center: float = -_half_angle + step * (float(i) + 0.5)
			_crescent(pose.x, pose.y, step * (0.5 if slivers == 1 else 0.3), WHITE if _is_parry else CYAN, center)


## Thick in the middle, pointed at both ends.
func _crescent(inner: float, outer: float, half_angle: float, color: Color, center: float = 0.0) -> void:
	var points := PackedVector2Array()
	var segments: int = maxi(SEGMENTS, int(half_angle * 16.0))
	for i: int in segments + 1:
		points.append(Vector2.from_angle(center + lerpf(-half_angle, half_angle, float(i) / segments)) * outer * _radius)
	for i: int in range(segments - 1, 0, -1):
		var u: float = lerpf(-1.0, 1.0, float(i) / segments)
		var r: float = lerpf(outer, inner, pow(1.0 - u * u, 0.7))
		points.append(Vector2.from_angle(center + u * half_angle) * r * _radius)
	draw_colored_polygon(points, color)
