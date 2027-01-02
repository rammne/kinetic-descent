class_name Bulwark
extends EnemyBase
## Slow frontal tank. Its plate deflects bullets, its cyan rear core takes 2.5x damage,
## and it telegraphs a ground slam up close (#11, GDD §6).

enum State { ADVANCE, WINDUP, SLAM, RECOVER }

const FRONT_ARMOR_HALF_ANGLE: float = deg_to_rad(65.0)
const REAR_CORE_HALF_ANGLE: float = deg_to_rad(50.0)
const WEAKPOINT_MULTIPLIER: float = 2.5
const KNOCKBACK_RESISTANCE: float = 0.35
const TURN_SPEED: float = 1.9
## Shots the plate stops before it breaks off.
const PLATE_HITS: int = 16
const PLATE_BREAK_STUN: float = 1.3
## Without its plate it stops being careful.
const ENRAGED_SPEED: float = 1.7
const ENRAGED_TURN: float = 1.6
const SLAM_TRIGGER_RANGE: float = 70.0
const SLAM_RADIUS: float = 92.0
const WINDUP_DURATION: float = 0.6
# The shockwave hurts only when it finishes expanding, so there is time to step out of it.
const SLAM_DURATION: float = 0.18
const RECOVER_DURATION: float = 1.3
const SLAM_COLOR: Color = Color(0.541176, 0.168627, 0.886275, 0.9)

@export var slam_damage: float = 25.0

var facing: Vector2 = Vector2.RIGHT

var _state: State = State.ADVANCE
var _state_timer: float = 0.0
var _plate_hits_left: int = PLATE_HITS

@onready var _visual: Node2D = $Visual
@onready var _plate: Polygon2D = $Visual/ArmorPlate
@onready var _cracks: Array[Node] = $Visual/ArmorPlate.get_children()


func _ready() -> void:
	archetype = &"bulwark"
	is_special = true
	base_points = 150
	base_hp = 220.0
	move_speed = 110.0
	super._ready()
	var player := _get_player()
	if player != null:
		facing = global_position.direction_to(player.global_position)
	_enter_state(State.ADVANCE)


func get_hit_multiplier(hit_direction: Vector2) -> float:
	if hit_direction.length_squared() <= 0.0001:
		return 1.0
	var alignment: float = facing.dot(hit_direction.normalized())
	if has_plate() and alignment <= -cos(FRONT_ARMOR_HALF_ANGLE):
		return 0.0
	if alignment >= cos(REAR_CORE_HALF_ANGLE):
		return WEAKPOINT_MULTIPLIER
	return 1.0


func has_plate() -> bool:
	return _plate_hits_left > 0


func on_shot_deflected(direction: Vector2) -> void:
	if not has_plate():
		return
	_plate_hits_left -= 1
	react_to_hit(direction, 0.6)
	# Cracks appear one by one, so the break can be seen coming.
	var damage_ratio: float = 1.0 - float(_plate_hits_left) / float(PLATE_HITS)
	for i: int in _cracks.size():
		(_cracks[i] as CanvasItem).visible = damage_ratio >= float(i + 1) / float(_cracks.size() + 1)
	if not has_plate():
		_break_plate()


func _break_plate() -> void:
	stun_timer = maxf(stun_timer, PLATE_BREAK_STUN)
	_plate.visible = false
	JuiceManager.trigger_plate_break(_plate, facing)
	EventBus.trick_shot.emit(&"plate_break", global_position)


func apply_knockback(impulse: Vector2) -> void:
	super.apply_knockback(impulse * KNOCKBACK_RESISTANCE)


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	if stun_timer > 0.0 or knocked_timer > 0.0:
		if _state == State.WINDUP or _state == State.SLAM:
			_enter_state(State.RECOVER)
	else:
		_turn_toward_player(delta)
		_update_state(delta)
	_visual.rotation = facing.angle()
	queue_redraw()
	super._physics_process(delta)


func _turn_toward_player(delta: float) -> void:
	var player := _get_player()
	if player == null or _state != State.ADVANCE:
		return
	var target_angle: float = global_position.direction_to(player.global_position).angle()
	facing = Vector2.from_angle(rotate_toward(facing.angle(), target_angle, TURN_SPEED * (1.0 if has_plate() else ENRAGED_TURN) * delta))


func _update_state(delta: float) -> void:
	_state_timer = maxf(_state_timer - delta, 0.0)
	match _state:
		State.ADVANCE:
			var player := _get_player()
			if player != null and not player.is_dead and spawn_grace_timer <= 0.0:
				if global_position.distance_to(player.global_position) <= SLAM_TRIGGER_RANGE:
					_enter_state(State.WINDUP)
		State.WINDUP:
			if _state_timer <= 0.0:
				_enter_state(State.SLAM)
		State.SLAM:
			if _state_timer <= 0.0:
				_land_slam()
				_enter_state(State.RECOVER)
		State.RECOVER:
			if _state_timer <= 0.0:
				_enter_state(State.ADVANCE)


func _enter_state(new_state: State) -> void:
	_state = new_state
	_plate.color = Color.WHITE if new_state == State.WINDUP else Color(0.78, 0.68, 0.95, 1.0)
	match new_state:
		State.ADVANCE:
			_state_timer = 0.0
		State.WINDUP:
			_state_timer = WINDUP_DURATION
			EventBus.enemy_telegraph_started.emit(self, archetype, WINDUP_DURATION)
		State.SLAM:
			_state_timer = SLAM_DURATION
		State.RECOVER:
			_state_timer = RECOVER_DURATION


func _land_slam() -> void:
	JuiceManager.trigger_screen_shake(6.0)
	var player := _get_player()
	if player == null or not can_deal_damage():
		return
	if global_position.distance_to(player.global_position) <= SLAM_RADIUS:
		player.take_damage(slam_damage * damage_multiplier, global_position)


func _compute_move_velocity(delta: float) -> Vector2:
	var player := _get_player()
	if player == null or _state != State.ADVANCE:
		return Vector2.ZERO
	return _steer_toward(player.global_position, delta) * move_speed * (1.0 if has_plate() else ENRAGED_SPEED)


func _draw() -> void:
	if _state == State.WINDUP:
		var t: float = 1.0 - _state_timer / WINDUP_DURATION
		draw_arc(Vector2.ZERO, SLAM_RADIUS, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.15 + 0.35 * t), 2.0)
	elif _state == State.SLAM:
		var t: float = 1.0 - _state_timer / SLAM_DURATION
		draw_arc(Vector2.ZERO, lerpf(24.0, SLAM_RADIUS, t), 0.0, TAU, 32, SLAM_COLOR, 7.0)
