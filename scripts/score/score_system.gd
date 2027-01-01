class_name ScoreSystem
extends Node
## Scores the run (GDD §10) and submits the result when the player dies (#23).

const PARRY_BONUS: float = 100.0
const ACTIVE_RELOAD_BONUS: int = 50
const OBJECTIVE_BONUS: float = 500.0

var kills: int = 0
var parry_streak: int = 0
var best_parry_streak: int = 0
var duration: float = 0.0

var _running: bool = true


func _ready() -> void:
	EventBus.run_started.connect(_on_run_started)
	EventBus.enemy_died.connect(_on_enemy_died)
	EventBus.parry_landed.connect(_on_parry_landed)
	EventBus.active_reload_triggered.connect(_on_active_reload_triggered)
	EventBus.objective_completed.connect(_on_objective_completed)
	EventBus.player_damaged.connect(_on_player_damaged)
	EventBus.player_died.connect(_on_player_died)


func _physics_process(delta: float) -> void:
	if _running:
		duration += delta


static func kill_points(base_points: int, overdrive: float, floor_multiplier: float) -> int:
	return roundi(float(base_points) * overdrive * floor_multiplier)


func build_summary() -> Dictionary:
	return {
		"score": RunState.score,
		"floor": RunState.floor_index,
		"kills": kills,
		"best_parry_streak": best_parry_streak,
		"duration": snappedf(duration, 0.1),
		"seed": RunState.run_seed,
		"daily": RunState.is_daily_seed,
	}


func _add_score(points: int, reason: StringName) -> void:
	if not _running or points == 0:
		return
	RunState.score += points
	EventBus.score_changed.emit(RunState.score, points, reason)


func _on_enemy_died(_enemy: Node, _archetype: StringName, _position: Vector2, base_points: int) -> void:
	if not _running:
		return
	kills += 1
	_add_score(kill_points(base_points, RunState.overdrive_multiplier, RunState.get_floor_score_multiplier()), &"kill")


func _on_parry_landed(_position: Vector2, _direction: Vector2, _target: Node) -> void:
	parry_streak += 1
	best_parry_streak = maxi(best_parry_streak, parry_streak)
	_add_score(roundi(PARRY_BONUS * RunState.get_floor_score_multiplier()), &"parry")


func _on_active_reload_triggered(result: StringName) -> void:
	if result == &"hit":
		_add_score(ACTIVE_RELOAD_BONUS, &"active_reload")


func _on_objective_completed(_type: StringName) -> void:
	_add_score(roundi(OBJECTIVE_BONUS * RunState.get_floor_score_multiplier()), &"objective")


func _on_player_damaged(_amount: float, _current_hp: float, _max_hp: float, _source: Vector2) -> void:
	parry_streak = 0


func _on_player_died() -> void:
	if not _running:
		return
	_running = false
	var summary: Dictionary = build_summary()
	var mode: StringName = LeaderboardService.MODE_DAILY if RunState.is_daily_seed else LeaderboardService.MODE_ENDLESS
	LeaderboardService.submit_score(mode, summary)
	EventBus.run_ended.emit(summary)


func _on_run_started(_run_seed: int, _is_daily: bool) -> void:
	kills = 0
	parry_streak = 0
	best_parry_streak = 0
	duration = 0.0
	_running = true
