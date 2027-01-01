class_name ObjectiveManager
extends Node
## Runs the floor loop (#17): combat -> objective -> Overclock draft + portal -> next floor.

const OBJECTIVE_RNG_SALT: int = 0x0B7EC7
const OBJECTIVE_TYPES: Array[StringName] = [&"charge_beacon", &"shatter_nodes"]

@export var activation_time: float = 25.0
@export var activation_kills: int = 25
@export var objective_scenes: Dictionary[StringName, PackedScene] = {
	&"charge_beacon": preload("res://scenes/objectives/charge_beacon.tscn"),
	&"shatter_nodes": preload("res://scenes/objectives/shatter_nodes.tscn"),
}
@export var portal_scene: PackedScene = preload("res://scenes/objectives/descent_portal.tscn")

var _arena_data: ArenaData = null
var _plan: Dictionary = {}
var _objective: MicroObjective = null
var _elapsed: float = 0.0
var _kills: int = 0
var _waiting: bool = false


func _ready() -> void:
	EventBus.arena_generated.connect(_on_arena_generated)
	EventBus.enemy_died.connect(_on_enemy_died)
	EventBus.floor_descended.connect(_on_floor_changed.unbind(1))
	EventBus.run_started.connect(_on_floor_changed.unbind(2))
	EventBus.player_died.connect(_on_player_died)


## Seeded choice of objective and location. The same seed and floor always give the same plan.
static func plan_objective(arena_data: ArenaData, rng: RandomNumberGenerator) -> Dictionary:
	var type: StringName = OBJECTIVE_TYPES[rng.randi_range(0, OBJECTIVE_TYPES.size() - 1)]
	var index: int = rng.randi_range(0, arena_data.objective_points.size() - 1)
	return {"type": type, "position": arena_data.objective_points[index]}


func _physics_process(delta: float) -> void:
	if not _waiting:
		return
	_elapsed += delta
	if _elapsed >= activation_time or _kills >= activation_kills:
		_activate()


func _activate() -> void:
	_waiting = false
	var type: StringName = _plan["type"]
	_objective = objective_scenes[type].instantiate() as MicroObjective
	_objective.position = _plan["position"]
	_objective.configure(_arena_data)
	_objective.completed.connect(_on_objective_completed.bind(type))
	get_parent().add_child(_objective)
	EventBus.objective_activated.emit(type, _objective.global_position)
	EventBus.objective_progress_changed.emit(0.0)


func _on_objective_completed(type: StringName) -> void:
	# Crystals break inside physics callbacks, where nodes must not be added or freed.
	_finish_objective.call_deferred(type)


func _finish_objective(type: StringName) -> void:
	if not is_instance_valid(_objective):
		return
	JuiceManager.trigger_objective_cleared(_objective.global_position)
	_objective.queue_free()
	_objective = null
	_clear_enemy_projectiles()
	EventBus.objective_completed.emit(type)

	var portal := portal_scene.instantiate() as Node2D
	portal.position = _arena_data.portal_point
	get_parent().add_child(portal)
	EventBus.descent_portal_opened.emit(portal.global_position)

	var choices: Array[Resource] = OverclockDB.draft(
		RunState.make_stream_rng(OverclockDB.DRAFT_RNG_SALT), RunState.active_overclocks
	)
	# After six floors every mod is owned, so there is nothing left to draft.
	if not choices.is_empty():
		EventBus.overclock_draft_requested.emit(choices)


func _clear_enemy_projectiles() -> void:
	for node: Node in get_tree().get_nodes_in_group(Projectile.GROUP_NAME):
		if (node as Projectile).faction == Projectile.OwnerFaction.ENEMY:
			node.queue_free()
	get_tree().call_group(AcidPool.GROUP_NAME, &"queue_free")


func _on_arena_generated(arena_data: Resource, floor_index: int) -> void:
	_arena_data = arena_data as ArenaData
	_plan = plan_objective(_arena_data, RunState.make_stream_rng(OBJECTIVE_RNG_SALT, floor_index))
	_elapsed = 0.0
	_kills = 0
	_waiting = true


func _on_enemy_died(_enemy: Node, _archetype: StringName, _position: Vector2, _base_points: int) -> void:
	_kills += 1


## Removes everything that belongs to the floor being left.
func _on_floor_changed() -> void:
	_waiting = false
	_objective = null
	for group: StringName in [MicroObjective.FLOOR_OBJECT_GROUP, Projectile.GROUP_NAME, AcidPool.GROUP_NAME]:
		get_tree().call_group(group, &"queue_free")


func _on_player_died() -> void:
	_waiting = false
