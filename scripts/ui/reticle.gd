class_name Reticle
extends CanvasLayer
## Ammo and Active Reload, drawn where the player is already looking: on the mouse cursor,
## or around the ship when playing with touch. One tick per round, and a wide linear bar for
## the reload, because a marker moving at constant speed along a line is easy to time.

const LOW_AMMO_RATIO: float = 0.25
const CRITICAL_ROUNDS: int = 3
const RING_INNER: float = 19.0
const RING_OUTER: float = 27.0
const SHIP_RING_OFFSET: float = 15.0
const TICK_FILL: float = 0.66

const BAR_SIZE: Vector2 = Vector2(168.0, 16.0)
const BAR_DROP: float = 56.0
const SCREEN_MARGIN: float = 16.0
const PLAYHEAD_WIDTH: float = 6.0
const PLAYHEAD_OVERHANG: float = 9.0
const POP_DURATION: float = 0.1
const RESULT_DURATION: float = 0.2

const INK: Color = Color(0.02, 0.027, 0.043)
const TRACK: Color = Color(0.24, 0.28, 0.36)
const SPENT: Color = Color(0.17, 0.2, 0.26)
const WHITE: Color = Color.WHITE
const CYAN: Color = Color(0.0, 0.960784, 1.0)
const ORANGE: Color = Color(1.0, 0.52, 0.16)
const CRIMSON: Color = Color(1.0, 0.117647, 0.337255)

var _player: Player = null
var _touch_mode: bool = false
var _reload_age: float = 0.0
var _result_timer: float = 0.0

@onready var _canvas: Node2D = $Canvas


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_touch_mode = OS.has_feature("mobile")
	_canvas.visible = false
	_canvas.draw.connect(_on_draw)
	EventBus.active_reload_triggered.connect(_on_active_reload_triggered)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Follows the device in use, so a laptop with a touchscreen still gets the cursor version.
func _input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_touch_mode = true
	elif event is InputEventMouse:
		_touch_mode = false


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(Player.GROUP_NAME) as Player
	var playing: bool = _player != null and not _player.is_dead and not get_tree().paused
	_canvas.visible = playing
	var hide_cursor: bool = playing and not _touch_mode
	var wanted: Input.MouseMode = Input.MOUSE_MODE_HIDDEN if hide_cursor else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != wanted:
		Input.mouse_mode = wanted
	if not playing:
		return
	_reload_age = _reload_age + delta if _player.weapon.is_reloading() else 0.0
	_result_timer = maxf(_result_timer - delta, 0.0)
	_canvas.queue_redraw()


func _on_active_reload_triggered(result: StringName) -> void:
	_result_timer = RESULT_DURATION if result == &"hit" else 0.0


func _on_draw() -> void:
	if not is_instance_valid(_player):
		return
	var weapon: WeaponPulseCarbine = _player.weapon
	var anchor: Vector2 = _canvas.get_viewport().get_mouse_position()
	var ring_offset: float = 0.0
	if _touch_mode:
		anchor = _player.get_global_transform_with_canvas().origin
		ring_offset = SHIP_RING_OFFSET
	else:
		_canvas.draw_rect(Rect2(anchor - Vector2(4, 4), Vector2(8, 8)), INK)
		_canvas.draw_rect(Rect2(anchor - Vector2(2, 2), Vector2(4, 4)), WHITE)
	_draw_ammo(weapon, anchor, ring_offset)
	if weapon.is_reloading() or _result_timer > 0.0:
		_draw_reload_bar(weapon, _place_bar(anchor, BAR_DROP + ring_offset))


## Below the cursor, or above it near the bottom edge. Always fully on screen.
func _place_bar(anchor: Vector2, drop: float = BAR_DROP) -> Vector2:
	var view: Vector2 = _canvas.get_viewport_rect().size
	var half: float = BAR_SIZE.x * 0.5 + SCREEN_MARGIN
	var y: float = anchor.y + drop
	if y > view.y - SCREEN_MARGIN - BAR_SIZE.y:
		y = anchor.y - drop
	return Vector2(clampf(anchor.x, half, view.x - half), y)


func _draw_ammo(weapon: WeaponPulseCarbine, at: Vector2, ring_offset: float) -> void:
	var rounds: int = weapon.get_current_ammo()
	var capacity: int = maxi(weapon.get_max_ammo(), 1)
	var reloading: bool = weapon.is_reloading()
	var low: bool = float(rounds) <= float(capacity) * LOW_AMMO_RATIO
	var color: Color = WHITE
	if weapon.is_overcharged():
		color = CYAN
	elif rounds <= CRITICAL_ROUNDS:
		color = CRIMSON
	elif low:
		color = ORANGE

	var inner: float = RING_INNER + ring_offset
	var outer: float = RING_OUTER + ring_offset
	_canvas.draw_arc(at, (inner + outer) * 0.5, 0.0, TAU, 48, INK, outer - inner + 5.0)
	var step: float = TAU / float(capacity)
	for i: int in capacity:
		# The ring empties clockwise from the top, so the last rounds sit at the upper left.
		var is_live: bool = not reloading and i >= capacity - rounds
		var angle: float = -PI * 0.5 + step * (float(i) + 0.5)
		# The last rounds stick out of the ring, readable without looking straight at it.
		var reach: float = outer + (6.0 if is_live and low else 0.0)
		_draw_tick(at, angle, step * TICK_FILL * 0.5, inner, reach, color if is_live else SPENT)

	if low and not reloading:
		var font: Font = UiKit.DISPLAY_FONT
		var origin: Vector2 = at + Vector2(outer + 12.0, 13.0)
		_canvas.draw_string_outline(font, origin, str(rounds), HORIZONTAL_ALIGNMENT_LEFT, -1, 36, 10, INK)
		_canvas.draw_string(font, origin, str(rounds), HORIZONTAL_ALIGNMENT_LEFT, -1, 36, color)


func _draw_tick(at: Vector2, angle: float, half_width: float, inner: float, outer: float, color: Color) -> void:
	_canvas.draw_colored_polygon(PackedVector2Array([
		at + Vector2.from_angle(angle - half_width) * inner,
		at + Vector2.from_angle(angle - half_width) * outer,
		at + Vector2.from_angle(angle + half_width) * outer,
		at + Vector2.from_angle(angle + half_width) * inner,
	]), color)


func _draw_reload_bar(weapon: WeaponPulseCarbine, center: Vector2) -> void:
	var size: Vector2 = BAR_SIZE
	if not weapon.is_reloading():
		# Hit: the whole bar slams white, then snaps to a thin cyan line.
		var first_pose: bool = _result_timer > RESULT_DURATION * 0.5
		size *= Vector2(1.16, 1.5) if first_pose else Vector2(1.3, 0.35)
		_canvas.draw_rect(_centered(center, size).grow(4.0), INK)
		_canvas.draw_rect(_centered(center, size), WHITE if first_pose else CYAN)
		return

	var jammed: bool = weapon.is_jammed()
	if jammed:
		center.x += 4.0 if int(_reload_age * 30.0) % 2 == 0 else -4.0
	elif _reload_age < POP_DURATION:
		size *= 1.25
	var bar: Rect2 = _centered(center, size)
	var window: Vector2 = weapon.get_sweet_spot_norm()
	var progress: float = weapon.get_smooth_reload_progress()
	var is_live: bool = not jammed and progress >= window.x and progress <= window.y

	_canvas.draw_rect(bar.grow(4.0), INK)
	_canvas.draw_rect(bar, CRIMSON.darkened(0.45) if jammed else TRACK)
	var block := Rect2(bar.position.x + bar.size.x * window.x, bar.position.y, bar.size.x * (window.y - window.x), bar.size.y)
	if is_live:
		block = block.grow(6.0)
		_canvas.draw_rect(block.grow(4.0), INK)
	_canvas.draw_rect(block, WHITE if is_live else (TRACK if jammed else CYAN))

	var playhead := Rect2(
		bar.position.x + bar.size.x * progress - PLAYHEAD_WIDTH * 0.5,
		bar.position.y - PLAYHEAD_OVERHANG,
		PLAYHEAD_WIDTH,
		bar.size.y + PLAYHEAD_OVERHANG * 2.0
	)
	_canvas.draw_rect(playhead.grow(3.0), INK)
	_canvas.draw_rect(playhead, CRIMSON if jammed else (CYAN if is_live else WHITE))


func _centered(center: Vector2, size: Vector2) -> Rect2:
	return Rect2(center - size * 0.5, size)
