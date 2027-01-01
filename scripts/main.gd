extends Node2D
## Main scene glue (integration PR). No gameplay logic lives here.
## Places the player at each new floor's spawn point and keeps the camera inside the arena.

const CAMERA_SMOOTHING_SPEED: float = 8.0

@onready var _player: Player = $Player
@onready var _camera: Camera2D = $Camera2D
@onready var _director: AIDirector = $AIDirector


func _ready() -> void:
	_camera.position_smoothing_enabled = true
	_camera.position_smoothing_speed = CAMERA_SMOOTHING_SPEED
	JuiceManager.register_camera(_camera)
	JuiceManager.register_environment(($WorldEnvironment as WorldEnvironment).environment)

	if not EventBus.arena_generated.is_connected(_on_arena_generated):
		EventBus.arena_generated.connect(_on_arena_generated)


func _exit_tree() -> void:
	JuiceManager.reset_scene_effects()
	if EventBus.arena_generated.is_connected(_on_arena_generated):
		EventBus.arena_generated.disconnect(_on_arena_generated)


func _process(_delta: float) -> void:
	if is_instance_valid(_player):
		_camera.global_position = _player.global_position


func _on_arena_generated(arena_data: Resource, floor_index: int) -> void:
	var data := arena_data as ArenaData
	if data == null:
		return

	var bounds: Rect2 = data.get_world_bounds()
	_camera.limit_left = int(bounds.position.x)
	_camera.limit_top = int(bounds.position.y)
	_camera.limit_right = int(bounds.end.x)
	_camera.limit_bottom = int(bounds.end.y)

	_player.global_position = data.player_spawn_point
	_player.velocity = Vector2.ZERO

	_director.configure_for_floor(data, floor_index, RunState.make_stream_rng(AIDirector.DIRECTOR_RNG_SALT, floor_index))
