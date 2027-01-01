class_name OverclockDraft
extends CanvasLayer
## 1-of-3 Overclock draft (#19). Pauses the game until a card is picked by click, tap or 1/2/3.

const GROUP_NAME: StringName = &"overclock_draft"
## Ignores input briefly so a thumb still holding "fire" cannot pick a card by accident.
const INPUT_LOCK: float = 0.35
const CARD_SIZE: Vector2 = Vector2(310.0, 390.0)
const COLOR_CARD: Color = Color(0.0509804, 0.0627451, 0.0901961, 0.97)
const COLOR_FUSION: Color = Color(1.0, 0.86, 0.3)
const COLOR_MUTED: Color = Color(0.72, 0.77, 0.85)

var _choices: Array[Resource] = []
var _lock_timer: float = 0.0

@onready var _cards: HBoxContainer = $Root/Center/Column/Cards


func _ready() -> void:
	add_to_group(GROUP_NAME)
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	EventBus.overclock_draft_requested.connect(open)
	EventBus.run_started.connect(_on_run_started)


func _exit_tree() -> void:
	if visible:
		get_tree().paused = false


func _process(delta: float) -> void:
	# Real time: the objective-cleared slow motion is still running when the draft opens.
	_lock_timer = maxf(_lock_timer - delta / maxf(Engine.time_scale, 0.001), 0.0)


func open(choices: Array[Resource]) -> void:
	_choices = choices
	_lock_timer = INPUT_LOCK
	for card: Node in _cards.get_children():
		card.queue_free()
	for i: int in choices.size():
		_cards.add_child(_build_card(choices[i] as OverclockResource, i))
	visible = true
	get_tree().paused = true


func choose(index: int) -> void:
	if not visible or _lock_timer > 0.0 or index < 0 or index >= _choices.size():
		return
	var picked: Resource = _choices[index]
	_close()
	JuiceManager.play_sfx(&"reload_hit")
	EventBus.overclock_selected.emit(picked)


func _close() -> void:
	visible = false
	_choices = []
	get_tree().paused = false


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not visible or not key.pressed or key.echo:
		return
	var index: int = key.physical_keycode - KEY_1
	if index >= 0 and index < _choices.size():
		get_viewport().set_input_as_handled()
		choose(index)


func _build_card(mod: OverclockResource, index: int) -> Button:
	var card := Button.new()
	card.custom_minimum_size = CARD_SIZE
	card.focus_mode = Control.FOCUS_NONE
	card.add_theme_stylebox_override("normal", _card_style(mod.accent_color, 0.55, 2))
	card.add_theme_stylebox_override("hover", _card_style(mod.accent_color, 1.0, 3))
	card.add_theme_stylebox_override("pressed", _card_style(Color.WHITE, 1.0, 4))
	card.pressed.connect(choose.bind(index))

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	card.add_child(margin)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	var tier_name: String = OverclockResource.OverclockTier.keys()[mod.tier]
	var kind: String = tier_name if mod.level == 1 else "UPGRADE"
	column.add_child(_label("%d   %s" % [index + 1, kind], 18, mod.accent_color))
	column.add_child(_label(mod.get_card_title(), 31, Color.WHITE))
	column.add_child(_label(mod.get_card_text(), 22, COLOR_MUTED))
	_add_fusion_lines(column, mod)
	return card


## Spells out a fusion this card completes. Otherwise it only names the possible partners.
func _add_fusion_lines(column: VBoxContainer, mod: OverclockResource) -> void:
	if mod.level > 1:
		return
	var owned_ids: Array = RunState.active_overclocks.map(func(owned: Resource) -> StringName: return (owned as OverclockResource).id)
	var unlocked: Array[Dictionary] = OverclockFusion.get_unlocked_by(mod.id, owned_ids)
	for fusion: Dictionary in unlocked:
		column.add_child(_label("FUSION: %s" % (fusion["name"] as String).to_upper(), 22, COLOR_FUSION))
		column.add_child(_label(fusion["text"], 20, Color.WHITE))
	if unlocked.is_empty():
		var names: Array[String] = []
		for fusion: Dictionary in OverclockFusion.get_for(mod.id):
			names.append((OverclockFusion.get_partner(fusion, mod.id) as String).capitalize())
		column.add_child(_label("Fuses with %s" % " or ".join(names), 18, mod.accent_color))


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _card_style(border: Color, alpha: float, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_CARD
	style.border_color = Color(border, alpha)
	style.set_border_width_all(width)
	style.set_corner_radius_all(4)
	return style


func _on_run_started(_run_seed: int, _is_daily: bool) -> void:
	if visible:
		_close()
