class_name ScoreSystem
extends Node
## Scores the run (GDD §10) and submits the result when the player dies (#23).

const ACTIVE_RELOAD_BONUS: int = 50
const OBJECTIVE_BONUS: float = 500.0
## Paid on top of the kill for punishing a Special at the right moment.
const TRICK_SHOT_POINTS: Dictionary = {
	&"swat": 30,
	&"midair_kill": 75,
	&"sac_burst": 50,
	&"plate_break": 50,
}

var kills: int = 0
var best_reload_streak: int = 0
var duration: float = 0.0

var _running: bool = true


func _ready() -> void:
	EventBus.run_started.connect(_on_run_started)
	EventBus.enemy_died.connect(_on_enemy_died)
	EventBus.active_reload_triggered.connect(_on_active_reload_triggered)
	EventBus.trick_shot.connect(_on_trick_shot)
	EventBus.objective_completed.connect(_on_objective_completed)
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
		"best_reload_streak": best_reload_streak,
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


func _on_active_reload_triggered(result: StringName) -> void:
	if result != &"hit":
		return
	best_reload_streak = maxi(best_reload_streak, RunState.reload_streak)
	_add_score(ACTIVE_RELOAD_BONUS, &"active_reload")


func _on_trick_shot(kind: StringName, _position: Vector2) -> void:
	_add_score(kill_points(TRICK_SHOT_POINTS[kind], RunState.overdrive_multiplier, RunState.get_floor_score_multiplier()), &"trick_shot")


func _on_objective_completed(_type: StringName) -> void:
	_add_score(roundi(OBJECTIVE_BONUS * RunState.get_floor_score_multiplier()), &"objective")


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
	best_reload_streak = 0
	duration = 0.0
	_running = true
