class_name LeaderboardPanel
extends CanvasLayer
## Top 10 local scores with Endless and Daily tabs (#23).

const COLUMNS: Array[String] = ["RANK", "SCORE", "FLOOR", "KILLS", "RELOAD STREAK", "DATE"]

var _mode: StringName = &"endless"

@onready var _title: Label = $Root/Center/Column/Title
@onready var _grid: GridContainer = $Root/Center/Column/Grid
@onready var _buttons: HBoxContainer = $Root/Center/Column/Buttons


func _ready() -> void:
	visible = false
	_grid.columns = COLUMNS.size()
	_buttons.add_child(UiKit.button("ENDLESS", UiKit.CYAN, open.bind(LeaderboardService.MODE_ENDLESS)))
	_buttons.add_child(UiKit.button("TODAY'S DAILY", UiKit.CYAN, open.bind(LeaderboardService.MODE_DAILY)))
	_buttons.add_child(UiKit.button("BACK", UiKit.MUTED, hide))
	LeaderboardService.scores_fetched.connect(_on_scores_fetched)


func open(mode: StringName = LeaderboardService.MODE_ENDLESS) -> void:
	_mode = mode
	_title.text = "TODAY'S DAILY" if mode == LeaderboardService.MODE_DAILY else "ENDLESS"
	visible = true
	LeaderboardService.fetch_top_scores(mode)


func _on_scores_fetched(mode: StringName, entries: Array[Dictionary]) -> void:
	if mode != _mode:
		return
	UiKit.clear(_grid)
	for column: String in COLUMNS:
		_add_cell(column, UiKit.MUTED)
	for i: int in entries.size():
		var entry: Dictionary = entries[i]
		var color: Color = UiKit.CYAN if i == 0 else Color.WHITE
		for value: Variant in [i + 1, entry["score"], entry["floor"], entry["kills"], entry["best_reload_streak"], entry.get("date", "-")]:
			_add_cell(str(value), color)
	if entries.is_empty():
		_add_cell("No runs yet", UiKit.MUTED)


func _add_cell(text: String, color: Color) -> void:
	var cell: Label = UiKit.label(text, 23, color)
	cell.custom_minimum_size.x = 130.0
	_grid.add_child(cell)
