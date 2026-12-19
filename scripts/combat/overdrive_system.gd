class_name OverdriveSystem
extends Node
## Manages the Overdrive multiplier (1.0x-5.0x), tier progression, speed bonus,
## combat gains, hit penalty, decay timer, and cross-floor carry-over (GDD §4.4, Issue #06).

const GROUP_NAME: StringName = &"overdrive_system"

const MIN_MULTIPLIER: float = 1.0
const MAX_MULTIPLIER: float = 5.0

const SWARMER_KILL_GAIN: float = 0.10
const SPECIAL_KILL_GAIN: float = 0.35
const ACTIVE_RELOAD_HIT_GAIN: float = 0.50
const PERFECT_PARRY_GAIN: float = 0.75
const DAMAGE_TIER_DROP: float = 1.0

const TIER_NAMES: Array[StringName] = [
	&"Cold",
	&"Warm",
	&"Charged",
	&"Surge",
	&"OVERDRIVE",
]

const MOVE_SPEED_BONUSES: Array[float] = [0.0, 0.04, 0.08, 0.12, 0.15]
const SPECIAL_ARCHETYPES: Array[StringName] = [&"pouncer", &"spitter", &"bulwark"]

@export_group("Decay")
@export var decay_delay: float = 3.5
@export var decay_rate_per_sec: float = 0.35

var multiplier: float = MIN_MULTIPLIER

var _time_since_combat: float = 0.0
var _is_paused: bool = false


func _ready() -> void:
	add_to_group(GROUP_NAME)
	RunState.overdrive_multiplier = multiplier
	_connect_signals()


func _physics_process(delta: float) -> void:
	if _is_paused or multiplier <= MIN_MULTIPLIER:
		return

	_time_since_combat += delta
	if _time_since_combat >= decay_delay:
		set_multiplier(multiplier - decay_rate_per_sec * delta)


func get_multiplier() -> float:
	return multiplier


func get_tier() -> int:
	return clampi(int(floor(multiplier)), 1, 5)


func get_tier_name() -> StringName:
	return TIER_NAMES[get_tier() - 1]


func get_move_speed_bonus() -> float:
	return MOVE_SPEED_BONUSES[get_tier() - 1]


func get_decay_timer() -> float:
	return _time_since_combat


func is_decaying() -> bool:
	return not _is_paused and multiplier > MIN_MULTIPLIER and _time_since_combat >= decay_delay


func add_overdrive(delta_mult: float, reset_decay: bool = true) -> void:
	if reset_decay:
		_time_since_combat = 0.0
	set_multiplier(multiplier + delta_mult, false)


func drop_tier(tiers: float = 1.0) -> void:
	if tiers <= 0.0:
		return
	set_multiplier(multiplier - tiers, false)


func set_multiplier(new_multiplier: float, emit_if_unchanged: bool = false) -> void:
	var clamped: float = clampf(new_multiplier, MIN_MULTIPLIER, MAX_MULTIPLIER)
	var changed: bool = clamped != multiplier
	multiplier = clamped
	if multiplier <= MIN_MULTIPLIER:
		_time_since_combat = 0.0
	RunState.overdrive_multiplier = multiplier
	if changed or emit_if_unchanged:
		EventBus.overdrive_changed.emit(multiplier, get_tier())


func notify_damage_dealt() -> void:
	_time_since_combat = 0.0


func reset() -> void:
	_is_paused = false
	_time_since_combat = 0.0
	set_multiplier(MIN_MULTIPLIER, true)


func _connect_signals() -> void:
	if not EventBus.enemy_died.is_connected(_on_enemy_died):
		EventBus.enemy_died.connect(_on_enemy_died)
	if not EventBus.active_reload_triggered.is_connected(_on_active_reload_triggered):
		EventBus.active_reload_triggered.connect(_on_active_reload_triggered)
	if not EventBus.parry_landed.is_connected(_on_parry_landed):
		EventBus.parry_landed.connect(_on_parry_landed)
	if not EventBus.player_damaged.is_connected(_on_player_damaged):
		EventBus.player_damaged.connect(_on_player_damaged)
	if not EventBus.player_died.is_connected(_on_player_died):
		EventBus.player_died.connect(_on_player_died)
	if not EventBus.run_started.is_connected(_on_run_started):
		EventBus.run_started.connect(_on_run_started)
	if not EventBus.floor_descended.is_connected(_on_floor_descended):
		EventBus.floor_descended.connect(_on_floor_descended)


func _on_enemy_died(enemy: Node, archetype: StringName, _position: Vector2, _base_points: int) -> void:
	var is_special: bool = archetype in SPECIAL_ARCHETYPES
	if not is_special and enemy != null and is_instance_valid(enemy):
		var raw_special: Variant = enemy.get("is_special")
		if raw_special is bool and raw_special:
			is_special = true
	var gain: float = SPECIAL_KILL_GAIN if is_special else SWARMER_KILL_GAIN
	add_overdrive(gain, true)


func _on_active_reload_triggered(result: StringName) -> void:
	if result == &"hit":
		add_overdrive(ACTIVE_RELOAD_HIT_GAIN, true)


func _on_parry_landed(_position: Vector2, _direction: Vector2, _parried_target: Node) -> void:
	add_overdrive(PERFECT_PARRY_GAIN, true)


func _on_player_damaged(_amount: float, _current_hp: float, _max_hp: float, _source_position: Vector2) -> void:
	_time_since_combat = 0.0
	drop_tier(DAMAGE_TIER_DROP)


func _on_player_died() -> void:
	_is_paused = true


func _on_run_started(_run_seed: int, _is_daily: bool) -> void:
	reset()


func _on_floor_descended(_new_floor: int) -> void:
	_time_since_combat = 0.0
