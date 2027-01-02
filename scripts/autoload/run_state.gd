extends Node
## Holds run-level state, deterministic seeded RNG, and floor scaling formulas.

const FLOOR_HASH_PRIME: int = 2654435761
const HP_CURVE: float = 0.065
const DAMAGE_GROWTH: float = 0.16
## Sweet-spot reloads in a row after which the streak bonus stops growing.
const RELOAD_STREAK_MAX: int = 5

var run_seed: int = 0
var is_daily_seed: bool = false
var floor_index: int = 1
var score: int = 0
var overdrive_multiplier: float = 1.0
var reload_streak: int = 0
var active_overclocks: Array[Resource] = []
var floor_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	# Autoloads connect before any scene, so the streak is up to date for every other listener.
	EventBus.active_reload_triggered.connect(_on_active_reload_triggered)
	start_new_run()


func start_new_run(seed_value: int = -1, daily: bool = false) -> void:
	is_daily_seed = daily
	if daily:
		run_seed = get_daily_seed_from_utc()
	elif seed_value >= 0:
		run_seed = seed_value
	else:
		var temp_rng := RandomNumberGenerator.new()
		temp_rng.randomize()
		run_seed = int(temp_rng.randi())

	floor_index = 1
	score = 0
	overdrive_multiplier = 1.0
	_set_reload_streak(0)
	active_overclocks.clear()
	reseed_for_floor(floor_index)
	EventBus.run_started.emit(run_seed, is_daily_seed)


## Bonus steps earned by the streak: none for the first hit, then one per hit up to the cap.
func get_reload_streak_bonus() -> int:
	return clampi(reload_streak - 1, 0, RELOAD_STREAK_MAX - 1)


## Anything but a sweet-spot hit ends the streak, including letting a reload finish by itself.
func _on_active_reload_triggered(result: StringName) -> void:
	_set_reload_streak(reload_streak + 1 if result == &"hit" else 0)


func _set_reload_streak(value: int) -> void:
	if value == reload_streak:
		return
	var previous: int = reload_streak
	reload_streak = value
	EventBus.reload_streak_changed.emit(reload_streak, previous)


func get_daily_seed_from_utc() -> int:
	var dt: Dictionary = Time.get_datetime_dict_from_system(true)
	return int(dt["year"]) * 10000 + int(dt["month"]) * 100 + int(dt["day"])


func advance_floor() -> void:
	floor_index += 1
	reseed_for_floor(floor_index)
	EventBus.floor_descended.emit(floor_index)


func reseed_for_floor(floor_num: int) -> void:
	floor_rng.seed = run_seed ^ (floor_num * FLOOR_HASH_PRIME)


## Independent seeded stream per system. Gameplay that consumes a player-dependent number of
## rolls (spawns, flanking) can then never shift objectives, drafts or arenas on a Daily run.
func make_stream_rng(salt: int, floor_num: int = floor_index) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = (run_seed ^ (floor_num * FLOOR_HASH_PRIME)) ^ salt
	return rng


## Grows faster the deeper you go, because every floor also adds an Overclock to the build.
func get_enemy_hp_multiplier(floor_num: int = floor_index) -> float:
	var depth: float = float(maxi(floor_num - 1, 0))
	return 1.0 + 0.20 * depth + HP_CURVE * depth * depth


func get_enemy_damage_multiplier(floor_num: int = floor_index) -> float:
	return 1.0 + DAMAGE_GROWTH * float(maxi(floor_num - 1, 0))


func get_threat_budget(floor_num: int = floor_index) -> float:
	return 100.0 * (1.0 + 0.36 * float(maxi(floor_num - 1, 0)))


func get_special_spawn_cap(floor_num: int = floor_index) -> int:
	@warning_ignore("integer_division")
	return mini(2 + (floor_num / 2), 8)


func get_floor_score_multiplier(floor_num: int = floor_index) -> float:
	return 1.0 + 0.25 * float(maxi(floor_num - 1, 0))
