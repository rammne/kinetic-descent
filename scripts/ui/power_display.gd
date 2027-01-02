class_name PowerDisplay
extends CanvasLayer
## The two loudest things on screen: the title that slams in when the ship gains a power, and the
## counter that climbs while Overclocks chain kills on their own.

const FONT: Font = preload("res://assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf")
const INK: Color = Color(0.02, 0.027, 0.043)
const COLOR_FUSION: Color = Color(1.0, 0.86, 0.3)
const TITLE_DURATION: float = 0.85
const FUSION_DURATION: float = 1.35
const WIPE: float = 0.1

## Seconds without an Overclock kill before the chain is over.
const CHAIN_WINDOW: float = 0.75
const CHAIN_SHOWN_FROM: int = 8
const CHAIN_LINGER: float = 0.7
const CHAIN_TIERS: Array[int] = [20, 50, 100]
const CHAIN_NAMES: Array[String] = ["CHAIN", "CHAIN REACTION", "MELTDOWN", "EXTINCTION"]
const CHAIN_COLORS: Array[Color] = [Color.WHITE, Color(0.35, 0.85, 1.0), Color(1.0, 0.8, 0.16), Color(1.0, 0.2, 0.36)]

var chain: int = 0
var _chain_timer: float = 0.0
var _shown_chain: int = 0
var _linger: float = 0.0
var _punch: float = 0.0

var _title: String = ""
var _subtitle: String = ""
var _title_color: Color = Color.WHITE
var _title_age: float = 0.0
var _title_life: float = 0.0

var _was_busy: bool = false
var _canvas: Control = null


func _ready() -> void:
	# Above the HUD and objective arrow, below the touch buttons.
	layer = 16
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_on_draw)
	add_child(_canvas)
	EventBus.overclock_installed.connect(_on_overclock_installed)
	EventBus.overclock_fused.connect(_on_overclock_fused)
	EventBus.enemy_died.connect(_on_enemy_died)
	EventBus.run_started.connect(func(_run_seed: int, _is_daily: bool) -> void: _clear())
	EventBus.player_died.connect(_clear)


func _process(delta: float) -> void:
	var real_delta: float = minf(delta / maxf(Engine.time_scale, 0.001), 0.05)
	if chain > 0:
		_chain_timer -= delta
		if _chain_timer <= 0.0:
			chain = 0
			_linger = CHAIN_LINGER
	elif _linger > 0.0:
		_linger -= real_delta
	_punch = move_toward(_punch, 0.0, real_delta * 6.0)
	_title_age += real_delta
	var is_busy: bool = chain > 0 or _linger > 0.0 or _title_age < _title_life
	# One last redraw after the end wipes the screen clean.
	if is_busy or _was_busy:
		_canvas.queue_redraw()
	_was_busy = is_busy


static func get_chain_tier(count: int) -> int:
	var tier: int = 0
	for needed: int in CHAIN_TIERS:
		if count >= needed:
			tier += 1
	return tier


func _clear() -> void:
	chain = 0
	_shown_chain = 0
	_linger = 0.0
	_title_life = 0.0


func _on_overclock_installed(overclock: Resource, _position: Vector2) -> void:
	var mod := overclock as OverclockResource
	var notes: Array[String] = ["INSTALLED", "UPGRADED", "MAXED OUT"]
	_show_title(mod.get_card_title(), notes[mod.level - 1], mod.accent_color, TITLE_DURATION)


func _on_overclock_fused(fusion: Dictionary, _position: Vector2) -> void:
	var parts: Array[String] = []
	for id: StringName in fusion["parts"]:
		parts.append((id as String).capitalize().to_upper())
	_show_title(fusion["name"], " + ".join(parts), COLOR_FUSION, FUSION_DURATION)


func _show_title(title: String, subtitle: String, color: Color, life: float) -> void:
	_title = title.to_upper()
	_subtitle = subtitle
	_title_color = color
	_title_age = 0.0
	_title_life = life


## Only kills made by Overclocks count. Shots from the gun keep neither side of the chain alive.
func _on_enemy_died(enemy: Node, _archetype: StringName, pos: Vector2, _base_points: int) -> void:
	if enemy == null or RunState.active_overclocks.is_empty():
		return
	var shot: Projectile = Projectile.get_killer(enemy)
	if shot != null and shot.split_generation == 0 and not shot.is_from_overclock:
		return
	var tier_before: int = get_chain_tier(chain)
	chain += 1
	_shown_chain = chain
	_chain_timer = CHAIN_WINDOW
	_punch = 1.0
	var tier: int = get_chain_tier(chain)
	if tier > tier_before:
		JuiceManager.trigger_chain_tier(pos, tier, CHAIN_COLORS[tier])


func _on_draw() -> void:
	_draw_chain()
	_draw_title()


func _draw_chain() -> void:
	if _shown_chain < CHAIN_SHOWN_FROM or (chain == 0 and _linger <= 0.0):
		return
	var tier: int = get_chain_tier(_shown_chain)
	var color: Color = CHAIN_COLORS[tier]
	# Shrinks away at the end instead of fading.
	var size: float = (1.0 + 0.4 * _punch) * (1.0 if chain > 0 else minf(_linger / 0.15, 1.0))
	if size < 0.05:
		return
	var right_edge: float = _canvas.size.x - 46.0
	_canvas.draw_set_transform(Vector2(right_edge, _canvas.size.y * 0.4), -0.07, Vector2(size, size))
	var number: String = "x%d" % _shown_chain
	var font_size: int = 74 + 14 * tier
	_text(number, Vector2(-FONT.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, 0.0), font_size, color)
	var label: String = CHAIN_NAMES[tier]
	_text(label, Vector2(-FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x, 28.0), 27, Color.WHITE)
	_canvas.draw_set_transform(Vector2.ZERO)


func _text(text: String, at: Vector2, font_size: int, color: Color) -> void:
	_canvas.draw_string_outline(FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 12, INK)
	_canvas.draw_string(FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## A slanted band wipes across the screen, the name slams onto it, then the band wipes off.
func _draw_title() -> void:
	if _title_age >= _title_life:
		return
	var view: Vector2 = _canvas.size
	var enter: float = clampf(_title_age / WIPE, 0.0, 1.0)
	var leave: float = clampf((_title_age - _title_life + WIPE) / WIPE, 0.0, 1.0)
	var is_fusion: bool = _title_life == FUSION_DURATION
	var middle: float = view.y * 0.2
	var half: float = 44.0 if is_fusion else 33.0
	var from_x: float = -80.0 + (view.x + 160.0) * leave
	var to_x: float = -80.0 + (view.x + 160.0) * enter
	_band(from_x, to_x, middle, half + 7.0, INK)
	_band(from_x, to_x, middle, half, _title_color)
	if _title_age < WIPE * 0.6 or leave > 0.4:
		return
	var land: float = clampf((_title_age - WIPE * 0.6) / 0.12, 0.0, 1.0)
	var size: float = lerpf(2.1, 1.0, 1.0 - (1.0 - land) * (1.0 - land))
	var font_size: int = 74 if is_fusion else 54
	# Drifts slowly while it holds, so it never sits dead on the screen.
	_canvas.draw_set_transform(Vector2(view.x * 0.5 + 16.0 * _title_age, middle), -0.035, Vector2(size, size))
	var width: float = FONT.get_string_size(_title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	_canvas.draw_string(FONT, Vector2(-width * 0.5, float(font_size) * 0.24), _title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK)
	var sub_width: float = FONT.get_string_size(_subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x
	_text(_subtitle, Vector2(-sub_width * 0.5, half + 22.0), 25, Color.WHITE)
	_canvas.draw_set_transform(Vector2.ZERO)


func _band(from_x: float, to_x: float, middle: float, half: float, color: Color) -> void:
	if to_x - from_x < 2.0:
		return
	var tilt: float = 0.035
	var center: float = _canvas.size.x * 0.5
	var top_left := Vector2(from_x + 20.0, middle - half - (from_x - center) * tilt)
	var top_right := Vector2(to_x + 20.0, middle - half - (to_x - center) * tilt)
	_canvas.draw_colored_polygon(PackedVector2Array([top_left, top_right, top_right + Vector2(-40.0, half * 2.0), top_left + Vector2(-40.0, half * 2.0)]), color)
