class_name UiKit
extends RefCounted
## Shared look for menu screens.

const CYAN: Color = Color(0.0, 0.960784, 1.0)
const CRIMSON: Color = Color(1.0, 0.117647, 0.337255)
const MUTED: Color = Color(0.66, 0.71, 0.79)
const PANEL: Color = Color(0.0509804, 0.0627451, 0.0901961, 0.97)
const INK: Color = Color(0.02, 0.027, 0.043)
const DISPLAY_FONT: FontFile = preload("res://assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf")


static func label(text: String, font_size: int, color: Color = Color.WHITE) -> Label:
	var node := Label.new()
	node.text = text
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", color)
	return node


static func button(text: String, accent: Color, on_pressed: Callable) -> Button:
	var node := Button.new()
	node.text = text
	node.focus_mode = Control.FOCUS_NONE
	node.custom_minimum_size = Vector2(320.0, 58.0)
	node.add_theme_font_override("font", DISPLAY_FONT)
	node.add_theme_font_size_override("font_size", 28)
	node.add_theme_color_override("font_color", accent)
	for state: String in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		node.add_theme_color_override(state, INK)
	node.add_theme_stylebox_override("normal", _slab(PANEL, accent))
	node.add_theme_stylebox_override("hover", _slab(accent, accent))
	node.add_theme_stylebox_override("pressed", _slab(Color.WHITE, accent))
	node.pressed.connect(on_pressed)
	return node


static func clear(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


## Slanted solid slab with a thick accent edge, filled with the accent on hover.
static func _slab(fill: Color, accent: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = accent
	style.border_width_left = 7
	style.skew = Vector2(0.18, 0.0)
	style.content_margin_left = 26.0
	style.content_margin_right = 26.0
	return style
