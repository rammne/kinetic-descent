class_name OverclockDB
extends RefCounted
## Registry of MVP Overclocks and the seeded 1-of-3 draft (#18).

const DRAFT_RNG_SALT: int = 0x0D4AF7
const DRAFT_SIZE: int = 3


static func create_all() -> Array[OverclockResource]:
	return [
		RicochetShove.new(),
		CryoVent.new(),
		ChainArc.new(),
		VolatileShells.new(),
		BlinkStrike.new(),
		KineticOverclock.new(),
	]


## Shuffles the whole pool first and only then drops owned mods, so two Daily players
## with the same picks always see the same cards.
static func draft(rng: RandomNumberGenerator, owned: Array[Resource], count: int = DRAFT_SIZE) -> Array[Resource]:
	var pool: Array[OverclockResource] = create_all()
	for i: int in range(pool.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var swapped: OverclockResource = pool[i]
		pool[i] = pool[j]
		pool[j] = swapped

	var owned_ids: Array[StringName] = []
	for resource: Resource in owned:
		owned_ids.append((resource as OverclockResource).id)

	var choices: Array[Resource] = []
	for mod: OverclockResource in pool:
		if choices.size() < count and mod.id not in owned_ids:
			choices.append(mod)
	return choices
