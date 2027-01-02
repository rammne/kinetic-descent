class_name HordeMorale
extends Node
## Breaks the nerve of nearby Swarmers when a Special falls or many of them die at once.

const KILLS_TO_ROUT: int = 12
const KILL_WINDOW: float = 0.6
const ROUT_RADIUS: float = 330.0
const ROUT_DURATION: float = 1.0
const ROUT_COOLDOWN: float = 12.0

var _time: float = 0.0
var _cooldown: float = 0.0
var _kill_times: Array[float] = []


func _ready() -> void:
	EventBus.enemy_died.connect(_on_enemy_died)
	EventBus.run_started.connect(_on_run_started)


func _physics_process(delta: float) -> void:
	_time += delta
	_cooldown = maxf(_cooldown - delta, 0.0)


func _on_enemy_died(enemy: Node, _archetype: StringName, position: Vector2, _base_points: int) -> void:
	_kill_times.append(_time)
	while _kill_times[0] < _time - KILL_WINDOW:
		_kill_times.pop_front()
	var is_special: bool = enemy is EnemyBase and (enemy as EnemyBase).is_special
	if _cooldown <= 0.0 and (is_special or _kill_times.size() >= KILLS_TO_ROUT):
		_rout(position)


func _rout(position: Vector2) -> void:
	var scared: int = 0
	for enemy: EnemyBase in CombatUtils.get_enemies_in_radius(get_tree(), position, ROUT_RADIUS):
		if enemy is Swarmer:
			(enemy as Swarmer).panic(ROUT_DURATION)
			scared += 1
	if scared > 0:
		_cooldown = ROUT_COOLDOWN
		EventBus.horde_routed.emit(position)


func _on_run_started(_run_seed: int, _is_daily: bool) -> void:
	_cooldown = 0.0
	_kill_times.clear()
