class_name Pouncer
extends EnemyBase
## Stalks the player, coils with a white laser-line telegraph, lunges, then recovers.
## The lunge direction locks when it starts, so a sidestep makes it miss. A blast or
## stun cancels a coil or lunge in progress (#07).

enum State { STALK, COIL, LUNGE, RECOVER }

const PROWL_RANGE: float = 220.0
const COIL_DURATION: float = 0.55
const LUNGE_SPEED: float = 680.0
const LUNGE_DURATION: float = 0.35
const RECOVER_DURATION: float = 0.8
const CONTACT_RADIUS: float = 30.0

@export var lunge_damage: float = 20.0

@onready var _visual: Polygon2D = $Visual
@onready var _telegraph_line: Line2D = $TelegraphLine

var _state: State = State.STALK
var _state_timer: float = 0.0
var _aim_dir: Vector2 = Vector2.RIGHT
var _lunge_dir: Vector2 = Vector2.RIGHT
var _hit_this_lunge: bool = false


func _ready() -> void:
	archetype = &"pouncer"
	is_special = true
	base_points = 75
	base_hp = 75.0
	move_speed = 210.0
	super._ready()
	_enter_state(State.STALK)


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	if stun_timer > 0.0 or knocked_timer > 0.0:
		if _state == State.COIL or _state == State.LUNGE:
			_enter_state(State.RECOVER)
	else:
		_update_state(delta)
	_try_lunge_hit()
	super._physics_process(delta)


func _update_state(delta: float) -> void:
	_state_timer = maxf(_state_timer - delta, 0.0)
	var player := _get_player()
	if player != null and (_state == State.STALK or _state == State.COIL):
		_aim_dir = global_position.direction_to(player.global_position)
		_visual.rotation = _aim_dir.angle()
		_telegraph_line.rotation = _aim_dir.angle()
	match _state:
		State.STALK:
			if player != null and spawn_grace_timer <= 0.0:
				if global_position.distance_to(player.global_position) <= PROWL_RANGE and has_line_of_sight(player.global_position):
					_enter_state(State.COIL)
		State.COIL:
			if _state_timer <= 0.0:
				_enter_state(State.LUNGE)
		State.LUNGE:
			if _state_timer <= 0.0:
				_enter_state(State.RECOVER)
		State.RECOVER:
			if _state_timer <= 0.0:
				_enter_state(State.STALK)


func _enter_state(new_state: State) -> void:
	_state = new_state
	_telegraph_line.visible = false
	match new_state:
		State.STALK:
			pass
		State.COIL:
			_state_timer = COIL_DURATION
			_telegraph_line.visible = true
			EventBus.enemy_telegraph_started.emit(self, archetype, COIL_DURATION)
		State.LUNGE:
			_state_timer = LUNGE_DURATION
			_lunge_dir = _aim_dir
			_hit_this_lunge = false
		State.RECOVER:
			_state_timer = RECOVER_DURATION


func _compute_move_velocity(delta: float) -> Vector2:
	match _state:
		State.STALK:
			var player := _get_player()
			if player == null:
				return Vector2.ZERO
			return _steer_toward(player.global_position, delta) * move_speed
		State.LUNGE:
			return _lunge_dir * LUNGE_SPEED
	return Vector2.ZERO


func _try_lunge_hit() -> void:
	if _state != State.LUNGE or _hit_this_lunge or not can_deal_damage():
		return
	var player := _get_player()
	if player == null:
		return
	if global_position.distance_to(player.global_position) > CONTACT_RADIUS:
		return
	_hit_this_lunge = true
	player.take_damage(lunge_damage * damage_multiplier, global_position)
