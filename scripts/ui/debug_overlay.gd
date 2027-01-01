class_name DebugOverlay
extends CanvasLayer
## Toggleable Director readout (F3): pacing state, stress, budget and population (#14).

const REFRESH_INTERVAL: float = 0.1

var _refresh_timer: float = 0.0

@onready var _label: Label = $Panel/Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_debug"):
		visible = not visible
		_refresh_timer = 0.0


func _process(delta: float) -> void:
	if not visible:
		return
	_refresh_timer -= delta
	if _refresh_timer > 0.0:
		return
	_refresh_timer = REFRESH_INTERVAL
	_label.text = _build_report()


func _build_report() -> String:
	var lines: PackedStringArray = [
		"FPS %d   SEED %d   FLOOR %d" % [Engine.get_frames_per_second(), RunState.run_seed, RunState.floor_index],
	]
	var director := get_tree().get_first_node_in_group(AIDirector.GROUP_NAME) as AIDirector
	if director == null:
		lines.append("DIRECTOR  none")
		return "\n".join(lines)
	var info: Dictionary = director.get_debug_info()
	lines.append("DIRECTOR  %s  %.1fs" % [info["state"], info["state_time"]])
	lines.append("STRESS    %.2f  %s" % [info["stress"], _bar(info["stress"])])
	lines.append("BUDGET    %d / %d" % [info["budget_remaining"], info["budget"]])
	lines.append("ENEMIES   %d   SPECIALS %d / %d" % [info["alive"], info["specials"], info["special_cap"]])
	lines.append("PLAYER    %s" % info["behavior"])
	return "\n".join(lines)


func _bar(ratio: float) -> String:
	var filled: int = roundi(clampf(ratio, 0.0, 1.0) * 20.0)
	return "[%s%s]" % ["#".repeat(filled), "-".repeat(20 - filled)]
