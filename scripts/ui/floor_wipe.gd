class_name FloorWipe
extends CanvasLayer
## Covers the arena rebuild between floors, then slides away to show the new one (#19).

const HOLD: float = 0.16
const SLIDE: float = 0.38

var _tween: Tween = null

@onready var _panel: ColorRect = $Panel
@onready var _label: Label = $Panel/Label


func _ready() -> void:
	visible = false
	EventBus.floor_descended.connect(play)


func play(floor_index: int) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_label.text = "FLOOR %02d" % floor_index
	_panel.position = Vector2.ZERO
	visible = true
	_tween = create_tween()
	_tween.tween_interval(HOLD)
	_tween.tween_property(_panel, "position:y", -_panel.size.y, SLIDE).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_callback(hide)
