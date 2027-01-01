extends Node2D
## Main scene glue (integration PR). No gameplay logic lives here.
## Places the player at each new floor's spawn point and keeps the camera on the player.

const CAMERA_SMOOTHING_SPEED: float = 8.0
## Phones are small, so touch play is shown closer.
const TOUCH_ZOOM: float = 1.2
const NO_LIMIT: float = 100000.0

var _arena_bounds: Rect2 = Rect2()
var _touch_view: bool = false

@onready var _player: Player = $Player
@onready var _camera: Camera2D = $Camera2D
@onready var _director: AIDirector = $AIDirector


func _ready() -> void:
	_camera.position_smoothing_enabled = true
	_camera.position_smoothing_speed = CAMERA_SMOOTHING_SPEED
	JuiceManager.register_camera(_camera)
	_update_view(TouchInput.active)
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
		if not _player.is_dead and TouchInput.active != _touch_view:
			_update_view(TouchInput.active)


## With a mouse the camera stops at the arena walls. With touch it never does: the ship would
## drift off center and end up under the player's thumbs.
func _update_view(touch: bool) -> void:
	_touch_view = touch
	JuiceManager.set_base_zoom(Vector2.ONE * (TOUCH_ZOOM if touch else 1.0))
	var limits: Rect2 = _arena_bounds.grow(NO_LIMIT) if touch or not _arena_bounds.has_area() else _arena_bounds
	_camera.limit_left = int(limits.position.x)
	_camera.limit_top = int(limits.position.y)
	_camera.limit_right = int(limits.end.x)
	_camera.limit_bottom = int(limits.end.y)


func _on_arena_generated(arena_data: Resource, floor_index: int) -> void:
	var data := arena_data as ArenaData
	if data == null:
		return

	_arena_bounds = data.get_world_bounds()
	_update_view(_touch_view)

	_player.global_position = data.player_spawn_point
	_player.velocity = Vector2.ZERO

	_director.configure_for_floor(data, floor_index, RunState.make_stream_rng(AIDirector.DIRECTOR_RNG_SALT, floor_index))
