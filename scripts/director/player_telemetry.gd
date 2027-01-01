class_name PlayerTelemetry
extends RefCounted
## Rolling 6s window of player behavior that drives the Director's Special picks (GDD §7).

const WINDOW: float = 6.0
const CAMP_RADIUS: float = 180.0
const HOLD_RADIUS: float = 260.0
const KITE_SPEED: float = 180.0
const HOLD_KILLS_PER_SEC: float = 1.0
const CHOKE_PROBE_LENGTH: float = 150.0
const CHOKE_MIN_BLOCKED: int = 3
const DAMAGE_WINDOW: float = 4.0

var _positions: Array[Dictionary] = []
var _kills: Array[float] = []
var _damage: Array[Dictionary] = []
var _clock: float = 0.0


func clear() -> void:
	_positions.clear()
	_kills.clear()
	_damage.clear()
	_clock = 0.0


func advance(delta: float) -> void:
	_clock += delta
	while not _positions.is_empty() and _clock - float(_positions[0]["t"]) > WINDOW:
		_positions.remove_at(0)
	while not _kills.is_empty() and _clock - _kills[0] > WINDOW:
		_kills.remove_at(0)
	while not _damage.is_empty() and _clock - float(_damage[0]["t"]) > DAMAGE_WINDOW:
		_damage.remove_at(0)


func record_position(position: Vector2) -> void:
	_positions.append({"t": _clock, "pos": position})


func record_kill() -> void:
	_kills.append(_clock)


func record_damage(amount: float) -> void:
	_damage.append({"t": _clock, "amount": amount})


func get_recent_damage() -> float:
	var total: float = 0.0
	for entry: Dictionary in _damage:
		total += float(entry["amount"])
	return total


func get_kills_per_second() -> float:
	return float(_kills.size()) / WINDOW


func get_average_speed() -> float:
	if _positions.size() < 2:
		return 0.0
	var distance: float = 0.0
	for i: int in range(1, _positions.size()):
		distance += (_positions[i]["pos"] as Vector2).distance_to(_positions[i - 1]["pos"] as Vector2)
	var elapsed: float = float(_positions[-1]["t"]) - float(_positions[0]["t"])
	return distance / maxf(elapsed, 0.001)


## True once a nearly full window of samples all sit within `radius` of their centroid.
func stayed_within(radius: float) -> bool:
	if _positions.size() < 2:
		return false
	if float(_positions[-1]["t"]) - float(_positions[0]["t"]) < WINDOW - 0.75:
		return false
	var centroid := Vector2.ZERO
	for entry: Dictionary in _positions:
		centroid += entry["pos"] as Vector2
	centroid /= float(_positions.size())
	for entry: Dictionary in _positions:
		if (entry["pos"] as Vector2).distance_to(centroid) > radius:
			return false
	return true


func build_snapshot(in_chokepoint: bool) -> Dictionary:
	return {
		"is_camping": stayed_within(CAMP_RADIUS),
		"is_kiting_fast": get_average_speed() >= KITE_SPEED,
		"holding_chokepoint": in_chokepoint and stayed_within(HOLD_RADIUS) and get_kills_per_second() >= HOLD_KILLS_PER_SEC,
		"kills_per_second": get_kills_per_second(),
	}


## A spot counts as a chokepoint when walls or cover close off several of 8 directions.
static func is_chokepoint(space: PhysicsDirectSpaceState2D, position: Vector2) -> bool:
	var blocked: int = 0
	for i: int in 8:
		var probe: Vector2 = Vector2.from_angle(TAU * float(i) / 8.0) * CHOKE_PROBE_LENGTH
		var query := PhysicsRayQueryParameters2D.create(position, position + probe, EnemyBase.SIGHT_MASK)
		if not space.intersect_ray(query).is_empty():
			blocked += 1
	return blocked >= CHOKE_MIN_BLOCKED
