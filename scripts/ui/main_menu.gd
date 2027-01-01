class_name MainMenu
extends Control
## Title screen: Endless, Daily, leaderboard and options (#23).

const GAME_SCENE: String = "res://scenes/main.tscn"

var _aim_assist_button: Button = null

@onready var _buttons: VBoxContainer = $Center/Column/Buttons
@onready var _leaderboard: LeaderboardPanel = $Leaderboard


func _ready() -> void:
	var endless: Button = UiKit.button("ENDLESS RUN", UiKit.CYAN, _start_run.bind(false))
	_buttons.add_child(endless)
	_buttons.add_child(UiKit.button("DAILY RUN", UiKit.CYAN, _start_run.bind(true)))
	_buttons.add_child(UiKit.button("LEADERBOARD", Color.WHITE, _leaderboard.open))
	_aim_assist_button = UiKit.button("", UiKit.MUTED, _toggle_aim_assist)
	_buttons.add_child(_aim_assist_button)
	if not OS.has_feature("mobile"):
		_buttons.add_child(UiKit.button("QUIT", UiKit.MUTED, get_tree().quit))
	_refresh_aim_assist()
	endless.grab_focus()


func _start_run(daily: bool) -> void:
	RunState.start_new_run(-1, daily)
	get_tree().change_scene_to_file(GAME_SCENE)


func _toggle_aim_assist() -> void:
	GameSettings.set_aim_assist(not GameSettings.aim_assist_enabled)
	_refresh_aim_assist()


func _refresh_aim_assist() -> void:
	_aim_assist_button.text = "TOUCH AIM ASSIST: %s" % ("ON" if GameSettings.aim_assist_enabled else "OFF")
