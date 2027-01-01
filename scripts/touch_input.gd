class_name TouchInput
extends RefCounted
## Tells fingers and a real mouse apart. Browsers and Godot both add mouse events to every
## touch, and treating those as a mouse would fire the gun and drop the sticks mid-drag.

const SETTLE_MS: int = 1000

## True while the player uses touch: mouse aiming and firing are ignored.
static var active: bool = false

static var _fingers: Dictionary[int, bool] = {}
static var _last_touch_ms: int = -SETTLE_MS


static func track(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and not touch.canceled:
			_fingers[touch.index] = true
		else:
			_fingers.erase(touch.index)
		_last_touch_ms = Time.get_ticks_msec()
	elif event is InputEventScreenDrag:
		_last_touch_ms = Time.get_ticks_msec()


static func is_real_mouse(event: InputEvent) -> bool:
	if not event is InputEventMouse or event.device == InputEvent.DEVICE_ID_EMULATION:
		return false
	if GameSettings.is_handheld() or not _fingers.is_empty():
		return false
	return Time.get_ticks_msec() - _last_touch_ms >= SETTLE_MS


static func reset() -> void:
	active = false
	_fingers.clear()
	_last_touch_ms = -SETTLE_MS
