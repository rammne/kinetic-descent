class_name MicroObjective
extends Node2D
## Base for in-arena objectives (#17). Subclasses call _set_progress() and _complete().

signal completed

const TARGET_GROUP: StringName = &"objective_target"
const FLOOR_OBJECT_GROUP: StringName = &"floor_objects"

@export var objective_type: StringName = &""

var progress: float = 0.0
var is_complete: bool = false


## Called before the objective enters the tree.
func configure(_arena_data: ArenaData) -> void:
	pass


func _ready() -> void:
	add_to_group(FLOOR_OBJECT_GROUP)


func _get_player() -> Player:
	return get_tree().get_first_node_in_group(&"player") as Player


func _set_progress(value: float) -> void:
	var clamped: float = clampf(value, 0.0, 1.0)
	if is_equal_approx(clamped, progress):
		return
	progress = clamped
	EventBus.objective_progress_changed.emit(progress)


func _complete() -> void:
	if is_complete:
		return
	is_complete = true
	_set_progress(1.0)
	completed.emit()
