extends TestSuite
## A Daily Seed must give every player the same arenas, objectives and drafts (#22).

const DAILY_SEED: int = 20260115
const FLOORS: int = 10


func _fingerprint(seed_value: int) -> Array:
	RunState.start_new_run(seed_value)
	var result: Array = []
	for floor_index: int in range(1, FLOORS + 1):
		var data: ArenaData = ArenaGenerator.generate_layout(seed_value, floor_index)
		var plan: Dictionary = ObjectiveManager.plan_objective(data, RunState.make_stream_rng(ObjectiveManager.OBJECTIVE_RNG_SALT, floor_index))
		var cards: Array[StringName] = []
		for mod: OverclockResource in OverclockDB.draft(RunState.make_stream_rng(OverclockDB.DRAFT_RNG_SALT, floor_index), []):
			cards.append(mod.id)
		result.append([ArenaGenerator.layout_hash(data), plan, cards])
	return result


func test_same_seed_is_identical() -> void:
	check_eq(_fingerprint(DAILY_SEED), _fingerprint(DAILY_SEED), "same seed, same run")


func test_different_days_differ() -> void:
	check(_fingerprint(DAILY_SEED) != _fingerprint(DAILY_SEED + 1), "next day is a different run")


func test_daily_seed_format() -> void:
	RunState.start_new_run(-1, true)
	var now: Dictionary = Time.get_datetime_dict_from_system(true)
	check_eq(str(RunState.run_seed), "%04d%02d%02d" % [now["year"], now["month"], now["day"]], "seed is the UTC date as YYYYMMDD")


func test_gameplay_rolls_do_not_shift_the_run() -> void:
	var clean: Array = _fingerprint(DAILY_SEED)
	RunState.start_new_run(DAILY_SEED)
	# Swarmers draw from floor_rng as they spawn, so how many appear depends on the player.
	for _i: int in 37:
		RunState.floor_rng.randf()
	var cards: Array[StringName] = []
	for mod: OverclockResource in OverclockDB.draft(RunState.make_stream_rng(OverclockDB.DRAFT_RNG_SALT, 1), []):
		cards.append(mod.id)
	check_eq(cards, clean[0][2], "draft ignores how many enemies spawned")


func test_draft_is_valid_and_offers_upgrades() -> void:
	var all: Array[OverclockResource] = OverclockDB.create_all()
	for mod: OverclockResource in all:
		mod.set_level(OverclockResource.MAX_LEVEL)
	var count: int = all.size()
	for seed_value: int in 200:
		RunState.start_new_run(seed_value)
		var maxed: OverclockResource = all[seed_value % count]
		var started: OverclockResource = OverclockDB.create_all()[(seed_value + 1) % count]
		var ids: Dictionary = {}
		for mod: OverclockResource in OverclockDB.draft(RunState.make_stream_rng(OverclockDB.DRAFT_RNG_SALT), [maxed, started]):
			ids[mod.id] = mod.level
		if ids.size() != 3 or ids.has(maxed.id) or int(ids.get(started.id, 2)) != 2:
			check(false, "seed %d drafted %s" % [seed_value, ids])
	var everything: Array[Resource] = []
	everything.assign(all)
	check_eq(OverclockDB.draft(RunState.make_stream_rng(1), everything).size(), 0, "nothing left once all are maxed")



func test_draft_always_offers_a_waiting_fusion() -> void:
	var bad: Array = []
	for seed_value: int in 200:
		RunState.start_new_run(seed_value)
		var owned: OverclockResource = OverclockDB.create_all()[seed_value % 10]
		var cards: Array[Resource] = OverclockDB.draft(RunState.make_stream_rng(OverclockDB.DRAFT_RNG_SALT), [owned])
		var ids: Dictionary = {}
		var fuses: bool = false
		for mod: OverclockResource in cards:
			ids[mod.id] = true
			fuses = fuses or not OverclockFusion.get_unlocked_by(mod.id, [owned.id]).is_empty()
		if not fuses or ids.size() != 3:
			bad.append([seed_value, owned.id, ids.keys()])
	check_eq(bad, [], "every draft has a card that fuses with the owned Overclock")


func test_arena_sweep() -> void:
	var fallbacks_before: int = ArenaGenerator.fallback_count
	var mismatches: int = 0
	for seed_value: int in 60:
		for floor_index: int in range(1, 11):
			var a: int = ArenaGenerator.layout_hash(ArenaGenerator.generate_layout(seed_value, floor_index))
			var b: int = ArenaGenerator.layout_hash(ArenaGenerator.generate_layout(seed_value, floor_index))
			mismatches += int(a != b)
	check_eq(mismatches, 0, "600 layouts regenerate identically")
	check_eq(ArenaGenerator.fallback_count, fallbacks_before, "no fallback layouts")
