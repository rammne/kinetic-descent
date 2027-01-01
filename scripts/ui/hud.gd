extends CanvasLayer
## Minimalist high-contrast combat HUD overlay for Kinetic Descent (Issue #09).
## Decoupled via EventBus + RunState + optional "player" group initial sync.
## All Control nodes use MOUSE_FILTER_IGNORE so touch/mouse input passes through.

const COLOR_BG: Color = Color(0.0509804, 0.0627451, 0.0901961, 0.84) # #0D1017
const COLOR_TRACK: Color = Color(0.0862745, 0.1098039, 0.1568627, 0.92) # #161C28
const COLOR_BORDER_DIM: Color = Color(0.1882353, 0.2470588, 0.3411765, 0.90)
const COLOR_WHITE: Color = Color(1.0, 1.0, 1.0, 1.0) # #FFFFFF
const COLOR_MUTED: Color = Color(0.6588235, 0.7058824, 0.7843137, 0.88)
const COLOR_CYAN: Color = Color(0.0, 0.9607843, 1.0, 1.0) # #00F5FF
const COLOR_ORANGE: Color = Color(1.0, 0.4196078, 0.2078431, 1.0) # #FF6B35
const COLOR_CRIMSON: Color = Color(1.0, 0.1176471, 0.3372549, 1.0) # #FF1E56

const HP_SEGMENT_COUNT: int = 4
const TIER_NAMES: Array[String] = [
	"COLD",
	"WARM",
	"CHARGED",
	"SURGE",
	"OVERDRIVE",
]
const TIER_COLORS: Array[Color] = [
	Color(0.6588235, 0.7058824, 0.7843137, 1.0), # T1 Cold
	Color(1.0, 1.0, 1.0, 1.0), # T2 Warm
	Color(0.0, 0.9607843, 1.0, 1.0), # T3 Charged (#00F5FF)
	Color(1.0, 0.4196078, 0.2078431, 1.0), # T4 Surge (#FF6B35)
	Color(1.0, 0.1176471, 0.3372549, 1.0), # T5 OVERDRIVE (#FF1E56)
]

const CALLOUT_HOLD_DURATION: float = 0.55
const CALLOUT_FADE_DURATION: float = 0.28
const SCORE_DELTA_DURATION: float = 0.85
const RELOAD_FADE_DURATION: float = 0.18
const DAMAGE_FLASH_DURATION: float = 0.22
const SEGMENT_BREAK_DURATION: float = 0.38

var _max_hp: float = 100.0
var _current_hp: float = 100.0
var _segment_intact: Array[bool] = [true, true, true, true]

var _overdrive_multiplier: float = 1.0
var _overdrive_tier: int = 1
var _floor_index: int = 1
var _score: int = 0

var _current_ammo: int = 24
var _max_ammo: int = 24
var _is_overcharged: bool = false
var _is_reload_active: bool = false
var _is_reload_jammed: bool = false
var _sweet_spot_start: float = 0.38
var _sweet_spot_end: float = 0.56

var _segment_panels: Array[Panel] = []
var _segment_fills: Array[ColorRect] = []
var _segment_styles: Array[StyleBoxFlat] = []
var _segment_tweens: Array[Tween] = [null, null, null, null]

var _hp_shake_tween: Tween = null
var _overdrive_tween: Tween = null
var _overdrive_bar_style: StyleBoxFlat = null
var _tier_badge_style: StyleBoxFlat = null
var _floor_tween: Tween = null
var _score_tween: Tween = null
var _score_delta_tween: Tween = null
var _score_delta_base_pos: Vector2 = Vector2.ZERO
var _hp_group_base_pos: Vector2 = Vector2.ZERO

var _ammo_panel_style: StyleBoxFlat = null
var _ammo_tween: Tween = null
var _reload_track_style: StyleBoxFlat = null
var _reload_fade_tween: Tween = null
var _reload_flash_tween: Tween = null
var _callout_panel_style: StyleBoxFlat = null
var _callout_tween: Tween = null
var _signals_connected: bool = false

@onready var _root: Control = $Root
@onready var _hp_group: VBoxContainer = $Root/TopLeftHP
@onready var _hp_header_label: Label = $Root/TopLeftHP/HeaderRow/HPLabel
@onready var _hp_value_label: Label = $Root/TopLeftHP/HeaderRow/HPValueLabel
@onready var _hp_segments_row: HBoxContainer = $Root/TopLeftHP/SegmentsRow

@onready var _overdrive_group: VBoxContainer = $Root/TopCenterOverdrive
@onready var _overdrive_mult_label: Label = $Root/TopCenterOverdrive/MultiplierRow/MultiplierLabel
@onready var _tier_badge: PanelContainer = $Root/TopCenterOverdrive/MultiplierRow/TierBadge
@onready var _tier_badge_label: Label = $Root/TopCenterOverdrive/MultiplierRow/TierBadge/TierLabel
@onready var _overdrive_bar_track: Panel = $Root/TopCenterOverdrive/OverdriveTrack
@onready var _overdrive_bar_fill: ColorRect = $Root/TopCenterOverdrive/OverdriveTrack/OverdriveFill

@onready var _floor_label: Label = $Root/TopRightInfo/FloorLabel
@onready var _score_label: Label = $Root/TopRightInfo/ScoreLabel
@onready var _score_delta_label: Label = $Root/TopRightInfo/ScoreDeltaRow/ScoreDeltaLabel

@onready var _callout_panel: PanelContainer = $Root/BottomCenterCombat/CalloutSlot/CalloutPanel
@onready var _callout_label: Label = $Root/BottomCenterCombat/CalloutSlot/CalloutPanel/CalloutLabel
@onready var _reload_track: Panel = $Root/BottomCenterCombat/ReloadSlot/ReloadTrack
@onready var _reload_sweet_spot: ColorRect = $Root/BottomCenterCombat/ReloadSlot/ReloadTrack/SweetSpot
@onready var _reload_fill: ColorRect = $Root/BottomCenterCombat/ReloadSlot/ReloadTrack/ReloadFill
@onready var _reload_cursor: ColorRect = $Root/BottomCenterCombat/ReloadSlot/ReloadTrack/ReloadCursor

@onready var _ammo_panel: PanelContainer = $Root/BottomCenterCombat/AmmoPanel
@onready var _ammo_current_label: Label = $Root/BottomCenterCombat/AmmoPanel/AmmoRow/AmmoCurrentLabel
@onready var _ammo_max_label: Label = $Root/BottomCenterCombat/AmmoPanel/AmmoRow/AmmoMaxLabel
@onready var _overcharged_badge: Label = $Root/BottomCenterCombat/AmmoPanel/AmmoRow/OverchargedBadge


func _ready() -> void:
	layer = 10
	_enforce_ignore_mouse_filter(_root)
	_cache_dynamic_styles()
	_cache_segments()
	_hp_group_base_pos = _hp_group.position if _hp_group != null else Vector2.ZERO
	_score_delta_base_pos = _score_delta_label.position if _score_delta_label != null else Vector2.ZERO

	_callout_panel.modulate.a = 0.0
	_score_delta_label.modulate.a = 0.0
	_reload_track.modulate.a = 0.0
	_overcharged_badge.visible = false

	_connect_event_bus()
	sync_from_run_state()
	sync_from_player()


func _exit_tree() -> void:
	_disconnect_event_bus()
	_kill_all_tweens()


func _enforce_ignore_mouse_filter(node: Node) -> void:
	if node == null:
		return
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_enforce_ignore_mouse_filter(child)


func _cache_dynamic_styles() -> void:
	if _tier_badge != null:
		var base_badge: StyleBox = _tier_badge.get_theme_stylebox("panel")
		if base_badge is StyleBoxFlat:
			_tier_badge_style = (base_badge as StyleBoxFlat).duplicate()
			_tier_badge.add_theme_stylebox_override("panel", _tier_badge_style)

	if _overdrive_bar_track != null:
		var base_od: StyleBox = _overdrive_bar_track.get_theme_stylebox("panel")
		if base_od is StyleBoxFlat:
			_overdrive_bar_style = (base_od as StyleBoxFlat).duplicate()
			_overdrive_bar_track.add_theme_stylebox_override("panel", _overdrive_bar_style)

	if _ammo_panel != null:
		var base_ammo: StyleBox = _ammo_panel.get_theme_stylebox("panel")
		if base_ammo is StyleBoxFlat:
			_ammo_panel_style = (base_ammo as StyleBoxFlat).duplicate()
			_ammo_panel.add_theme_stylebox_override("panel", _ammo_panel_style)

	if _reload_track != null:
		var base_reload: StyleBox = _reload_track.get_theme_stylebox("panel")
		if base_reload is StyleBoxFlat:
			_reload_track_style = (base_reload as StyleBoxFlat).duplicate()
			_reload_track.add_theme_stylebox_override("panel", _reload_track_style)

	if _callout_panel != null:
		var base_callout: StyleBox = _callout_panel.get_theme_stylebox("panel")
		if base_callout is StyleBoxFlat:
			_callout_panel_style = (base_callout as StyleBoxFlat).duplicate()
			_callout_panel.add_theme_stylebox_override("panel", _callout_panel_style)


func _cache_segments() -> void:
	_segment_panels.clear()
	_segment_fills.clear()
	_segment_styles.clear()
	_segment_intact.clear()
	_segment_tweens.clear()

	if _hp_segments_row == null:
		return

	for i in range(mini(_hp_segments_row.get_child_count(), HP_SEGMENT_COUNT)):
		var panel := _hp_segments_row.get_child(i) as Panel
		if panel == null:
			continue
		var fill := panel.get_node_or_null("Fill") as ColorRect
		var style_copy: StyleBoxFlat = null
		var base_style: StyleBox = panel.get_theme_stylebox("panel")
		if base_style is StyleBoxFlat:
			style_copy = (base_style as StyleBoxFlat).duplicate()
			panel.add_theme_stylebox_override("panel", style_copy)
		_segment_panels.append(panel)
		_segment_fills.append(fill)
		_segment_styles.append(style_copy)
		_segment_intact.append(true)
		_segment_tweens.append(null)


func _connect_event_bus() -> void:
	if _signals_connected or not is_instance_valid(EventBus):
		return
	if not EventBus.player_damaged.is_connected(_on_player_damaged):
		EventBus.player_damaged.connect(_on_player_damaged)
	if not EventBus.player_died.is_connected(_on_player_died):
		EventBus.player_died.connect(_on_player_died)
	if not EventBus.overdrive_changed.is_connected(_on_overdrive_changed):
		EventBus.overdrive_changed.connect(_on_overdrive_changed)
	if not EventBus.score_changed.is_connected(_on_score_changed):
		EventBus.score_changed.connect(_on_score_changed)
	if not EventBus.floor_descended.is_connected(_on_floor_descended):
		EventBus.floor_descended.connect(_on_floor_descended)
	if not EventBus.run_started.is_connected(_on_run_started):
		EventBus.run_started.connect(_on_run_started)
	if not EventBus.ammo_changed.is_connected(_on_ammo_changed):
		EventBus.ammo_changed.connect(_on_ammo_changed)
	if not EventBus.reload_progress_changed.is_connected(_on_reload_progress_changed):
		EventBus.reload_progress_changed.connect(_on_reload_progress_changed)
	if not EventBus.parry_landed.is_connected(_on_parry_landed):
		EventBus.parry_landed.connect(_on_parry_landed)
	if not EventBus.active_reload_triggered.is_connected(_on_active_reload_triggered):
		EventBus.active_reload_triggered.connect(_on_active_reload_triggered)
	_signals_connected = true


func _disconnect_event_bus() -> void:
	if not is_instance_valid(EventBus):
		_signals_connected = false
		return
	if EventBus.player_damaged.is_connected(_on_player_damaged):
		EventBus.player_damaged.disconnect(_on_player_damaged)
	if EventBus.player_died.is_connected(_on_player_died):
		EventBus.player_died.disconnect(_on_player_died)
	if EventBus.overdrive_changed.is_connected(_on_overdrive_changed):
		EventBus.overdrive_changed.disconnect(_on_overdrive_changed)
	if EventBus.score_changed.is_connected(_on_score_changed):
		EventBus.score_changed.disconnect(_on_score_changed)
	if EventBus.floor_descended.is_connected(_on_floor_descended):
		EventBus.floor_descended.disconnect(_on_floor_descended)
	if EventBus.run_started.is_connected(_on_run_started):
		EventBus.run_started.disconnect(_on_run_started)
	if EventBus.ammo_changed.is_connected(_on_ammo_changed):
		EventBus.ammo_changed.disconnect(_on_ammo_changed)
	if EventBus.reload_progress_changed.is_connected(_on_reload_progress_changed):
		EventBus.reload_progress_changed.disconnect(_on_reload_progress_changed)
	if EventBus.parry_landed.is_connected(_on_parry_landed):
		EventBus.parry_landed.disconnect(_on_parry_landed)
	if EventBus.active_reload_triggered.is_connected(_on_active_reload_triggered):
		EventBus.active_reload_triggered.disconnect(_on_active_reload_triggered)
	_signals_connected = false


func _kill_tween(tween: Tween) -> void:
	if tween != null and tween.is_valid():
		tween.kill()


func _kill_all_tweens() -> void:
	for i in range(_segment_tweens.size()):
		_kill_tween(_segment_tweens[i])
		_segment_tweens[i] = null
	_kill_tween(_hp_shake_tween)
	_hp_shake_tween = null
	_kill_tween(_overdrive_tween)
	_overdrive_tween = null
	_kill_tween(_floor_tween)
	_floor_tween = null
	_kill_tween(_score_tween)
	_score_tween = null
	_kill_tween(_score_delta_tween)
	_score_delta_tween = null
	_kill_tween(_ammo_tween)
	_ammo_tween = null
	_kill_tween(_reload_fade_tween)
	_reload_fade_tween = null
	_kill_tween(_reload_flash_tween)
	_reload_flash_tween = null
	_kill_tween(_callout_tween)
	_callout_tween = null


func _update_center_pivot(control: Control) -> void:
	if control == null:
		return
	var sz: Vector2 = control.size
	if sz.x > 0.0 and sz.y > 0.0:
		control.pivot_offset = sz * 0.5


func sync_from_run_state() -> void:
	if not is_instance_valid(RunState):
		return
	set_floor(RunState.floor_index, false)
	set_score(RunState.score, 0)
	var mult: float = clampf(RunState.overdrive_multiplier, 1.0, 5.0)
	set_overdrive(mult, _tier_from_multiplier(mult), false)


func sync_from_player() -> void:
	if not is_inside_tree():
		return
	var player: Node = get_tree().get_first_node_in_group(&"player")
	if player == null or not is_instance_valid(player):
		set_hp(_current_hp, _max_hp, false)
		set_ammo(_current_ammo, _max_ammo, _is_overcharged)
		return

	var raw_max_hp: Variant = player.get("max_hp")
	var raw_hp: Variant = player.get("current_hp")
	var max_hp_val: float = float(raw_max_hp) if (raw_max_hp is float or raw_max_hp is int) else _max_hp
	var hp_val: float = float(raw_hp) if (raw_hp is float or raw_hp is int) else max_hp_val
	set_hp(hp_val, max_hp_val, false)

	var raw_od: Variant = player.get("overdrive_multiplier")
	if raw_od is float or raw_od is int:
		var mult: float = clampf(float(raw_od), 1.0, 5.0)
		set_overdrive(mult, _tier_from_multiplier(mult), false)

	var weapon: Node = player.get("weapon") as Node
	if weapon != null and is_instance_valid(weapon):
		var cur_ammo: int = _current_ammo
		var max_ammo_val: int = _max_ammo
		var overcharged: bool = false
		if weapon.has_method("get_current_ammo"):
			cur_ammo = int(weapon.call("get_current_ammo"))
		if weapon.has_method("get_max_ammo"):
			max_ammo_val = int(weapon.call("get_max_ammo"))
		if weapon.has_method("is_overcharged"):
			overcharged = bool(weapon.call("is_overcharged"))
		set_ammo(cur_ammo, max_ammo_val, overcharged)
		if weapon.has_method("is_reloading") and bool(weapon.call("is_reloading")):
			var prog: float = float(weapon.call("get_reload_progress")) if weapon.has_method("get_reload_progress") else 0.0
			var raw_dur: Variant = weapon.get("reload_duration")
			var dur: float = maxf(float(raw_dur) if (raw_dur is float or raw_dur is int) else 1.1, 0.001)
			var raw_ss0: Variant = weapon.get("sweet_spot_start")
			var raw_ss1: Variant = weapon.get("sweet_spot_end")
			var ss0: float = clampf((float(raw_ss0) if (raw_ss0 is float or raw_ss0 is int) else 0.42) / dur, 0.0, 1.0)
			var ss1: float = clampf((float(raw_ss1) if (raw_ss1 is float or raw_ss1 is int) else 0.62) / dur, 0.0, 1.0)
			set_reload_progress(prog, true, ss0, ss1)
	else:
		set_ammo(_current_ammo, _max_ammo, false)


func set_hp(current_hp: float, max_hp: float, animate_damage: bool = true) -> void:
	var prev_hp: float = _current_hp
	_max_hp = maxf(max_hp, 1.0)
	_current_hp = clampf(current_hp, 0.0, _max_hp)
	var took_damage: bool = animate_damage and _current_hp < prev_hp - 0.001

	if _hp_value_label != null:
		_hp_value_label.text = "%d / %d" % [ceili(_current_hp), roundi(_max_hp)]
		var ratio_total: float = _current_hp / _max_hp
		if _current_hp <= 0.0:
			_hp_value_label.modulate = COLOR_CRIMSON
		elif ratio_total <= 0.25:
			_hp_value_label.modulate = COLOR_CRIMSON
		elif ratio_total <= 0.50:
			_hp_value_label.modulate = COLOR_ORANGE
		else:
			_hp_value_label.modulate = COLOR_WHITE

	if _hp_header_label != null:
		_hp_header_label.modulate = COLOR_CRIMSON if _current_hp <= _max_hp * 0.25 else COLOR_CYAN

	var seg_count: int = _segment_panels.size()
	if seg_count <= 0:
		return

	var seg_size: float = _max_hp / float(seg_count)
	var total_ratio: float = _current_hp / _max_hp
	var base_fill_color: Color = _get_hp_fill_color(total_ratio)

	for i in range(seg_count):
		var seg_min: float = float(i) * seg_size
		var prev_seg_hp: float = clampf(prev_hp - seg_min, 0.0, seg_size)
		var new_seg_hp: float = clampf(_current_hp - seg_min, 0.0, seg_size)
		var seg_ratio: float = new_seg_hp / maxf(seg_size, 0.001)
		var was_intact: bool = _segment_intact[i]
		var now_intact: bool = seg_ratio > 0.001
		_segment_intact[i] = now_intact

		var fill: ColorRect = _segment_fills[i]
		var panel: Panel = _segment_panels[i]
		var style: StyleBoxFlat = _segment_styles[i]

		if fill != null:
			fill.visible = seg_ratio > 0.001
			fill.anchor_left = 0.0
			fill.anchor_right = seg_ratio
			fill.anchor_top = 0.0
			fill.anchor_bottom = 1.0
			fill.offset_left = 1.0
			fill.offset_right = -1.0
			fill.offset_top = 1.0
			fill.offset_bottom = -1.0
			fill.color = base_fill_color

		var seg_lost_hp: bool = took_damage and new_seg_hp < prev_seg_hp - 0.001
		var seg_just_broke: bool = animate_damage and was_intact and not now_intact

		if seg_just_broke:
			_animate_segment_break(i)
		elif seg_lost_hp:
			_animate_segment_damage_flash(i, base_fill_color)
		elif style != null:
			style.bg_color = COLOR_TRACK if now_intact else COLOR_BG
			style.border_color = _get_segment_border_color(now_intact, total_ratio)
			if panel != null:
				panel.scale = Vector2.ONE

	if took_damage:
		_animate_hp_shake()


func _get_hp_fill_color(total_ratio: float) -> Color:
	if total_ratio <= 0.25:
		return COLOR_CRIMSON
	if total_ratio <= 0.50:
		return COLOR_ORANGE
	return COLOR_WHITE


func _get_segment_border_color(intact: bool, total_ratio: float) -> Color:
	if not intact:
		return Color(COLOR_CRIMSON.r, COLOR_CRIMSON.g, COLOR_CRIMSON.b, 0.42)
	if total_ratio <= 0.25:
		return COLOR_CRIMSON
	if total_ratio <= 0.50:
		return COLOR_ORANGE
	return Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.72)


func _animate_segment_damage_flash(index: int, target_fill_color: Color) -> void:
	if not is_inside_tree() or index < 0 or index >= _segment_panels.size():
		return
	_kill_tween(_segment_tweens[index])

	var panel: Panel = _segment_panels[index]
	var fill: ColorRect = _segment_fills[index]
	var style: StyleBoxFlat = _segment_styles[index]
	if panel == null:
		return

	_update_center_pivot(panel)
	if fill != null:
		fill.color = COLOR_WHITE
	if style != null:
		style.border_color = COLOR_CRIMSON
		style.bg_color = Color(COLOR_CRIMSON.r, COLOR_CRIMSON.g, COLOR_CRIMSON.b, 0.35)

	var tween: Tween = create_tween()
	_segment_tweens[index] = tween
	tween.set_parallel(true)
	if fill != null:
		tween.tween_property(fill, "color", target_fill_color, DAMAGE_FLASH_DURATION)
	if style != null:
		var total_ratio: float = _current_hp / maxf(_max_hp, 1.0)
		tween.tween_property(style, "border_color", _get_segment_border_color(_segment_intact[index], total_ratio), DAMAGE_FLASH_DURATION)
		tween.tween_property(style, "bg_color", COLOR_TRACK, DAMAGE_FLASH_DURATION)


func _animate_segment_break(index: int) -> void:
	if not is_inside_tree() or index < 0 or index >= _segment_panels.size():
		return
	_kill_tween(_segment_tweens[index])

	var panel: Panel = _segment_panels[index]
	var style: StyleBoxFlat = _segment_styles[index]
	if panel == null:
		return

	_update_center_pivot(panel)
	panel.scale = Vector2(1.18, 1.38)
	if style != null:
		style.bg_color = Color(COLOR_CRIMSON.r, COLOR_CRIMSON.g, COLOR_CRIMSON.b, 0.85)
		style.border_color = COLOR_WHITE

	var tween: Tween = create_tween()
	_segment_tweens[index] = tween
	tween.set_parallel(true)
	tween.tween_property(panel, "scale", Vector2.ONE, SEGMENT_BREAK_DURATION).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if style != null:
		tween.tween_property(style, "bg_color", COLOR_BG, SEGMENT_BREAK_DURATION)
		tween.tween_property(style, "border_color", Color(COLOR_CRIMSON.r, COLOR_CRIMSON.g, COLOR_CRIMSON.b, 0.42), SEGMENT_BREAK_DURATION)


func _animate_hp_shake() -> void:
	if not is_inside_tree() or _hp_group == null:
		return
	_kill_tween(_hp_shake_tween)
	_hp_group.position = _hp_group_base_pos
	_hp_shake_tween = create_tween()
	_hp_shake_tween.tween_property(_hp_group, "position", _hp_group_base_pos + Vector2(-6.0, 1.5), 0.035)
	_hp_shake_tween.tween_property(_hp_group, "position", _hp_group_base_pos + Vector2(5.0, -1.0), 0.04)
	_hp_shake_tween.tween_property(_hp_group, "position", _hp_group_base_pos + Vector2(-2.5, 0.0), 0.035)
	_hp_shake_tween.tween_property(_hp_group, "position", _hp_group_base_pos, 0.045)


func set_overdrive(multiplier: float, tier: int, animate: bool = true) -> void:
	var prev_mult: float = _overdrive_multiplier
	var prev_tier: int = _overdrive_tier
	_overdrive_multiplier = clampf(multiplier, 1.0, 5.0)
	_overdrive_tier = clampi(tier, 1, 5)

	var accent: Color = TIER_COLORS[_overdrive_tier - 1]
	var tier_name: String = TIER_NAMES[_overdrive_tier - 1]

	if _overdrive_mult_label != null:
		_overdrive_mult_label.text = "%.1fx" % _overdrive_multiplier
		_overdrive_mult_label.modulate = COLOR_WHITE if _overdrive_tier <= 2 else accent

	if _tier_badge_label != null:
		_tier_badge_label.text = tier_name
		_tier_badge_label.modulate = accent

	if _tier_badge_style != null:
		_tier_badge_style.border_color = accent
		_tier_badge_style.bg_color = Color(accent.r, accent.g, accent.b, 0.16) if _overdrive_tier >= 3 else COLOR_BG

	if _overdrive_bar_style != null:
		_overdrive_bar_style.border_color = Color(accent.r, accent.g, accent.b, 0.78)

	var progress: float = 1.0 if (_overdrive_tier >= 5 or _overdrive_multiplier >= 5.0) else clampf(_overdrive_multiplier - float(_overdrive_tier), 0.0, 1.0)
	if _overdrive_bar_fill != null:
		_overdrive_bar_fill.visible = progress > 0.001
		_overdrive_bar_fill.anchor_left = 0.0
		_overdrive_bar_fill.anchor_right = progress
		_overdrive_bar_fill.anchor_top = 0.0
		_overdrive_bar_fill.anchor_bottom = 1.0
		_overdrive_bar_fill.offset_left = 1.0
		_overdrive_bar_fill.offset_right = -1.0
		_overdrive_bar_fill.offset_top = 1.0
		_overdrive_bar_fill.offset_bottom = -1.0
		_overdrive_bar_fill.color = accent

	if animate and is_inside_tree() and _overdrive_group != null:
		if _overdrive_tier > prev_tier:
			_punch_overdrive(Vector2(1.30, 1.30), 0.28, true, accent)
		elif _overdrive_tier < prev_tier:
			_punch_overdrive(Vector2(0.88, 0.88), 0.22, false, COLOR_CRIMSON)
		elif _overdrive_multiplier > prev_mult + 0.001:
			_punch_overdrive(Vector2(1.10, 1.10), 0.16, false, accent)


func _punch_overdrive(start_scale: Vector2, duration: float, flash_white: bool, accent: Color) -> void:
	if _overdrive_group == null:
		return
	_kill_tween(_overdrive_tween)
	_update_center_pivot(_overdrive_group)
	_overdrive_group.scale = start_scale

	if flash_white and _overdrive_mult_label != null:
		_overdrive_mult_label.modulate = COLOR_WHITE

	_overdrive_tween = create_tween()
	_overdrive_tween.set_parallel(true)
	_overdrive_tween.tween_property(_overdrive_group, "scale", Vector2.ONE, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if flash_white and _overdrive_mult_label != null:
		var target_color: Color = COLOR_WHITE if _overdrive_tier <= 2 else accent
		_overdrive_tween.tween_property(_overdrive_mult_label, "modulate", target_color, duration)


func set_floor(floor_num: int, animate: bool = true) -> void:
	var prev_floor: int = _floor_index
	_floor_index = maxi(floor_num, 1)
	if _floor_label != null:
		_floor_label.text = "FLOOR %02d" % _floor_index
		_floor_label.modulate = COLOR_CYAN
		if animate and _floor_index != prev_floor and is_inside_tree():
			_kill_tween(_floor_tween)
			_update_center_pivot(_floor_label)
			_floor_label.scale = Vector2(1.22, 1.22)
			_floor_tween = create_tween()
			_floor_tween.tween_property(_floor_label, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func set_score(total_score: int, delta: int = 0) -> void:
	_score = maxi(total_score, 0)
	if _score_label != null:
		_score_label.text = _format_int_with_commas(_score)
		if delta != 0 and is_inside_tree():
			_kill_tween(_score_tween)
			_update_center_pivot(_score_label)
			_score_label.scale = Vector2(1.10, 1.10)
			_score_tween = create_tween()
			_score_tween.tween_property(_score_label, "scale", Vector2.ONE, 0.14).set_ease(Tween.EASE_OUT)

	if delta != 0:
		_show_score_delta(delta)


func _show_score_delta(delta: int) -> void:
	if _score_delta_label == null:
		return
	var prefix: String = "+" if delta > 0 else "-"
	_score_delta_label.text = "%s%s" % [prefix, _format_int_with_commas(absi(delta))]
	if delta < 0:
		_score_delta_label.modulate = COLOR_CRIMSON
	elif delta >= 250:
		_score_delta_label.modulate = COLOR_ORANGE
	else:
		_score_delta_label.modulate = COLOR_CYAN

	if not is_inside_tree():
		_score_delta_label.modulate.a = 1.0
		return

	_kill_tween(_score_delta_tween)
	_score_delta_label.position = _score_delta_base_pos + Vector2(0.0, 10.0)
	_score_delta_label.modulate.a = 1.0

	_score_delta_tween = create_tween()
	_score_delta_tween.set_parallel(true)
	_score_delta_tween.tween_property(_score_delta_label, "position", _score_delta_base_pos + Vector2(0.0, -4.0), SCORE_DELTA_DURATION).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_score_delta_tween.tween_property(_score_delta_label, "modulate:a", 0.0, SCORE_DELTA_DURATION * 0.65).set_delay(SCORE_DELTA_DURATION * 0.35)


func set_ammo(current: int, max_ammo: int, overcharged: bool) -> void:
	var prev_overcharged: bool = _is_overcharged
	_max_ammo = maxi(max_ammo, 1)
	_current_ammo = clampi(current, 0, _max_ammo)
	_is_overcharged = overcharged

	var ratio: float = float(_current_ammo) / float(_max_ammo)
	var accent: Color = COLOR_WHITE
	if _is_overcharged:
		accent = COLOR_CYAN
	elif _current_ammo <= 0:
		accent = COLOR_CRIMSON
	elif ratio <= 0.25:
		accent = COLOR_ORANGE

	if _ammo_current_label != null:
		_ammo_current_label.text = "%d" % _current_ammo
		_ammo_current_label.modulate = accent

	if _ammo_max_label != null:
		_ammo_max_label.text = "/ %d" % _max_ammo
		_ammo_max_label.modulate = Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.8) if _is_overcharged else COLOR_MUTED

	if _overcharged_badge != null:
		_overcharged_badge.visible = _is_overcharged
		_overcharged_badge.modulate = COLOR_CYAN

	if _ammo_panel_style != null:
		if _is_overcharged:
			_ammo_panel_style.border_color = COLOR_CYAN
			_ammo_panel_style.bg_color = Color(0.0, 0.20, 0.25, 0.88)
		elif _is_reload_jammed:
			_ammo_panel_style.border_color = COLOR_CRIMSON
			_ammo_panel_style.bg_color = Color(0.22, 0.05, 0.09, 0.88)
		elif _current_ammo <= 0:
			_ammo_panel_style.border_color = COLOR_CRIMSON
			_ammo_panel_style.bg_color = COLOR_BG
		else:
			_ammo_panel_style.border_color = COLOR_BORDER_DIM
			_ammo_panel_style.bg_color = COLOR_BG

	if _is_overcharged and not prev_overcharged and is_inside_tree() and _ammo_panel != null:
		_kill_tween(_ammo_tween)
		_update_center_pivot(_ammo_panel)
		_ammo_panel.scale = Vector2(1.16, 1.16)
		_ammo_tween = create_tween()
		_ammo_tween.tween_property(_ammo_panel, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func set_reload_progress(progress: float, active: bool, sweet_spot_start: float, sweet_spot_end: float) -> void:
	_is_reload_active = active
	_sweet_spot_start = clampf(sweet_spot_start, 0.0, 1.0)
	_sweet_spot_end = clampf(maxf(sweet_spot_end, _sweet_spot_start), 0.0, 1.0)
	var clamped_progress: float = clampf(progress, 0.0, 1.0)

	if _reload_sweet_spot != null:
		_reload_sweet_spot.anchor_left = _sweet_spot_start
		_reload_sweet_spot.anchor_right = _sweet_spot_end
		_reload_sweet_spot.anchor_top = 0.0
		_reload_sweet_spot.anchor_bottom = 1.0
		_reload_sweet_spot.offset_left = 0.0
		_reload_sweet_spot.offset_right = 0.0
		_reload_sweet_spot.offset_top = 1.0
		_reload_sweet_spot.offset_bottom = -1.0
		_reload_sweet_spot.color = Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.55 if not _is_reload_jammed else 0.18)

	if _reload_fill != null:
		_reload_fill.visible = clamped_progress > 0.001
		_reload_fill.anchor_left = 0.0
		_reload_fill.anchor_right = clamped_progress
		_reload_fill.anchor_top = 0.0
		_reload_fill.anchor_bottom = 1.0
		_reload_fill.offset_left = 1.0
		_reload_fill.offset_right = -1.0
		_reload_fill.offset_top = 1.0
		_reload_fill.offset_bottom = -1.0
		_reload_fill.color = COLOR_CRIMSON if _is_reload_jammed else Color(COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b, 0.72)

	if _reload_cursor != null:
		_reload_cursor.anchor_left = clamped_progress
		_reload_cursor.anchor_right = clamped_progress
		_reload_cursor.anchor_top = 0.0
		_reload_cursor.anchor_bottom = 1.0
		_reload_cursor.offset_left = -2.0
		_reload_cursor.offset_right = 2.0
		_reload_cursor.offset_top = -3.0
		_reload_cursor.offset_bottom = 3.0
		_reload_cursor.color = COLOR_CRIMSON if _is_reload_jammed else COLOR_WHITE

	if _reload_track_style != null and active:
		_reload_track_style.border_color = COLOR_CRIMSON if _is_reload_jammed else COLOR_BORDER_DIM

	if _reload_track != null:
		if active:
			_kill_tween(_reload_flash_tween)
			_kill_tween(_reload_fade_tween)
			_reload_track.modulate.a = 1.0
		elif _reload_flash_tween != null and _reload_flash_tween.is_valid():
			pass
		elif is_inside_tree():
			_kill_tween(_reload_fade_tween)
			_reload_fade_tween = create_tween()
			_reload_fade_tween.tween_property(_reload_track, "modulate:a", 0.0, RELOAD_FADE_DURATION)
		else:
			_reload_track.modulate.a = 0.0


func show_callout(text: String, accent_color: Color) -> void:
	if _callout_panel == null or _callout_label == null:
		return

	_callout_label.text = text
	_callout_label.modulate = COLOR_WHITE if accent_color == COLOR_CYAN else accent_color
	if _callout_panel_style != null:
		_callout_panel_style.border_color = accent_color
		_callout_panel_style.bg_color = Color(accent_color.r * 0.18, accent_color.g * 0.18, accent_color.b * 0.18, 0.94)

	if not is_inside_tree():
		_callout_panel.modulate.a = 1.0
		return

	_kill_tween(_callout_tween)
	_update_center_pivot(_callout_panel)
	_callout_panel.scale = Vector2(0.76, 0.76)
	_callout_panel.modulate.a = 1.0

	_callout_tween = create_tween()
	_callout_tween.tween_property(_callout_panel, "scale", Vector2(1.08, 1.08), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_callout_tween.tween_property(_callout_panel, "scale", Vector2.ONE, 0.07).set_ease(Tween.EASE_OUT)
	_callout_tween.tween_interval(CALLOUT_HOLD_DURATION)
	_callout_tween.tween_property(_callout_panel, "modulate:a", 0.0, CALLOUT_FADE_DURATION)


func _flash_reload_track(color: Color) -> void:
	if _reload_track == null or _reload_track_style == null:
		return
	_kill_tween(_reload_flash_tween)
	_kill_tween(_reload_fade_tween)
	_reload_track.modulate.a = 1.0
	_reload_track_style.border_color = color
	if _reload_fill != null:
		_reload_fill.color = color
	if not is_inside_tree():
		return
	_reload_flash_tween = create_tween()
	_reload_flash_tween.tween_interval(0.16)
	_reload_flash_tween.tween_property(_reload_track, "modulate:a", 0.0, RELOAD_FADE_DURATION)


func _tier_from_multiplier(multiplier: float) -> int:
	return clampi(int(floor(multiplier)), 1, 5)


func _format_int_with_commas(value: int) -> String:
	var s: String = str(value)
	var negative: bool = s.begins_with("-")
	if negative:
		s = s.substr(1)
	var length: int = s.length()
	if length <= 3:
		return ("-" + s) if negative else s
	var result: String = ""
	var count: int = 0
	for i in range(length - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			result = "," + result
		result = s[i] + result
		count += 1
	return ("-" + result) if negative else result


func _on_player_damaged(_amount: float, current_hp: float, max_hp: float, _source_position: Vector2) -> void:
	set_hp(current_hp, max_hp, true)


func _on_player_died() -> void:
	set_hp(0.0, _max_hp, true)


func _on_overdrive_changed(multiplier: float, tier: int) -> void:
	if tier > _overdrive_tier and tier >= 3:
		show_callout("%s!" % TIER_NAMES[tier - 1], TIER_COLORS[tier - 1])
	set_overdrive(multiplier, tier, true)


func _on_score_changed(total_score: int, delta: int, _reason: StringName) -> void:
	set_score(total_score, delta)


func _on_floor_descended(new_floor: int) -> void:
	set_floor(new_floor, true)


func _on_run_started(_run_seed: int, _is_daily: bool) -> void:
	_is_reload_jammed = false
	_is_reload_active = false
	_is_overcharged = false
	_current_hp = _max_hp
	for i in range(_segment_intact.size()):
		_segment_intact[i] = true
	sync_from_run_state()
	set_hp(_max_hp, _max_hp, false)
	set_reload_progress(0.0, false, _sweet_spot_start, _sweet_spot_end)
	set_ammo(_current_ammo, _max_ammo, false)
	if _callout_panel != null:
		_kill_tween(_callout_tween)
		_callout_panel.modulate.a = 0.0
	if _score_delta_label != null:
		_kill_tween(_score_delta_tween)
		_score_delta_label.modulate.a = 0.0


func _on_ammo_changed(current: int, max_ammo: int, overcharged: bool) -> void:
	set_ammo(current, max_ammo, overcharged)


func _on_reload_progress_changed(progress: float, active: bool, sweet_spot_start: float, sweet_spot_end: float) -> void:
	if not active:
		_is_reload_jammed = false
	set_reload_progress(progress, active, sweet_spot_start, sweet_spot_end)


func _on_parry_landed(_position: Vector2, _direction: Vector2, _parried_target: Node) -> void:
	show_callout("PERFECT PARRY!", COLOR_CYAN)


func _on_active_reload_triggered(result: StringName) -> void:
	if result == &"hit":
		_is_reload_jammed = false
		_flash_reload_track(COLOR_CYAN)
		show_callout("OVERCHARGED!", COLOR_CYAN)
	elif result == &"miss":
		_is_reload_jammed = true
		if _ammo_panel_style != null:
			_ammo_panel_style.border_color = COLOR_CRIMSON
			_ammo_panel_style.bg_color = Color(0.22, 0.05, 0.09, 0.88)
		show_callout("JAMMED!", COLOR_CRIMSON)
	elif result == &"normal":
		_is_reload_jammed = false
		if _ammo_panel_style != null and not _is_overcharged:
			_ammo_panel_style.border_color = COLOR_BORDER_DIM
			_ammo_panel_style.bg_color = COLOR_BG
