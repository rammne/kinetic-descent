class_name TouchControls
extends CanvasLayer
## Mobile twin-stick touch controls for Kinetic Descent (Issue #09).
## Multi-touch isolated floating joysticks + Shove-Parry, Dash, and Active Reload
## buttons with desktop auto-hide and emulate_touch_from_mouse safety.

const PLAYER_GROUP: StringName = &"player"

const BTN_SHOVE: StringName = &"shove"
const BTN_DASH: StringName = &"dash"
const BTN_RELOAD: StringName = &"reload"

const REF_VIEWPORT: Vector2 = Vector2(1280.0, 720.0)
const STICK_DEADZONE: float = 0.12
const STICK_FULL_RANGE: float = 0.75
const AIM_AUTO_FIRE_THRESHOLD: float = 0.40

const MOVE_STICK_RADIUS_BASE: float = 78.0
const AIM_STICK_RADIUS_BASE: float = 72.0
const SHOVE_RADIUS_BASE: float = 58.0
const DASH_RADIUS_BASE: float = 44.0
## About 9 mm across on a phone, the usual minimum for a comfortable tap.
const RELOAD_RADIUS_BASE: float = 52.0
const HIT_PADDING_BASE: float = 6.0

const DASH_PARRY_FLASH_DURATION: float = 0.45
const RELOAD_RESULT_FLASH_DURATION: float = 0.35
const RELOAD_PULSE_SPEED: float = 6.5

const COLOR_CYAN: Color = Color(0.0, 0.960784, 1.0, 1.0)         # #00F5FF
const COLOR_WHITE: Color = Color(1.0, 1.0, 1.0, 1.0)             # #FFFFFF
const COLOR_SLATE: Color = Color(0.086275, 0.109804, 0.156863, 1.0) # #161C28
const COLOR_DEEP: Color = Color(0.05098, 0.062745, 0.090196, 1.0)   # #0D1017
const COLOR_WARN: Color = Color(1.0, 0.419608, 0.207843, 1.0)    # #FF6B35
const COLOR_JAM: Color = Color(1.0, 0.117647, 0.337255, 1.0)     # #FF1E56

@export var force_visible: bool = false:
	set(value):
		force_visible = value
		if _ready_done:
			if value:
				set_touch_visible(true)
			elif not _is_touch_platform():
				set_touch_visible(false)

var _ready_done: bool = false
var _touch_visible: bool = false
## After death every tap belongs to the results screen.
var _run_over: bool = false
var _show_on_restart: bool = false
var _player: Node = null
var _last_viewport_size: Vector2 = Vector2.ZERO

# Multi-touch tracking
var _move_touch_id: int = -1
var _aim_touch_id: int = -1
var _button_touch_ids: Dictionary = {}

# Left joystick state
var _move_active: bool = false
var _move_origin: Vector2 = Vector2.ZERO
var _move_current: Vector2 = Vector2.ZERO
var _move_output: Vector2 = Vector2.ZERO

# Right joystick state
var _aim_active: bool = false
var _aim_origin: Vector2 = Vector2.ZERO
var _aim_current: Vector2 = Vector2.ZERO
var _aim_output: Vector2 = Vector2.ZERO
var _aim_firing: bool = false

# Responsive layout cache
var _ui_scale: float = 1.0
var _move_rest_center: Vector2 = Vector2(170.0, 545.0)
var _aim_rest_center: Vector2 = Vector2(925.0, 565.0)
var _move_radius: float = MOVE_STICK_RADIUS_BASE
var _aim_radius: float = AIM_STICK_RADIUS_BASE
var _button_centers: Dictionary = {}
var _button_radii: Dictionary = {}
var _button_hit_radii: Dictionary = {}

# Feedback & EventBus state
var _dash_flash_timer: float = 0.0
var _reload_flash_timer: float = 0.0
var _reload_flash_color: Color = COLOR_CYAN
var _pulse_phase: float = 0.0

var _ammo_current: int = 24
var _ammo_max: int = 24
var _ammo_overcharged: bool = false
var _is_reloading: bool = false
var _reload_progress: float = 0.0
var _sweet_spot_start: float = 0.38
var _sweet_spot_end: float = 0.56

var _last_dash_cd: float = -1.0
var _last_shove_cd: float = -1.0

@onready var _touch_root: Control = get_node_or_null("TouchRoot") as Control
@onready var _draw_overlay: Control = get_node_or_null("TouchRoot/DrawOverlay") as Control


func _ready() -> void:
	layer = 20
	_ready_done = true
	if _touch_root != null:
		_touch_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _draw_overlay != null:
		_draw_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not _draw_overlay.draw.is_connected(_on_overlay_draw):
			_draw_overlay.draw.connect(_on_overlay_draw)

	_connect_signals()
	_update_layout()
	_sync_initial_player_state()
	set_touch_visible(force_visible or _is_touch_platform())


func _exit_tree() -> void:
	_disconnect_signals()
	_release_all_inputs()
	TouchInput.reset()


## Finger-up events are missed while the Overclock draft pauses the game, so let go of
## everything now or the sticks would stay held afterwards.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED and _ready_done:
		_release_all_inputs()


func _connect_signals() -> void:
	if not EventBus.parry_landed.is_connected(_on_parry_landed):
		EventBus.parry_landed.connect(_on_parry_landed)
	if not EventBus.ammo_changed.is_connected(_on_ammo_changed):
		EventBus.ammo_changed.connect(_on_ammo_changed)
	if not EventBus.reload_progress_changed.is_connected(_on_reload_progress_changed):
		EventBus.reload_progress_changed.connect(_on_reload_progress_changed)
	if not EventBus.active_reload_triggered.is_connected(_on_active_reload_triggered):
		EventBus.active_reload_triggered.connect(_on_active_reload_triggered)
	if not EventBus.player_died.is_connected(_on_player_died):
		EventBus.player_died.connect(_on_player_died)
	if not EventBus.run_started.is_connected(_on_run_started):
		EventBus.run_started.connect(_on_run_started)


func _disconnect_signals() -> void:
	if EventBus.parry_landed.is_connected(_on_parry_landed):
		EventBus.parry_landed.disconnect(_on_parry_landed)
	if EventBus.ammo_changed.is_connected(_on_ammo_changed):
		EventBus.ammo_changed.disconnect(_on_ammo_changed)
	if EventBus.reload_progress_changed.is_connected(_on_reload_progress_changed):
		EventBus.reload_progress_changed.disconnect(_on_reload_progress_changed)
	if EventBus.active_reload_triggered.is_connected(_on_active_reload_triggered):
		EventBus.active_reload_triggered.disconnect(_on_active_reload_triggered)
	if EventBus.player_died.is_connected(_on_player_died):
		EventBus.player_died.disconnect(_on_player_died)
	if EventBus.run_started.is_connected(_on_run_started):
		EventBus.run_started.disconnect(_on_run_started)


func _is_touch_platform() -> bool:
	return DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")


func _is_emulate_touch_from_mouse_enabled() -> bool:
	return bool(ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", false))


func _get_viewport_size() -> Vector2:
	var vp: Viewport = get_viewport()
	if vp != null:
		var rect_size: Vector2 = vp.get_visible_rect().size
		if rect_size.x > 1.0 and rect_size.y > 1.0:
			return rect_size
	return REF_VIEWPORT


func _update_layout() -> void:
	var vp_size: Vector2 = _get_viewport_size()
	_last_viewport_size = vp_size
	var s: float = clampf(minf(vp_size.x / REF_VIEWPORT.x, vp_size.y / REF_VIEWPORT.y), 0.72, 1.5)
	_ui_scale = s

	_move_radius = MOVE_STICK_RADIUS_BASE * s
	_aim_radius = AIM_STICK_RADIUS_BASE * s
	_move_rest_center = Vector2(170.0 * s, vp_size.y - 175.0 * s)
	_aim_rest_center = Vector2(vp_size.x - 355.0 * s, vp_size.y - 155.0 * s)

	var shove_r: float = SHOVE_RADIUS_BASE * s
	var dash_r: float = DASH_RADIUS_BASE * s
	var reload_r: float = RELOAD_RADIUS_BASE * s
	var hit_pad: float = HIT_PADDING_BASE * s

	_button_centers = {
		BTN_SHOVE: Vector2(vp_size.x - 108.0 * s, vp_size.y - 112.0 * s),
		BTN_DASH: Vector2(vp_size.x - 208.0 * s, vp_size.y - 208.0 * s),
		BTN_RELOAD: Vector2(vp_size.x - 280.0 * s, vp_size.y - 306.0 * s),
	}
	_button_radii = {
		BTN_SHOVE: shove_r,
		BTN_DASH: dash_r,
		BTN_RELOAD: reload_r,
	}
	_button_hit_radii = {
		BTN_SHOVE: shove_r + hit_pad,
		BTN_DASH: dash_r + hit_pad,
		BTN_RELOAD: reload_r + hit_pad,
	}


func _resolve_player() -> Node:
	if _player != null and is_instance_valid(_player) and _player.is_inside_tree():
		return _player
	_player = null
	if is_inside_tree() and get_tree() != null:
		_player = get_tree().get_first_node_in_group(PLAYER_GROUP)
	return _player


func _sync_initial_player_state() -> void:
	var p: Node = _resolve_player()
	if p == null:
		return
	var weapon: Node = p.get_node_or_null("WeaponPulseCarbine")
	if weapon != null:
		if weapon.has_method("get_current_ammo"):
			_ammo_current = int(weapon.get_current_ammo())
		if weapon.has_method("get_max_ammo"):
			_ammo_max = maxi(int(weapon.get_max_ammo()), 1)
		if weapon.has_method("is_overcharged"):
			_ammo_overcharged = bool(weapon.is_overcharged())
		if weapon.has_method("is_reloading"):
			_is_reloading = bool(weapon.is_reloading())
		if weapon.has_method("get_reload_progress"):
			_reload_progress = float(weapon.get_reload_progress())


func set_touch_visible(enabled: bool) -> void:
	var was_visible: bool = _touch_visible
	_touch_visible = enabled
	TouchInput.active = enabled
	visible = enabled
	if _touch_root != null:
		_touch_root.visible = enabled
	if not enabled:
		_release_all_inputs()
	elif not was_visible:
		_update_layout()
		_request_redraw()


func is_touch_visible() -> bool:
	return _touch_visible


func get_move_output() -> Vector2:
	return _move_output


func get_aim_output() -> Vector2:
	return _aim_output


func is_virtual_firing() -> bool:
	return _aim_firing


func get_button_center(button_id: StringName) -> Vector2:
	return _button_centers.get(button_id, Vector2.ZERO) as Vector2


func get_button_radius(button_id: StringName) -> float:
	return float(_button_radii.get(button_id, 0.0))


func get_left_stick_rest_center() -> Vector2:
	return _move_rest_center


func get_right_stick_rest_center() -> Vector2:
	return _aim_rest_center


func get_stick_radius() -> float:
	return _move_radius


func is_reload_in_sweet_spot() -> bool:
	if not _can_attempt_reload():
		return false
	return _reload_progress >= _sweet_spot_start and _reload_progress <= _sweet_spot_end


func _can_attempt_reload() -> bool:
	var player := _resolve_player() as Player
	return _is_reloading and player != null and player.weapon.can_attempt_active_reload()


func is_reload_pulsing() -> bool:
	var ratio: float = float(_ammo_current) / float(maxi(_ammo_max, 1))
	return _is_reloading or ratio <= 0.5


func _release_all_inputs() -> void:
	_move_touch_id = -1
	_aim_touch_id = -1
	_button_touch_ids.clear()

	_move_active = false
	_move_origin = _move_rest_center
	_move_current = _move_rest_center
	_move_output = Vector2.ZERO

	_aim_active = false
	_aim_origin = _aim_rest_center
	_aim_current = _aim_rest_center
	_aim_output = Vector2.ZERO
	_aim_firing = false

	var p: Node = _resolve_player()
	if p != null:
		if p.has_method("set_virtual_move_input"):
			p.set_virtual_move_input(Vector2.ZERO)
		if p.has_method("set_virtual_fire_pressed"):
			p.set_virtual_fire_pressed(false)
		if p.has_method("set_virtual_aim_direction"):
			p.set_virtual_aim_direction(Vector2.ZERO)

	_request_redraw()


func _process(delta: float) -> void:
	if not _touch_visible:
		return

	var needs_redraw: bool = false

	var vp_size: Vector2 = _get_viewport_size()
	if vp_size != _last_viewport_size:
		_update_layout()
		needs_redraw = true

	if _dash_flash_timer > 0.0:
		_dash_flash_timer = maxf(_dash_flash_timer - delta, 0.0)
		needs_redraw = true

	if _reload_flash_timer > 0.0:
		_reload_flash_timer = maxf(_reload_flash_timer - delta, 0.0)
		needs_redraw = true

	if is_reload_pulsing():
		_pulse_phase += delta * RELOAD_PULSE_SPEED
		needs_redraw = true
	elif _pulse_phase != 0.0:
		_pulse_phase = 0.0
		needs_redraw = true

	var dash_cd: float = _get_player_dash_cooldown_remaining()
	if not is_equal_approx(dash_cd, _last_dash_cd):
		_last_dash_cd = dash_cd
		needs_redraw = true

	var shove_cd: float = _get_player_shove_cooldown_remaining()
	if not is_equal_approx(shove_cd, _last_shove_cd):
		_last_shove_cd = shove_cd
		needs_redraw = true

	if needs_redraw:
		_request_redraw()


func _input(event: InputEvent) -> void:
	TouchInput.track(event)
	if _run_over:
		return
	if event is InputEventScreenTouch:
		var touch_ev := event as InputEventScreenTouch
		if not _touch_visible:
			set_touch_visible(true)
		var consumed: bool = _handle_screen_touch(touch_ev)
		if consumed and get_viewport() != null:
			get_viewport().set_input_as_handled()
		return

	if event is InputEventScreenDrag:
		var drag_ev := event as InputEventScreenDrag
		if not _touch_visible:
			set_touch_visible(true)
		var consumed: bool = _handle_screen_drag(drag_ev)
		if consumed and get_viewport() != null:
			get_viewport().set_input_as_handled()
		return

	# Auto-hide on desktop keyboard / mouse, respecting emulate_touch_from_mouse and force_visible.
	if force_visible or not _touch_visible:
		return

	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.device != InputEvent.DEVICE_ID_EMULATION:
			set_touch_visible(false)
		return

	if TouchInput.is_real_mouse(event) and not _is_emulate_touch_from_mouse_enabled():
		set_touch_visible(false)


func _handle_screen_touch(event: InputEventScreenTouch) -> bool:
	var vp_size: Vector2 = _get_viewport_size()
	if vp_size != _last_viewport_size:
		_update_layout()

	if not event.pressed or event.canceled:
		return _handle_touch_release(event.index)

	var pos: Vector2 = event.position
	if _is_touch_claimed(event.index):
		return false

	# Priority 1: Action buttons
	var hit_btn: StringName = _hit_test_button(pos)
	if hit_btn != &"":
		if int(_button_touch_ids.get(hit_btn, -1)) == -1:
			_button_touch_ids[hit_btn] = event.index
			_trigger_button(hit_btn)
			_request_redraw()
			return true
		return false

	# Priority 2: Left half -> floating movement stick
	if pos.x < vp_size.x * 0.5:
		if _move_touch_id == -1:
			_move_touch_id = event.index
			_move_active = true
			_move_origin = pos
			_move_current = pos
			_update_move_stick()
			_request_redraw()
			return true
		return false

	# Priority 3: Right half (excluding button hit areas) -> aim & auto-fire stick
	if _aim_touch_id == -1:
		_aim_touch_id = event.index
		_aim_active = true
		_aim_origin = pos
		_aim_current = pos
		_update_aim_stick()
		_tap_reload()
		_request_redraw()
		return true

	return false


## Landing the aiming thumb during a reload also counts as an Active Reload press.
func _tap_reload() -> void:
	var p: Node = _resolve_player()
	if p != null and p.has_method("request_tap_reload"):
		p.request_tap_reload()


func _handle_screen_drag(event: InputEventScreenDrag) -> bool:
	if event.index == _move_touch_id:
		_move_current = event.position
		_update_move_stick()
		_request_redraw()
		return true

	if event.index == _aim_touch_id:
		_aim_current = event.position
		_update_aim_stick()
		_request_redraw()
		return true

	return false


func _handle_touch_release(finger_id: int) -> bool:
	var handled: bool = false

	if finger_id == _move_touch_id:
		_move_touch_id = -1
		_move_active = false
		_move_origin = _move_rest_center
		_move_current = _move_rest_center
		_move_output = Vector2.ZERO
		var p: Node = _resolve_player()
		if p != null and p.has_method("set_virtual_move_input"):
			p.set_virtual_move_input(Vector2.ZERO)
		handled = true

	if finger_id == _aim_touch_id:
		_aim_touch_id = -1
		_aim_active = false
		_aim_origin = _aim_rest_center
		_aim_current = _aim_rest_center
		_aim_output = Vector2.ZERO
		_aim_firing = false
		var p: Node = _resolve_player()
		if p != null and p.has_method("set_virtual_fire_pressed"):
			p.set_virtual_fire_pressed(false)
		handled = true

	var released_btns: Array[StringName] = []
	for key in _button_touch_ids.keys():
		if int(_button_touch_ids[key]) == finger_id:
			released_btns.append(key as StringName)
	for btn_id in released_btns:
		_button_touch_ids.erase(btn_id)
		handled = true

	if handled:
		_request_redraw()
	return handled


func _is_touch_claimed(finger_id: int) -> bool:
	if finger_id == _move_touch_id or finger_id == _aim_touch_id:
		return true
	for key in _button_touch_ids.keys():
		if int(_button_touch_ids[key]) == finger_id:
			return true
	return false


func _hit_test_button(pos: Vector2) -> StringName:
	var best_btn: StringName = &""
	var best_dist_sq: float = INF
	for btn_id in [BTN_SHOVE, BTN_DASH, BTN_RELOAD]:
		var center: Vector2 = _button_centers.get(btn_id, Vector2.ZERO) as Vector2
		var hit_r: float = float(_button_hit_radii.get(btn_id, 0.0))
		var dist_sq: float = pos.distance_squared_to(center)
		if dist_sq <= hit_r * hit_r and dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			best_btn = btn_id
	return best_btn


func _update_move_stick() -> void:
	var offset: Vector2 = _move_current - _move_origin
	var radius: float = maxf(_move_radius, 1.0)
	var norm_dist: float = offset.length() / radius

	if norm_dist < STICK_DEADZONE:
		_move_output = Vector2.ZERO
	else:
		var mag: float = clampf((norm_dist - STICK_DEADZONE) / maxf(STICK_FULL_RANGE - STICK_DEADZONE, 0.001), 0.0, 1.0)
		_move_output = offset.normalized() * mag

	var p: Node = _resolve_player()
	if p != null and p.has_method("set_virtual_move_input"):
		p.set_virtual_move_input(_move_output)


func _update_aim_stick() -> void:
	var offset: Vector2 = _aim_current - _aim_origin
	var radius: float = maxf(_aim_radius, 1.0)
	var norm_dist: float = offset.length() / radius

	var p: Node = _resolve_player()
	if norm_dist >= STICK_DEADZONE:
		var dir: Vector2 = offset.normalized()
		_aim_output = dir
		if p != null and p.has_method("set_virtual_aim_direction"):
			p.set_virtual_aim_direction(dir)
	else:
		_aim_output = Vector2.ZERO

	var should_fire: bool = norm_dist >= AIM_AUTO_FIRE_THRESHOLD
	if should_fire != _aim_firing:
		_aim_firing = should_fire
		if p != null and p.has_method("set_virtual_fire_pressed"):
			p.set_virtual_fire_pressed(_aim_firing)


func _trigger_button(btn_id: StringName) -> void:
	var p: Node = _resolve_player()
	if p == null:
		return

	match btn_id:
		BTN_SHOVE:
			if p.has_method("perform_shove_parry"):
				var shove_dir: Vector2 = _get_player_aim_direction(p)
				p.perform_shove_parry(shove_dir)
		BTN_DASH:
			if p.has_method("perform_dash"):
				var dash_dir: Vector2 = _move_output if _move_output.length_squared() > 0.0001 else _get_player_aim_direction(p)
				p.perform_dash(dash_dir)
		BTN_RELOAD:
			if p.has_method("request_reload"):
				p.request_reload()


func _get_player_aim_direction(p: Node) -> Vector2:
	var aim_val: Variant = p.get("aim_direction")
	if aim_val is Vector2:
		var v := aim_val as Vector2
		if v.length_squared() > 0.0001:
			return v.normalized()
	return Vector2.RIGHT


func _get_player_dash_cooldown_remaining() -> float:
	var p: Node = _resolve_player()
	if p != null and p.has_method("get_dash_cooldown_remaining"):
		return maxf(float(p.get_dash_cooldown_remaining()), 0.0)
	return 0.0


func _get_player_dash_cooldown_max() -> float:
	var p: Node = _resolve_player()
	if p != null:
		var val: Variant = p.get("dash_cooldown")
		if val is float or val is int:
			return maxf(float(val), 0.001)
	return 1.4


func _get_player_shove_cooldown_remaining() -> float:
	var p: Node = _resolve_player()
	if p != null and p.has_method("get_shove_cooldown_remaining"):
		return maxf(float(p.get_shove_cooldown_remaining()), 0.0)
	return 0.0


func _get_player_shove_cooldown_max() -> float:
	var p: Node = _resolve_player()
	if p != null:
		var val: Variant = p.get("shove_cooldown")
		if val is float or val is int:
			return maxf(float(val), 0.001)
	return 0.85


func _on_parry_landed(_position: Vector2, _direction: Vector2, _parried_target: Node) -> void:
	_dash_flash_timer = DASH_PARRY_FLASH_DURATION
	_request_redraw()


func _on_ammo_changed(current: int, max_ammo: int, overcharged: bool) -> void:
	_ammo_current = current
	_ammo_max = maxi(max_ammo, 1)
	_ammo_overcharged = overcharged
	_request_redraw()


func _on_reload_progress_changed(progress: float, active: bool, sweet_spot_start: float, sweet_spot_end: float) -> void:
	_reload_progress = clampf(progress, 0.0, 1.0)
	_is_reloading = active
	_sweet_spot_start = clampf(sweet_spot_start, 0.0, 1.0)
	_sweet_spot_end = clampf(sweet_spot_end, _sweet_spot_start, 1.0)
	_request_redraw()


func _on_active_reload_triggered(result: StringName) -> void:
	if result == &"hit":
		_reload_flash_color = COLOR_CYAN
		_reload_flash_timer = RELOAD_RESULT_FLASH_DURATION
	elif result == &"miss":
		_reload_flash_color = COLOR_JAM
		_reload_flash_timer = RELOAD_RESULT_FLASH_DURATION
	_request_redraw()


func _on_player_died() -> void:
	_show_on_restart = _touch_visible
	_run_over = true
	set_touch_visible(false)


func _on_run_started(_run_seed: int, _is_daily: bool) -> void:
	if _run_over:
		_run_over = false
		set_touch_visible(_show_on_restart)
	_dash_flash_timer = 0.0
	_reload_flash_timer = 0.0
	_is_reloading = false
	_reload_progress = 0.0
	_ammo_overcharged = false
	_sync_initial_player_state()
	_request_redraw()


func _request_redraw() -> void:
	if _draw_overlay != null:
		_draw_overlay.queue_redraw()


func _on_overlay_draw() -> void:
	if not _touch_visible or _draw_overlay == null:
		return

	_draw_move_stick()
	_draw_aim_stick()
	_draw_shove_button()
	_draw_dash_button()
	_draw_reload_button()


func _draw_move_stick() -> void:
	var c: Control = _draw_overlay
	var origin: Vector2 = _move_origin if _move_active else _move_rest_center
	var nub_pos: Vector2 = origin
	if _move_active:
		nub_pos = origin + (_move_current - origin).limit_length(_move_radius)

	var base_alpha: float = 0.72 if _move_active else 0.24
	var ring_color: Color = Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.78 if _move_active else 0.28)
	var fill_color: Color = Color(COLOR_SLATE.r, COLOR_SLATE.g, COLOR_SLATE.b, 0.42 if _move_active else 0.20)
	var nub_color: Color = Color(COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b, 0.90 if _move_active else 0.30)

	c.draw_circle(origin, _move_radius, fill_color)
	c.draw_arc(origin, _move_radius, 0.0, TAU, 40, ring_color, 2.5 * _ui_scale, true)
	# Subtle deadzone + full-speed guides while active
	if _move_active:
		c.draw_arc(origin, _move_radius * STICK_FULL_RANGE, 0.0, TAU, 32, Color(COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b, 0.16), 1.5 * _ui_scale, true)
		c.draw_line(origin, nub_pos, Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, base_alpha * 0.65), 3.0 * _ui_scale, true)

	var nub_r: float = _move_radius * 0.34
	c.draw_circle(nub_pos, nub_r, Color(COLOR_DEEP.r, COLOR_DEEP.g, COLOR_DEEP.b, 0.75 if _move_active else 0.32))
	c.draw_arc(nub_pos, nub_r, 0.0, TAU, 24, nub_color, 2.2 * _ui_scale, true)
	if _move_active and _move_output.length_squared() > 0.0001:
		c.draw_circle(nub_pos, nub_r * 0.35, Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.9))


func _draw_aim_stick() -> void:
	var c: Control = _draw_overlay
	var origin: Vector2 = _aim_origin if _aim_active else _aim_rest_center
	var nub_pos: Vector2 = origin
	if _aim_active:
		nub_pos = origin + (_aim_current - origin).limit_length(_aim_radius)

	var ring_col: Color = COLOR_CYAN if _aim_firing else (Color(COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b, 0.72) if _aim_active else Color(COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b, 0.24))
	var fill_col: Color = Color(COLOR_SLATE.r, COLOR_SLATE.g, COLOR_SLATE.b, 0.45 if _aim_active else 0.20)
	var fire_ring_alpha: float = 0.65 if _aim_firing else (0.30 if _aim_active else 0.14)

	c.draw_circle(origin, _aim_radius, fill_col)
	c.draw_arc(origin, _aim_radius, 0.0, TAU, 40, ring_col, (3.2 if _aim_firing else 2.2) * _ui_scale, true)
	# 40% auto-fire threshold guide ring
	c.draw_arc(origin, _aim_radius * AIM_AUTO_FIRE_THRESHOLD, 0.0, TAU, 28, Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, fire_ring_alpha), 1.6 * _ui_scale, true)

	if _aim_active:
		c.draw_line(origin, nub_pos, Color(ring_col.r, ring_col.g, ring_col.b, 0.55), 2.5 * _ui_scale, true)

	var nub_r: float = _aim_radius * 0.32
	var nub_edge: Color = COLOR_CYAN if _aim_firing else Color(COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b, 0.88 if _aim_active else 0.28)
	c.draw_circle(nub_pos, nub_r, Color(COLOR_DEEP.r, COLOR_DEEP.g, COLOR_DEEP.b, 0.75 if _aim_active else 0.32))
	c.draw_arc(nub_pos, nub_r, 0.0, TAU, 24, nub_edge, 2.2 * _ui_scale, true)
	if _aim_firing:
		c.draw_circle(nub_pos, nub_r * 0.42, Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.92))


func _draw_shove_button() -> void:
	var center: Vector2 = _button_centers.get(BTN_SHOVE, Vector2.ZERO) as Vector2
	var radius: float = float(_button_radii.get(BTN_SHOVE, SHOVE_RADIUS_BASE * _ui_scale))
	var pressed: bool = _button_touch_ids.has(BTN_SHOVE)
	var cd_rem: float = _get_player_shove_cooldown_remaining()
	var cd_max: float = _get_player_shove_cooldown_max()
	var on_cd: bool = cd_rem > 0.001

	var fill: Color = Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.28) if pressed else Color(COLOR_SLATE.r, COLOR_SLATE.g, COLOR_SLATE.b, 0.62 if not on_cd else 0.42)
	var border: Color = COLOR_CYAN if (pressed or not on_cd) else Color(COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b, 0.32)
	var label_col: Color = COLOR_WHITE if not on_cd else Color(COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b, 0.45)

	_draw_action_button(center, radius, fill, border, "SHOVE", label_col, cd_rem, cd_max, 0.0)


func _draw_dash_button() -> void:
	var center: Vector2 = _button_centers.get(BTN_DASH, Vector2.ZERO) as Vector2
	var radius: float = float(_button_radii.get(BTN_DASH, DASH_RADIUS_BASE * _ui_scale))
	var pressed: bool = _button_touch_ids.has(BTN_DASH)
	var cd_rem: float = _get_player_dash_cooldown_remaining()
	var cd_max: float = _get_player_dash_cooldown_max()
	var on_cd: bool = cd_rem > 0.001
	var flash_ratio: float = clampf(_dash_flash_timer / DASH_PARRY_FLASH_DURATION, 0.0, 1.0)

	var fill: Color = Color(COLOR_SLATE.r, COLOR_SLATE.g, COLOR_SLATE.b, 0.62 if not on_cd else 0.40)
	if pressed:
		fill = Color(COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b, 0.26)
	if flash_ratio > 0.0:
		fill = fill.lerp(Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.65), flash_ratio)

	var border: Color = COLOR_WHITE if not on_cd else Color(COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b, 0.30)
	if flash_ratio > 0.0:
		border = COLOR_CYAN
	var label_col: Color = COLOR_CYAN if flash_ratio > 0.25 else (COLOR_WHITE if not on_cd else Color(COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b, 0.45))

	_draw_action_button(center, radius, fill, border, "DASH", label_col, cd_rem, cd_max, flash_ratio)


func _draw_reload_button() -> void:
	var c: Control = _draw_overlay
	var center: Vector2 = _button_centers.get(BTN_RELOAD, Vector2.ZERO) as Vector2
	var radius: float = float(_button_radii.get(BTN_RELOAD, RELOAD_RADIUS_BASE * _ui_scale))
	var pressed: bool = _button_touch_ids.has(BTN_RELOAD)
	var in_sweet: bool = is_reload_in_sweet_spot()
	var pulsing: bool = is_reload_pulsing()
	var pulse: float = (sin(_pulse_phase) * 0.5 + 0.5) if pulsing else 0.0
	var flash_ratio: float = clampf(_reload_flash_timer / RELOAD_RESULT_FLASH_DURATION, 0.0, 1.0)

	var fill: Color = Color(COLOR_SLATE.r, COLOR_SLATE.g, COLOR_SLATE.b, 0.56 if pulsing else 0.36)
	var border: Color = Color(COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b, 0.42 + pulse * 0.42)
	var label_col: Color = Color(COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b, 0.72 + pulse * 0.28)
	var label_text: String = "RELOAD"

	if in_sweet:
		fill = Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.42)
		border = COLOR_CYAN
		label_col = COLOR_WHITE
		label_text = "NOW!"
	elif _is_reloading:
		border = Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.55 + pulse * 0.35)
		label_text = "WAIT"
	elif pulsing:
		border = COLOR_WARN.lerp(COLOR_WHITE, pulse * 0.4)
		label_col = COLOR_WHITE
		if _ammo_current <= 0:
			label_text = "EMPTY"

	if _ammo_overcharged and not _is_reloading and flash_ratio <= 0.0:
		border = border.lerp(COLOR_CYAN, 0.65)

	if pressed:
		fill = fill.lerp(COLOR_CYAN, 0.32)

	if flash_ratio > 0.0:
		fill = fill.lerp(Color(_reload_flash_color.r, _reload_flash_color.g, _reload_flash_color.b, 0.55), flash_ratio)
		border = _reload_flash_color

	# Pulse halo ring when mag <= 50% or reloading
	if pulsing:
		var halo_r: float = radius + (4.0 + pulse * 7.0) * _ui_scale
		var halo_col: Color = COLOR_CYAN if in_sweet else (COLOR_WARN if not _is_reloading else COLOR_CYAN)
		halo_col.a = (0.35 + pulse * 0.40) if in_sweet else (0.20 + pulse * 0.32)
		c.draw_arc(center, halo_r, 0.0, TAU, 36, halo_col, (2.6 if in_sweet else 1.8) * _ui_scale, true)

	_draw_action_button(center, radius, fill, border, label_text, label_col, 0.0, 1.0, flash_ratio, _reload_flash_color)

	# Reload progress + sweet-spot arc around button
	if _is_reloading:
		var arc_r: float = radius - 4.0 * _ui_scale
		var start_a: float = -PI * 0.5
		c.draw_arc(center, arc_r, start_a, start_a + TAU, 36, Color(COLOR_DEEP.r, COLOR_DEEP.g, COLOR_DEEP.b, 0.9), 9.0 * _ui_scale, true)
		var ss_a0: float = start_a + TAU * _sweet_spot_start
		var ss_a1: float = start_a + TAU * _sweet_spot_end
		c.draw_arc(center, arc_r, ss_a0, ss_a1, 16, COLOR_WHITE if in_sweet else (COLOR_CYAN if _can_attempt_reload() else COLOR_SLATE), 9.0 * _ui_scale, true)
		if _reload_progress > 0.005:
			var prog_a: float = start_a + TAU * _reload_progress
			var prog_col: Color = COLOR_CYAN if in_sweet else COLOR_WHITE
			c.draw_arc(center, arc_r, start_a, prog_a, maxi(int(36.0 * _reload_progress), 4), prog_col, 4.0 * _ui_scale, true)
			c.draw_circle(center + Vector2.from_angle(prog_a) * arc_r, 6.0 * _ui_scale, prog_col)


func _draw_action_button(
	center: Vector2,
	radius: float,
	fill_color: Color,
	border_color: Color,
	label_text: String,
	label_color: Color,
	cd_remaining: float,
	cd_max: float,
	flash_ratio: float,
	flash_color: Color = COLOR_CYAN
) -> void:
	var c: Control = _draw_overlay
	c.draw_circle(center, radius, fill_color)
	c.draw_arc(center, radius, 0.0, TAU, 40, border_color, (3.0 if flash_ratio > 0.0 else 2.2) * _ui_scale, true)

	if cd_remaining > 0.001 and cd_max > 0.001:
		var ratio: float = clampf(cd_remaining / cd_max, 0.0, 1.0)
		var start_angle: float = -PI * 0.5
		var end_angle: float = start_angle + TAU * ratio
		# Dimming wedge + countdown arc
		c.draw_circle(center, radius - 1.5 * _ui_scale, Color(COLOR_DEEP.r, COLOR_DEEP.g, COLOR_DEEP.b, 0.52 * ratio))
		c.draw_arc(center, radius - 4.0 * _ui_scale, start_angle, end_angle, maxi(int(36.0 * ratio), 6), Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.85), 4.0 * _ui_scale, true)

	if flash_ratio > 0.0:
		var ring_r: float = radius + (1.0 - flash_ratio) * 14.0 * _ui_scale
		c.draw_arc(center, ring_r, 0.0, TAU, 36, Color(flash_color.r, flash_color.g, flash_color.b, flash_ratio * 0.9), 3.0 * _ui_scale, true)

	var font: Font = UiKit.DISPLAY_FONT
	if font != null:
		var font_size: int = int(round(radius * 0.44))
		var text_size: Vector2 = font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
		var baseline_y: float = center.y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
		if cd_remaining > 0.05:
			baseline_y -= 6.0 * _ui_scale
			var cd_text: String = "%.1f" % cd_remaining
			var cd_font_size: int = maxi(font_size - 2, 10)
			var cd_size: Vector2 = font.get_string_size(cd_text, HORIZONTAL_ALIGNMENT_CENTER, -1, cd_font_size)
			var cd_y: float = center.y + font.get_ascent(cd_font_size) + 4.0 * _ui_scale
			c.draw_string(font, Vector2(center.x - cd_size.x * 0.5, cd_y), cd_text, HORIZONTAL_ALIGNMENT_CENTER, -1, cd_font_size, Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.92))
		c.draw_string(font, Vector2(center.x - text_size.x * 0.5, baseline_y), label_text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size, label_color)
