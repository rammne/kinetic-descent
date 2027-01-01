extends Node
## Local leaderboard behind an async signal interface, so a Phase 2 online backend can
## replace the storage without touching gameplay code (#23, GDD §10).

signal score_submitted(success: bool, entry: Dictionary)
signal scores_fetched(mode: StringName, entries: Array[Dictionary])

const SAVE_PATH: String = "user://leaderboard.json"
const MODE_ENDLESS: StringName = &"endless"
const MODE_DAILY: StringName = &"daily"
const MAX_ENTRIES: int = 50
const INT_FIELDS: Array[String] = ["score", "floor", "kills", "best_reload_streak", "seed"]

## Tests point this at a scratch file.
var save_path: String = SAVE_PATH


## Stores the entry and reports it back with its 1-based "rank" (0 if it missed the board).
func submit_score(mode: StringName, entry: Dictionary) -> void:
	var stored: Dictionary = entry.duplicate()
	stored["date"] = Time.get_date_string_from_system(true)

	var data: Dictionary = _load()
	var board: Array[Dictionary] = _board(data, mode)
	# Ties rank below the earlier run that set the score first.
	var index: int = 0
	while index < board.size() and int(board[index]["score"]) >= int(stored["score"]):
		index += 1
	board.insert(index, stored)
	data[String(mode)] = board.slice(0, MAX_ENTRIES)

	var success: bool = _save(data)
	var result: Dictionary = stored.duplicate()
	result["rank"] = _rank_of(board, index, mode)
	score_submitted.emit.call_deferred(success, result)


## Daily results only include runs on today's seed, since other days are different arenas.
func fetch_top_scores(mode: StringName, limit: int = 10) -> void:
	var entries: Array[Dictionary] = _visible_entries(_board(_load(), mode), mode).slice(0, limit)
	scores_fetched.emit.call_deferred(mode, entries)


func _rank_of(board: Array[Dictionary], index: int, mode: StringName) -> int:
	if index >= MAX_ENTRIES:
		return 0
	var seed_value: int = int(board[index]["seed"])
	var rank: int = 1
	for i: int in index:
		if mode != MODE_DAILY or int(board[i]["seed"]) == seed_value:
			rank += 1
	return rank


func _visible_entries(board: Array[Dictionary], mode: StringName) -> Array[Dictionary]:
	if mode != MODE_DAILY:
		return board
	var today: int = RunState.get_daily_seed_from_utc()
	return board.filter(func(entry: Dictionary) -> bool: return int(entry["seed"]) == today)


## Returns the mode's valid entries. JSON turns integers into floats, so restore them here.
func _board(data: Dictionary, mode: StringName) -> Array[Dictionary]:
	var board: Array[Dictionary] = []
	var raw: Variant = data.get(String(mode), [])
	if not raw is Array:
		return board
	for item: Variant in raw:
		if not item is Dictionary or not (item as Dictionary).has("score"):
			continue
		var entry: Dictionary = item
		for field: String in INT_FIELDS:
			entry[field] = int(entry.get(field, 0))
		board.append(entry)
	return board


func _load() -> Dictionary:
	if not FileAccess.file_exists(save_path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(save_path)) == OK and json.data is Dictionary:
		return json.data
	# Keep the unreadable file instead of silently overwriting someone's scores.
	push_warning("LeaderboardService: %s is corrupt, moved to .bak" % save_path)
	DirAccess.rename_absolute(save_path, save_path + ".bak")
	return {}


func _save(data: Dictionary) -> bool:
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		push_warning("LeaderboardService: cannot write %s (%s)" % [save_path, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(JSON.stringify(data, "\t"))
	return true
