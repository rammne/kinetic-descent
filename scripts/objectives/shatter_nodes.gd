class_name ShatterNodes
extends MicroObjective
## Destroy all 3 resonance crystals spread around the arena.

@export var crystal_scene: PackedScene = preload("res://scenes/objectives/resonance_crystal.tscn")

var _positions: Array[Vector2] = []
var _broken: int = 0


func configure(arena_data: ArenaData) -> void:
	_positions = arena_data.objective_points.duplicate()


func _ready() -> void:
	super._ready()
	for at: Vector2 in _positions:
		var crystal := crystal_scene.instantiate() as ResonanceCrystal
		crystal.position = to_local(at)
		crystal.shattered.connect(_on_crystal_shattered)
		add_child(crystal)


func _on_crystal_shattered() -> void:
	_broken += 1
	_set_progress(float(_broken) / float(_positions.size()))
	if _broken >= _positions.size():
		_complete()
