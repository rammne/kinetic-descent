class_name GameOver
extends CanvasLayer
## Run summary with one-tap restart (#23).

const MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"
const SHOW_DELAY: float = 0.7

var _summary: Dictionary = {}
var _rank: int = 0
var _token: int = 0

@onready var _title: Label = $Root/Center/Column/Title
@onready var _score: Label = $Root/Center/Column/Score
@onready var _details: Label = $Root/Center/Column/Details
@onready var _buttons: HBoxContainer = $Root/Center/Column/Buttons


func _ready() -> void:
	visible = false
	_buttons.add_child(UiKit.button("RETRY", UiKit.CYAN, _retry))
	_buttons.add_child(UiKit.button("MENU", UiKit.MUTED, _open_menu))
	EventBus.run_ended.connect(_on_run_ended)
	EventBus.run_started.connect(_on_run_started)
	LeaderboardService.score_submitted.connect(_on_score_submitted)


func _on_run_ended(summary: Dictionary) -> void:
	_summary = summary
	_token += 1
	var token: int = _token
	await get_tree().create_timer(SHOW_DELAY).timeout
	# A restart during the delay cancels this screen.
	if token != _token:
		return
	_refresh()
	visible = true


## Enter retries. RETRY is deliberately not focused: a focused button also takes Space, and a player
## still mashing keys when they die would skip their own results.
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if visible and key.pressed and not key.echo and key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		_retry()


func _on_score_submitted(_success: bool, entry: Dictionary) -> void:
	_rank = int(entry["rank"])
	if visible:
		_refresh()


func _refresh() -> void:
	_title.text = "NEW BEST" if _rank == 1 else "RUN OVER"
	_score.text = str(_summary["score"])
	var rank_text: String = "RANK #%d" % _rank if _rank > 0 else "UNRANKED"
	_details.text = "%s   %s\nFLOOR %d     KILLS %d     RELOAD STREAK %d     %d:%02d" % [
		"DAILY" if _summary["daily"] else "ENDLESS", rank_text,
		_summary["floor"], _summary["kills"], _summary["best_reload_streak"],
		int(_summary["duration"]) / 60, int(_summary["duration"]) % 60,
	]


func _retry() -> void:
	RunState.start_new_run(-1, RunState.is_daily_seed)


func _open_menu() -> void:
	get_tree().change_scene_to_file(MENU_SCENE)


func _on_run_started(_run_seed: int, _is_daily: bool) -> void:
	_token += 1
	_rank = 0
	visible = false
