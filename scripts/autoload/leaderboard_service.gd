extends Node
## Local leaderboard persistence stub behind an async signal interface (Phase 2 online-ready).
## Full implementation lands in Slice 4 (#23).

signal score_submitted(success: bool, entry: Dictionary)
signal scores_fetched(mode: StringName, entries: Array[Dictionary])

const SAVE_PATH: String = "user://leaderboard.json"
const MODE_ENDLESS: StringName = &"endless"
const MODE_DAILY: StringName = &"daily"


func submit_score(_mode: StringName, entry: Dictionary) -> void:
	call_deferred("emit_signal", "score_submitted", true, entry)


func fetch_top_scores(mode: StringName, _limit: int = 10) -> void:
	var empty_entries: Array[Dictionary] = []
	call_deferred("emit_signal", "scores_fetched", mode, empty_entries)
