class_name AIDirector
extends Node
## Condition-driven AI Director (#12, GDD §7).
## Scores player stress every 0.5s, paces BUILD_UP -> PEAK_HORDE -> RELAX, and picks
## Specials that counter how the player is currently behaving.

enum PacingState {
	BUILD_UP,
	PEAK_HORDE,
	RELAX,
	CRESCENDO,
}

const GROUP_NAME: StringName = &"ai_director"
const DIRECTOR_RNG_SALT: int = 0x0D13EC7
const STATE_NAMES: Dictionary = {
	PacingState.BUILD_UP: &"BUILD_UP",
	PacingState.PEAK_HORDE: &"PEAK_HORDE",
	PacingState.RELAX: &"RELAX",
	PacingState.CRESCENDO: &"CRESCENDO",
}

const THREAT_COSTS: Dictionary = {
	&"swarmer": 2.5,
	&"pouncer": 20.0,
	&"spitter": 20.0,
	&"bulwark": 35.0,
}
const SPECIALS: Array[StringName] = [&"pouncer", &"spitter", &"bulwark"]
const SPECIAL_BASE_WEIGHT: float = 1.0
const SPECIAL_COUNTER_WEIGHT: float = 8.0
const LOW_STRESS: float = 0.35

const NEARBY_RADIUS: float = 280.0
const NEARBY_THREAT_FULL: float = 20.0
const SPECIAL_THREAT_WEIGHT: float = 2.5
const RECENT_DAMAGE_FULL: float = 50.0

const MIN_SPAWN_DISTANCE: float = 420.0
const SPAWN_JITTER: float = 26.0
## A pack this big also pours in from a third entrance.
const THIRD_ENTRANCE_PACK: int = 20
const SPAWN_STAGGER: float = 0.035

@export var eval_interval: float = 0.5
@export var relax_duration: float = 4.5
@export var peak_enter_stress_threshold: float = 0.70
@export var peak_exit_stress_threshold: float = 0.85

@export_group("Pacing")
@export var max_alive_enemies: int = 110
@export var build_up_duration: float = 12.0
@export var trickle_interval: float = 3.5
@export var trickle_pack_size: int = 5
@export var horde_interval: float = 1.6
@export var horde_pack_min: int = 12
@export var horde_pack_max: int = 20
@export var special_chance: float = 0.45
@export var crescendo_interval: float = 2.0
## Share of the floor's threat budget regained per second while an objective is active.
@export var crescendo_regen: float = 0.07

@export_group("Floor Ramp")
## Floor on which pacing reaches full intensity. Floor 1 always uses the base values above.
@export var ramp_end_floor: int = 10
@export var ramp_interval_scale: float = 0.6
@export var ramp_trickle_bonus: int = 10
## Hordes on the ramp's last floor are this many times larger than on floor 1.
@export var ramp_horde_scale: float = 2.2
@export var ramp_special_chance: float = 0.8

@export_group("Enemy Scenes")
@export var enemy_scenes: Dictionary[StringName, PackedScene] = {
	&"swarmer": preload("res://scenes/enemies/swarmer.tscn"),
	&"pouncer": preload("res://scenes/enemies/pouncer.tscn"),
	&"spitter": preload("res://scenes/enemies/spitter.tscn"),
	&"bulwark": preload("res://scenes/enemies/bulwark.tscn"),
}

var current_state: PacingState = PacingState.BUILD_UP
var stress_score: float = 0.0
var threat_budget: float = 100.0
var special_spawn_cap: int = 2
var floor_index: int = 1
var telemetry: PlayerTelemetry = PlayerTelemetry.new()

var _arena_data: ArenaData = null
var _rng: RandomNumberGenerator = null
var _active: bool = false
var _eval_timer: float = 0.0
var _state_timer: float = 0.0
var _wave_timer: float = 0.0
var _budget_remaining: float = 0.0
var _spawn_queue: Array[Dictionary] = []
var _spawn_timer: float = 0.0
var _last_snapshot: Dictionary = {}


func _ready() -> void:
	add_to_group(GROUP_NAME)
	EventBus.enemy_died.connect(_on_enemy_died)
	EventBus.player_damaged.connect(_on_player_damaged)
	EventBus.player_died.connect(stop)
	EventBus.floor_descended.connect(_on_floor_descended)
	EventBus.run_started.connect(_on_run_started)
	EventBus.objective_activated.connect(_on_objective_activated)
	EventBus.objective_completed.connect(_on_objective_completed)


func configure_for_floor(arena_data: ArenaData, new_floor_index: int, rng: RandomNumberGenerator) -> void:
	_arena_data = arena_data
	floor_index = maxi(new_floor_index, 1)
	_rng = rng
	threat_budget = RunState.get_threat_budget(floor_index)
	special_spawn_cap = RunState.get_special_spawn_cap(floor_index)
	telemetry.clear()
	_spawn_queue.clear()
	stress_score = 0.0
	_eval_timer = eval_interval
	_active = true
	set_state(PacingState.BUILD_UP)


func stop() -> void:
	_active = false
	_spawn_queue.clear()


func clear_enemies() -> void:
	_spawn_queue.clear()
	for enemy: Node in get_tree().get_nodes_in_group(EnemyBase.GROUP_NAME):
		enemy.queue_free()


func _physics_process(delta: float) -> void:
	if not _active:
		return
	telemetry.advance(delta)
	_eval_timer -= delta
	if _eval_timer <= 0.0:
		_eval_timer += eval_interval
		_evaluate_player()
	_update_pacing(delta)
	_flush_spawn_queue(delta)


# ==============================================================================
# Stress & telemetry
# ==============================================================================

func evaluate_stress(
	hp_ratio: float,
	recent_dmg_ratio: float,
	nearby_threat_ratio: float,
	ammo_ratio: float
) -> float:
	var s: float = (
		0.35 * (1.0 - clampf(hp_ratio, 0.0, 1.0))
		+ 0.25 * clampf(recent_dmg_ratio, 0.0, 1.0)
		+ 0.25 * clampf(nearby_threat_ratio, 0.0, 1.0)
		+ 0.15 * (1.0 - clampf(ammo_ratio, 0.0, 1.0))
	)
	stress_score = clampf(s, 0.0, 1.0)
	return stress_score


func _evaluate_player() -> void:
	var player := _get_player()
	if player == null or player.is_dead:
		return
	telemetry.record_position(player.global_position)
	evaluate_stress(
		player.get_hp_ratio(),
		telemetry.get_recent_damage() / RECENT_DAMAGE_FULL,
		_get_nearby_threat(player.global_position) / NEARBY_THREAT_FULL,
		player.get_ammo_ratio()
	)
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	_last_snapshot = telemetry.build_snapshot(PlayerTelemetry.is_chokepoint(space, player.global_position))


func _get_nearby_threat(origin: Vector2) -> float:
	var threat: float = 0.0
	for enemy: EnemyBase in CombatUtils.get_enemies_in_radius(get_tree(), origin, NEARBY_RADIUS):
		threat += SPECIAL_THREAT_WEIGHT if enemy.is_special else 1.0
	return threat


func _get_player() -> Player:
	return get_tree().get_first_node_in_group(&"player") as Player


# ==============================================================================
# Pacing state machine
# ==============================================================================

func set_state(new_state: PacingState) -> void:
	current_state = new_state
	_state_timer = 0.0
	_wave_timer = 0.0
	match new_state:
		PacingState.BUILD_UP:
			_wave_timer = trickle_interval * 0.5
		PacingState.PEAK_HORDE, PacingState.CRESCENDO:
			_budget_remaining = threat_budget
		PacingState.RELAX:
			_spawn_queue.clear()
	var state_name: StringName = STATE_NAMES.get(new_state, &"BUILD_UP")
	EventBus.director_state_changed.emit(state_name, stress_score)


func enter_crescendo() -> void:
	set_state(PacingState.CRESCENDO)


## 0.0 on floor 1, rising evenly to 1.0 on `ramp_end_floor`.
func get_intensity() -> float:
	return clampf(float(floor_index - 1) / float(maxi(ramp_end_floor - 1, 1)), 0.0, 1.0)


func _ramped_interval(base_seconds: float) -> float:
	return base_seconds * lerpf(1.0, ramp_interval_scale, get_intensity())


func _update_pacing(delta: float) -> void:
	_state_timer += delta
	_wave_timer -= delta
	match current_state:
		PacingState.BUILD_UP:
			if _wave_timer <= 0.0:
				_wave_timer = _ramped_interval(trickle_interval)
				_queue_pack(trickle_pack_size + roundi(ramp_trickle_bonus * get_intensity()))
			if _state_timer >= _ramped_interval(build_up_duration) and stress_score < peak_enter_stress_threshold:
				set_state(PacingState.PEAK_HORDE)
		PacingState.PEAK_HORDE:
			if stress_score > peak_exit_stress_threshold or _budget_remaining < THREAT_COSTS[&"swarmer"]:
				set_state(PacingState.RELAX)
			elif _wave_timer <= 0.0:
				_wave_timer = _ramped_interval(horde_interval)
				_spend_horde_budget()
		PacingState.RELAX:
			if _state_timer >= relax_duration:
				set_state(PacingState.BUILD_UP)
		PacingState.CRESCENDO:
			# The surge ignores stress and only ends when the objective is cleared.
			_budget_remaining = minf(_budget_remaining + threat_budget * crescendo_regen * delta, threat_budget)
			if _wave_timer <= 0.0:
				_wave_timer = _ramped_interval(crescendo_interval)
				_spend_horde_budget()


func _spend_horde_budget() -> void:
	if _count_specials() < special_spawn_cap and _roll() < lerpf(special_chance, maxf(ramp_special_chance, special_chance), get_intensity()):
		var special: StringName = select_special_archetype(_last_snapshot)
		if _budget_remaining >= THREAT_COSTS[special]:
			_budget_remaining -= THREAT_COSTS[special]
			_queue_spawn(special, _pick_spawn_point())
	var affordable: int = int(_budget_remaining / THREAT_COSTS[&"swarmer"])
	var queued: int = _queue_pack(mini(roundi(float(_roll_int(horde_pack_min, horde_pack_max)) * lerpf(1.0, ramp_horde_scale, get_intensity())), affordable))
	_budget_remaining -= float(queued) * THREAT_COSTS[&"swarmer"]


# ==============================================================================
# Special selection
# ==============================================================================

func get_special_weights(player_telemetry: Dictionary) -> Dictionary:
	var weights: Dictionary = {}
	for special: StringName in SPECIALS:
		weights[special] = SPECIAL_BASE_WEIGHT
	# Holding a chokepoint is a narrower kind of camping, so it wins when both are true.
	if player_telemetry.get("holding_chokepoint", false):
		weights[&"bulwark"] += SPECIAL_COUNTER_WEIGHT
	elif player_telemetry.get("is_camping", false):
		weights[&"spitter"] += SPECIAL_COUNTER_WEIGHT
	elif stress_score < LOW_STRESS and player_telemetry.get("is_kiting_fast", false):
		weights[&"pouncer"] += SPECIAL_COUNTER_WEIGHT
	return weights


func select_special_archetype(player_telemetry: Dictionary) -> StringName:
	var weights: Dictionary = get_special_weights(player_telemetry)
	var total: float = 0.0
	for special: StringName in SPECIALS:
		total += float(weights[special])
	var pick: float = _roll() * total
	for special: StringName in SPECIALS:
		pick -= float(weights[special])
		if pick < 0.0:
			return special
	return SPECIALS[-1]


# ==============================================================================
# Spawning
# ==============================================================================

func request_spawn(archetype: StringName, spawn_position: Vector2) -> Node:
	var scene: PackedScene = enemy_scenes.get(archetype) as PackedScene
	if scene == null or get_parent() == null:
		return null
	var enemy := scene.instantiate() as EnemyBase
	enemy.position = spawn_position
	get_parent().add_child(enemy)
	enemy.apply_floor_scaling(RunState.get_enemy_hp_multiplier(floor_index))
	enemy.damage_multiplier = RunState.get_enemy_damage_multiplier(floor_index)
	EventBus.enemy_spawned.emit(enemy, archetype)
	return enemy


func _queue_pack(size: int) -> int:
	var room: int = max_alive_enemies - _count_alive() - _spawn_queue.size()
	var count: int = clampi(size, 0, maxi(room, 0))
	# Larger packs split across entrances so the player is flanked, not funneled.
	var entrances: Array[Vector2] = [_pick_spawn_point()]
	if count >= horde_pack_min:
		entrances.append(_pick_spawn_point(entrances[0]))
	if count >= THIRD_ENTRANCE_PACK:
		entrances.append(_pick_spawn_point(entrances[1]))
	for i: int in count:
		_queue_spawn(&"swarmer", entrances[i % entrances.size()])
	return count


func _queue_spawn(archetype: StringName, origin: Vector2) -> void:
	var jitter := Vector2(_roll() * 2.0 - 1.0, _roll() * 2.0 - 1.0) * SPAWN_JITTER
	_spawn_queue.append({"archetype": archetype, "position": origin + jitter})


func _flush_spawn_queue(delta: float) -> void:
	_spawn_timer = maxf(_spawn_timer - delta, 0.0)
	if _spawn_queue.is_empty() or _spawn_timer > 0.0:
		return
	_spawn_timer = SPAWN_STAGGER
	var next: Dictionary = _spawn_queue.pop_front()
	request_spawn(next["archetype"], next["position"])


## Random entrance away from the player. Falls back to the farthest one.
func _pick_spawn_point(avoid: Vector2 = Vector2.INF) -> Vector2:
	if _arena_data == null or _arena_data.spawn_points.is_empty():
		return Vector2.ZERO
	var player := _get_player()
	var origin: Vector2 = player.global_position if player != null else _arena_data.player_spawn_point
	var farthest: Vector2 = _arena_data.spawn_points[0]
	var candidates: Array[Vector2] = []
	for point: Vector2 in _arena_data.spawn_points:
		if point.distance_to(origin) > farthest.distance_to(origin):
			farthest = point
		if point != avoid and point.distance_to(origin) >= MIN_SPAWN_DISTANCE:
			candidates.append(point)
	if candidates.is_empty():
		return farthest
	return candidates[_roll_int(0, candidates.size() - 1)]


func _count_alive() -> int:
	return get_tree().get_node_count_in_group(EnemyBase.GROUP_NAME)


func _count_specials() -> int:
	var count: int = 0
	for node: Node in get_tree().get_nodes_in_group(EnemyBase.GROUP_NAME):
		var enemy := node as EnemyBase
		if enemy != null and enemy.is_special and not enemy.is_dead:
			count += 1
	for queued: Dictionary in _spawn_queue:
		if queued["archetype"] in SPECIALS:
			count += 1
	return count


func _roll() -> float:
	return _rng.randf() if _rng != null else 0.0


func _roll_int(from: int, to: int) -> int:
	return _rng.randi_range(from, to) if _rng != null else from


func get_debug_info() -> Dictionary:
	var behavior: String = "roaming"
	for flag: String in ["holding_chokepoint", "is_camping", "is_kiting_fast"]:
		if _last_snapshot.get(flag, false):
			behavior = flag
			break
	return {
		"state": STATE_NAMES[current_state],
		"state_time": _state_timer,
		"stress": stress_score,
		"budget": threat_budget,
		"budget_remaining": _budget_remaining,
		"alive": _count_alive(),
		"specials": _count_specials(),
		"special_cap": special_spawn_cap,
		"behavior": behavior,
	}


# ==============================================================================
# EventBus
# ==============================================================================

func _on_enemy_died(_enemy: Node, _archetype: StringName, _position: Vector2, _base_points: int) -> void:
	telemetry.record_kill()


func _on_player_damaged(amount: float, _current_hp: float, _max_hp: float, _source: Vector2) -> void:
	telemetry.record_damage(amount)


func _on_objective_activated(_type: StringName, _position: Vector2) -> void:
	if _active:
		enter_crescendo()


func _on_objective_completed(_type: StringName) -> void:
	if _active and current_state == PacingState.CRESCENDO:
		set_state(PacingState.RELAX)


func _on_floor_descended(_new_floor: int) -> void:
	stop()
	clear_enemies()


func _on_run_started(_run_seed: int, _is_daily: bool) -> void:
	stop()
	clear_enemies()
