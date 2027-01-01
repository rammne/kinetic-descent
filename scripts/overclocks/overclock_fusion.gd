class_name OverclockFusion
extends RefCounted
## Pairs of Overclocks that unlock a bonus effect while both are owned. The mods themselves
## check `is_active()` and carry out the effect.

const ALL: Array[Dictionary] = [
	{"id": &"firestorm", "parts": [&"chain_arc", &"wildfire"], "name": "Firestorm",
		"text": "Every arc sets its target on fire."},
	{"id": &"power_grid", "parts": [&"chain_arc", &"live_wire"], "name": "Power Grid",
		"text": "Every arc wires its target."},
	{"id": &"hailstorm", "parts": [&"cryo_vent", &"thunderclap"], "name": "Hailstorm",
		"text": "Lightning freezes the whole crowd it strikes."},
	{"id": &"cluster_rounds", "parts": [&"splitter_rounds", &"volatile_shells"], "name": "Cluster Rounds",
		"text": "Every kill by a split shot explodes."},
	{"id": &"buzzsaw", "parts": [&"kinetic_overclock", &"shrapnel_burst"], "name": "Buzzsaw",
		"text": "Shrapnel flies twice as far and hits 50% harder."},
	{"id": &"solar_well", "parts": [&"singularity", &"wildfire"], "name": "Solar Well",
		"text": "The burst sets everyone it hits on fire."},
]


static func get_owned(id: StringName) -> OverclockResource:
	for resource: Resource in RunState.active_overclocks:
		var mod := resource as OverclockResource
		if mod != null and mod.id == id:
			return mod
	return null


static func is_active(fusion_id: StringName) -> bool:
	for fusion: Dictionary in ALL:
		if fusion["id"] == fusion_id:
			return get_owned(fusion["parts"][0]) != null and get_owned(fusion["parts"][1]) != null
	return false


## Every fusion that uses this Overclock.
static func get_for(id: StringName) -> Array[Dictionary]:
	return ALL.filter(func(fusion: Dictionary) -> bool: return id in fusion["parts"])


static func get_partner(fusion: Dictionary, id: StringName) -> StringName:
	var parts: Array = fusion["parts"]
	return parts[1] if parts[0] == id else parts[0]


## The fusions a new Overclock would unlock, given the ids already owned.
static func get_unlocked_by(id: StringName, owned_ids: Array) -> Array[Dictionary]:
	if id in owned_ids:
		return []
	return get_for(id).filter(func(fusion: Dictionary) -> bool: return get_partner(fusion, id) in owned_ids)
