class_name AIDirector
extends Node
## Condition-driven AI Director contract (Slice 0 #03).
## Pacing state machine & telemetry selection land in #12; CRESCENDO & floor scaling in #16.

enum PacingState {
	BUILD_UP,
	PEAK_HORDE,
	RELAX,
	CRESCENDO,
}

const STATE_NAMES: Dictionary = {
	PacingState.BUILD_UP: &"BUILD_UP",
	PacingState.PEAK_HORDE: &"PEAK_HORDE",
	PacingState.RELAX: &"RELAX",
	PacingState.CRESCENDO: &"CRESCENDO",
}

@export var eval_interval: float = 0.5
@export var relax_duration: float = 4.5
@export var peak_enter_stress_threshold: float = 0.70
@export var peak_exit_stress_threshold: float = 0.85

var current_state: PacingState = PacingState.BUILD_UP
var stress_score: float = 0.0
var threat_budget: float = 100.0
var special_spawn_cap: int = 2
var floor_index: int = 1

var _arena_data: ArenaData = null
var _rng: RandomNumberGenerator = null


func configure_for_floor(arena_data: ArenaData, new_floor_index: int, rng: RandomNumberGenerator) -> void:
	_arena_data = arena_data
	floor_index = maxi(new_floor_index, 1)
	_rng = rng
	threat_budget = RunState.get_threat_budget(floor_index)
	special_spawn_cap = RunState.get_special_spawn_cap(floor_index)
	set_state(PacingState.BUILD_UP)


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


func set_state(new_state: PacingState) -> void:
	current_state = new_state
	var state_name: StringName = STATE_NAMES.get(new_state, &"BUILD_UP")
	EventBus.director_state_changed.emit(state_name, stress_score)


func enter_crescendo() -> void:
	set_state(PacingState.CRESCENDO)


func select_special_archetype(player_telemetry: Dictionary) -> StringName:
	if player_telemetry.get("is_camping", false):
		return &"spitter"
	if player_telemetry.get("holding_chokepoint", false):
		return &"bulwark"
	if stress_score < 0.35 and player_telemetry.get("is_kiting_fast", false):
		return &"pouncer"
	return &"pouncer"


func request_spawn(_archetype: StringName, _spawn_position: Vector2) -> Node:
	# Implemented in Slice 2 (#12) once enemy scenes (#07, #11) are registered.
	return null
