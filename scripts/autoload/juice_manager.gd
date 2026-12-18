extends Node
## Centralized game-feel controller stub (hitstop, impact frames, camera shake, SFX).
## Full implementation lands in Slice 1 (#09) and Slice 2 (#14).

var _active_camera: Camera2D = null


func register_camera(camera: Camera2D) -> void:
	_active_camera = camera


func trigger_hitstop(_duration_ms: float) -> void:
	pass


func trigger_screen_shake(_intensity_px: float, _direction: Vector2 = Vector2.ZERO) -> void:
	pass


func trigger_impact_frame(_duration_frames: int = 1) -> void:
	pass
