class_name Reticle
extends CanvasLayer
## Ammo and Active Reload in one fixed spot under the ship, on every device. The magazine
## bar turns into the reload bar when the gun runs dry, so there is only one place to look.
## With a mouse it also draws the crosshair, which only hints at low ammo by color.

const LOW_AMMO_RATIO: float = 0.25
const CRITICAL_ROUNDS: int = 3
const SHIP_DROP: float = 54.0
const SCREEN_MARGIN: float = 16.0
## Phones show the same picture on a much smaller screen.
const TOUCH_SCALE: float = 1.3

## Thin while there is plenty of ammo, so it hardly covers enemies right below the ship.
const AMMO_SIZE: Vector2 = Vector2(144.0, 5.0)
const LOW_AMMO_HEIGHT: float = 15.0
const PIP_FILL: float = 0.68

const BAR_SIZE: Vector2 = Vector2(184.0, 17.0)
const PLAYHEAD_WIDTH: float = 6.0
const PLAYHEAD_OVERHANG: float = 8.0
const POP_DURATION: float = 0.1
const RESULT_DURATION: float = 0.2

## Room kept beside the bar for the reload streak.
const STREAK_WIDTH: float = 62.0
const STREAK_LOST_DURATION: float = 0.7

## The cue comes this long before the sweet spot, so a press in reaction to it lands inside.
const CUE_LEAD: float = 0.1
const CUE_VIBRATION_MS: int = 35
const JAM_VIBRATION_MS: int = 140

const CROSSHAIR_INNER: float = 6.0
const CROSSHAIR_OUTER: float = 15.0

const INK: Color = Color(0.02, 0.027, 0.043)
const TRACK: Color = Color(0.24, 0.28, 0.36)
const SPENT: Color = Color(0.17, 0.2, 0.26)
const WHITE: Color = Color.WHITE
const CYAN: Color = Color(0.0, 0.960784, 1.0)
const ORANGE: Color = Color(1.0, 0.52, 0.16)
const CRIMSON: Color = Color(1.0, 0.117647, 0.337255)

var _player: Player = null
var _reload_age: float = 0.0
var _result_timer: float = 0.0
var _cue_played: bool = false
var _streak_pop_timer: float = 0.0
var _lost_streak: int = 0
var _lost_streak_timer: float = 0.0

@onready var _canvas: Node2D = $Canvas


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_canvas.visible = false
	_canvas.draw.connect(_on_draw)
	EventBus.active_reload_triggered.connect(_on_active_reload_triggered)
	EventBus.reload_streak_changed.connect(_on_reload_streak_changed)
	EventBus.run_started.connect(func(_run_seed: int, _is_daily: bool) -> void: _lost_streak_timer = 0.0)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(Player.GROUP_NAME) as Player
	var playing: bool = _player != null and not _player.is_dead and not get_tree().paused
	_canvas.visible = playing
	var hide_cursor: bool = playing and not TouchInput.active
	var wanted: Input.MouseMode = Input.MOUSE_MODE_HIDDEN if hide_cursor else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != wanted:
		Input.mouse_mode = wanted
	if not playing:
		return
	_reload_age = _reload_age + delta if _player.weapon.is_reloading() else 0.0
	_update_cue(_player.weapon)
	_result_timer = maxf(_result_timer - delta, 0.0)
	_streak_pop_timer = maxf(_streak_pop_timer - delta, 0.0)
	_lost_streak_timer = maxf(_lost_streak_timer - delta, 0.0)
	_canvas.queue_redraw()


func _on_active_reload_triggered(result: StringName) -> void:
	_result_timer = RESULT_DURATION if result == &"hit" else 0.0
	if result == &"miss":
		_vibrate(JAM_VIBRATION_MS)


func _on_reload_streak_changed(streak: int, previous: int) -> void:
	if streak > 0:
		_streak_pop_timer = RESULT_DURATION
		_lost_streak_timer = 0.0
	elif previous > 1:
		_lost_streak = previous
		_lost_streak_timer = STREAK_LOST_DURATION


## Sound and vibration just before the sweet spot, so it can be hit without watching the bar.
func _update_cue(weapon: WeaponPulseCarbine) -> void:
	if not weapon.is_reloading():
		_cue_played = false
		return
	var cue_at: float = weapon.get_effective_sweet_spot().x - CUE_LEAD
	if _cue_played or not weapon.can_attempt_active_reload() or weapon.get_reload_elapsed() < cue_at:
		return
	_cue_played = true
	JuiceManager.play_sfx(&"ammo_low", 1.9, -3.0)
	_vibrate(CUE_VIBRATION_MS)


func _vibrate(duration_ms: int) -> void:
	if TouchInput.active and GameSettings.vibration_enabled:
		Input.vibrate_handheld(duration_ms)


func _on_draw() -> void:
	if not is_instance_valid(_player):
		return
	var weapon: WeaponPulseCarbine = _player.weapon
	var ui_scale: float = TOUCH_SCALE if TouchInput.active else 1.0
	if not TouchInput.active:
		_draw_crosshair(weapon, _canvas.get_viewport().get_mouse_position())

	# Drawn in a scaled space centered on the bar, so every size below stays in base units.
	var ship: Vector2 = _player.get_global_transform_with_canvas().origin
	_canvas.draw_set_transform(_place_bar(ship, ui_scale), 0.0, Vector2(ui_scale, ui_scale))
	if weapon.is_reloading() or _result_timer > 0.0:
		_draw_reload_bar(weapon, Vector2.ZERO)
	else:
		_draw_ammo(weapon)
	_draw_streak()
	_canvas.draw_set_transform(Vector2.ZERO)


## Under the ship, or above it near the bottom edge. Always fully on screen.
func _place_bar(ship: Vector2, ui_scale: float = 1.0) -> Vector2:
	var view: Vector2 = _canvas.get_viewport_rect().size
	var half: Vector2 = (BAR_SIZE * 0.5 + Vector2(STREAK_WIDTH, 0.0)) * ui_scale + Vector2(SCREEN_MARGIN, SCREEN_MARGIN)
	var y: float = ship.y + SHIP_DROP * ui_scale
	if y > view.y - half.y:
		y = ship.y - SHIP_DROP * ui_scale
	return Vector2(clampf(ship.x, half.x, view.x - half.x), clampf(y, half.y, view.y - half.y))


func _is_low(weapon: WeaponPulseCarbine) -> bool:
	return weapon.get_ammo_ratio() <= LOW_AMMO_RATIO


func _ammo_color(weapon: WeaponPulseCarbine) -> Color:
	if weapon.is_overcharged():
		return CYAN
	if weapon.get_current_ammo() <= CRITICAL_ROUNDS:
		return CRIMSON
	return ORANGE if _is_low(weapon) else WHITE


func _draw_crosshair(weapon: WeaponPulseCarbine, at: Vector2) -> void:
	var color: Color = TRACK.lightened(0.35) if weapon.is_reloading() else _ammo_color(weapon)
	for pass_color: Color in [INK, color]:
		var grow: float = 2.5 if pass_color == INK else 0.0
		for direction: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
			var from: Vector2 = at + direction * (CROSSHAIR_INNER - grow)
			_canvas.draw_line(from, at + direction * (CROSSHAIR_OUTER + grow), pass_color, 3.0 + grow * 2.0)
		_canvas.draw_rect(Rect2(at, Vector2.ZERO).grow(1.5 + grow), pass_color)


func _draw_ammo(weapon: WeaponPulseCarbine) -> void:
	var rounds: int = weapon.get_current_ammo()
	var capacity: int = maxi(weapon.get_max_ammo(), 1)
	var low: bool = _is_low(weapon)
	var color: Color = _ammo_color(weapon)
	var frame: Rect2 = _centered(Vector2.ZERO, AMMO_SIZE)
	_canvas.draw_rect(frame.grow(2.5), INK)
	# Runs out toward the left, like a health bar. The last rounds stand taller than the frame.
	var step: float = AMMO_SIZE.x / float(capacity)
	for i: int in capacity:
		var is_live: bool = i < rounds
		var height: float = LOW_AMMO_HEIGHT if is_live and low else AMMO_SIZE.y
		var pip := Rect2(frame.position.x + step * (float(i) + (1.0 - PIP_FILL) * 0.5), -height * 0.5, step * PIP_FILL, height)
		if is_live and low:
			_canvas.draw_rect(pip.grow(2.0), INK)
		_canvas.draw_rect(pip, color if is_live else SPENT)
	if low:
		var font: Font = UiKit.DISPLAY_FONT
		var origin := Vector2(frame.end.x + 10.0, 13.0)
		_canvas.draw_string_outline(font, origin, str(rounds), HORIZONTAL_ALIGNMENT_LEFT, -1, 36, 10, INK)
		_canvas.draw_string(font, origin, str(rounds), HORIZONTAL_ALIGNMENT_LEFT, -1, 36, color)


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
	var is_open: bool = weapon.can_attempt_active_reload()
	var is_live: bool = is_open and progress >= window.x and progress <= window.y

	_canvas.draw_rect(bar.grow(4.0), INK)
	_canvas.draw_rect(bar, CRIMSON.darkened(0.45) if jammed else TRACK)
	var block := Rect2(bar.position.x + bar.size.x * window.x, bar.position.y, bar.size.x * (window.y - window.x), bar.size.y)
	if is_live:
		block = block.grow(6.0)
		_canvas.draw_rect(block.grow(4.0), INK)
	_canvas.draw_rect(block, WHITE if is_live else (CYAN if is_open else SPENT))

	var playhead := Rect2(
		bar.position.x + bar.size.x * progress - PLAYHEAD_WIDTH * 0.5,
		bar.position.y - PLAYHEAD_OVERHANG,
		PLAYHEAD_WIDTH,
		bar.size.y + PLAYHEAD_OVERHANG * 2.0
	)
	_canvas.draw_rect(playhead.grow(3.0), INK)
	_canvas.draw_rect(playhead, CRIMSON if jammed else (CYAN if is_live else WHITE))


## "x3" left of the bar from the second hit on. A lost streak hangs there in crimson, struck out.
func _draw_streak() -> void:
	var lost: bool = _lost_streak_timer > 0.0
	var streak: int = _lost_streak if lost else RunState.reload_streak
	if streak < 2:
		return
	var at_max: bool = streak >= RunState.RELOAD_STREAK_MAX
	var color: Color = CRIMSON if lost else (WHITE if at_max else CYAN)
	var font_size: int = 42 if _streak_pop_timer > 0.0 else 32
	var text: String = "x%d" % streak
	var width: float = UiKit.DISPLAY_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var origin := Vector2(-BAR_SIZE.x * 0.5 - 12.0 - width, float(font_size) * 0.36)
	_canvas.draw_string_outline(UiKit.DISPLAY_FONT, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 10, INK)
	_canvas.draw_string(UiKit.DISPLAY_FONT, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	if lost:
		_canvas.draw_line(Vector2(origin.x - 5.0, 0.0), Vector2(origin.x + width + 5.0, 0.0), INK, 9.0)
		_canvas.draw_line(Vector2(origin.x - 4.0, 0.0), Vector2(origin.x + width + 4.0, 0.0), CRIMSON, 4.0)


func _centered(center: Vector2, size: Vector2) -> Rect2:
	return Rect2(center - size * 0.5, size)
