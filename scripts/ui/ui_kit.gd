class_name UiKit
extends RefCounted
## Shared look for menu screens.

const CYAN: Color = Color(0.0, 0.960784, 1.0)
const CRIMSON: Color = Color(1.0, 0.117647, 0.337255)
const MUTED: Color = Color(0.66, 0.71, 0.79)
const PANEL: Color = Color(0.0509804, 0.0627451, 0.0901961, 0.97)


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
	node.custom_minimum_size = Vector2(320.0, 58.0)
	node.add_theme_font_size_override("font_size", 22)
	node.add_theme_color_override("font_color", accent)
	node.add_theme_stylebox_override("normal", _box(accent, 0.5, 1))
	node.add_theme_stylebox_override("hover", _box(accent, 1.0, 2))
	node.add_theme_stylebox_override("focus", _box(accent, 1.0, 2))
	node.add_theme_stylebox_override("pressed", _box(Color.WHITE, 1.0, 3))
	node.pressed.connect(on_pressed)
	return node


static func clear(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


static func _box(border: Color, alpha: float, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.border_color = Color(border, alpha)
	style.set_border_width_all(width)
	style.set_corner_radius_all(3)
	return style
