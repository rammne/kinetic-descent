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
## Shots it takes in mid-air before it drops out of the lunge.
const SWAT_HITS: int = 2
const SWAT_STUN: float = 1.4
const TUMBLE_REACH: float = 36.0

@export var lunge_damage: float = 20.0

@onready var _visual: Polygon2D = $Visual
@onready var _telegraph_line: Line2D = $TelegraphLine

var _state: State = State.STALK
var _state_timer: float = 0.0
var _aim_dir: Vector2 = Vector2.RIGHT
var _lunge_dir: Vector2 = Vector2.RIGHT
var _hit_this_lunge: bool = false
var _lunge_hits_taken: int = 0
var _is_tumbling: bool = false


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
	_update_tumble()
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
			_lunge_hits_taken = 0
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


func _on_shot(_direction: Vector2, _side: float) -> void:
	if _state != State.LUNGE:
		return
	_lunge_hits_taken += 1
	if _lunge_hits_taken >= SWAT_HITS:
		_swat()


## Shot out of the air: it crashes along its path and mows down the Swarmers in the way.
func _swat() -> void:
	_enter_state(State.RECOVER)
	stun_timer = SWAT_STUN
	_knockback_velocity = _lunge_dir * 560.0
	_spin = TOPPLE_SPIN
	_is_tumbling = true
	EventBus.trick_shot.emit(&"swat", global_position)


func _update_tumble() -> void:
	if not _is_tumbling:
		return
	if stun_timer <= 0.0 or _knockback_velocity.length_squared() < 10000.0:
		_is_tumbling = false
		return
	for enemy: EnemyBase in CombatUtils.get_enemies_in_radius(get_tree(), global_position, TUMBLE_REACH, self):
		if enemy.stun_timer <= 0.0:
			enemy.topple(global_position.direction_to(enemy.global_position) * 300.0, 0.8)


func die() -> void:
	if not is_dead and (_state == State.LUNGE or _is_tumbling):
		EventBus.trick_shot.emit(&"midair_kill", global_position)
	super.die()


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
