class_name OverclockDB
extends RefCounted
## Registry of MVP Overclocks and the seeded 1-of-3 draft (#18).

const DRAFT_RNG_SALT: int = 0x0D4AF7
const DRAFT_SIZE: int = 3


static func create_all() -> Array[OverclockResource]:
	return [
		ShrapnelBurst.new(),
		Starburst.new(),
		ChainArc.new(),
		VolatileShells.new(),
		LiveWire.new(),
		KineticOverclock.new(),
		SplitterRounds.new(),
		Wildfire.new(),
		Thunderclap.new(),
		WreckingBall.new(),
	]


## Shuffles the whole pool first and only then drops maxed mods, so two Daily players with
## the same picks always see the same cards. An owned mod is offered as its next level.
static func draft(rng: RandomNumberGenerator, owned: Array[Resource], count: int = DRAFT_SIZE) -> Array[Resource]:
	var pool: Array[OverclockResource] = create_all()
	for i: int in range(pool.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var swapped: OverclockResource = pool[i]
		pool[i] = pool[j]
		pool[j] = swapped

	var owned_levels: Dictionary = {}
	for resource: Resource in owned:
		var mine := resource as OverclockResource
		owned_levels[mine.id] = mine.level

	var choices: Array[Resource] = []
	for mod: OverclockResource in pool:
		var next_level: int = int(owned_levels.get(mod.id, 0)) + 1
		if choices.size() < count and next_level <= OverclockResource.MAX_LEVEL:
			mod.set_level(next_level)
			choices.append(mod)
	_offer_fusion(choices, pool, owned_levels.keys())
	return choices


## When the build has an Overclock waiting for its partner, one card always completes a fusion.
static func _offer_fusion(choices: Array[Resource], pool: Array[OverclockResource], owned_ids: Array) -> void:
	for mod: OverclockResource in choices:
		if not OverclockFusion.get_unlocked_by(mod.id, owned_ids).is_empty():
			return
	for mod: OverclockResource in pool:
		if not OverclockFusion.get_unlocked_by(mod.id, owned_ids).is_empty():
			choices[choices.size() - 1] = mod
			return
