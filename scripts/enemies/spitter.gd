class_name Spitter
extends EnemyBase
## Keeps its distance, charges a glowing core for 0.6s, then lobs an acid orb (#11).
## A blast or stun cancels the charge.

enum State { REPOSITION, CHARGE, RECOVER }

const CHARGE_DURATION: float = 0.6
const RECOVER_DURATION: float = 1.9
const MIN_RANGE: float = 240.0
const MAX_RANGE: float = 400.0
## Killed with a full sac, it takes its neighbors along.
const SAC_RADIUS: float = 110.0
const SAC_DAMAGE: float = 40.0
## How often being shot makes it change direction.
const DODGE_COOLDOWN: float = 0.6
const CORE_IDLE_COLOR: Color = Color(0.2, 0.42, 0.02, 1.0)
const CORE_HOT_COLOR: Color = Color(1.0, 1.0, 1.0, 1.0)

@export var orb_scene: PackedScene = preload("res://scenes/combat/acid_orb.tscn")
@export var orb_speed: float = 400.0
@export var orb_damage: float = 14.0

var _state: State = State.REPOSITION
var _state_timer: float = 0.0
var _strafe_sign: float = 1.0
var _pulse: float = 0.0
var _dodge_timer: float = 0.0

@onready var _core: Polygon2D = $Visual/Core


func _ready() -> void:
	archetype = &"spitter"
	is_special = true
	base_points = 75
	base_hp = 65.0
	move_speed = 135.0
	super._ready()
	_strafe_sign = 1.0 if get_instance_id() % 2 == 0 else -1.0
	_enter_state(State.REPOSITION)


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	if stun_timer > 0.0 or knocked_timer > 0.0:
		if _state == State.CHARGE:
			_enter_state(State.RECOVER)
	else:
		_update_state(delta)
	_dodge_timer = maxf(_dodge_timer - delta, 0.0)
	_update_core(delta)
	super._physics_process(delta)


func _update_state(delta: float) -> void:
	_state_timer = maxf(_state_timer - delta, 0.0)
	var player := _get_player()
	match _state:
		State.REPOSITION:
			if player != null and not player.is_dead and _can_start_charge(player.global_position):
				_enter_state(State.CHARGE)
		State.CHARGE:
			if _state_timer <= 0.0:
				_fire()
				_enter_state(State.RECOVER)
		State.RECOVER:
			if _state_timer <= 0.0:
				_strafe_sign = -_strafe_sign
				_enter_state(State.REPOSITION)


func _can_start_charge(player_position: Vector2) -> bool:
	return (
		spawn_grace_timer <= 0.0
		and global_position.distance_to(player_position) <= MAX_RANGE
		and is_in_player_view(player_position)
		and has_line_of_sight(player_position)
	)


func _enter_state(new_state: State) -> void:
	_state = new_state
	match new_state:
		State.REPOSITION:
			_state_timer = 0.0
		State.CHARGE:
			_state_timer = CHARGE_DURATION
			EventBus.enemy_telegraph_started.emit(self, archetype, CHARGE_DURATION)
		State.RECOVER:
			_state_timer = RECOVER_DURATION


func _fire() -> void:
	var player := _get_player()
	if player == null or orb_scene == null or get_parent() == null:
		return
	var orb := orb_scene.instantiate() as AcidOrb
	get_parent().add_child(orb)
	orb.global_position = global_position
	orb.launch_at(player.global_position, orb_speed, orb_damage * damage_multiplier)


func _on_shot(_direction: Vector2, _side: float) -> void:
	if _dodge_timer <= 0.0:
		_dodge_timer = DODGE_COOLDOWN
		_strafe_sign = -_strafe_sign


func die() -> void:
	if is_dead:
		return
	var sac_is_full: bool = _state == State.CHARGE
	super.die()
	if sac_is_full:
		EventBus.trick_shot.emit(&"sac_burst", global_position)
		JuiceManager.trigger_blast(global_position, SAC_RADIUS, JuiceManager.COLOR_ACID)
		CombatUtils.explode(get_tree(), global_position, SAC_RADIUS, SAC_DAMAGE * damage_multiplier, 620.0, self)


func _compute_move_velocity(delta: float) -> Vector2:
	var player := _get_player()
	if player == null or _state == State.CHARGE:
		return Vector2.ZERO
	var dist: float = global_position.distance_to(player.global_position)
	var toward: Vector2 = _steer_toward(player.global_position, delta)
	if dist > MAX_RANGE or not _sees_target or not is_in_player_view(player.global_position):
		return toward * move_speed
	if dist < MIN_RANGE:
		return -toward * move_speed
	return toward.orthogonal() * _strafe_sign * move_speed * 0.6


func _update_core(delta: float) -> void:
	_pulse += delta * 4.0
	if _state == State.CHARGE:
		var t: float = 1.0 - _state_timer / CHARGE_DURATION
		_core.color = CORE_IDLE_COLOR.lerp(CORE_HOT_COLOR, t)
		_core.scale = Vector2.ONE * lerpf(1.0, 1.7, t)
	else:
		_core.color = CORE_IDLE_COLOR
		_core.scale = Vector2.ONE
	body_scale = 1.0 + sin(_pulse) * 0.06
