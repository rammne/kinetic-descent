class_name MainMenu
extends Control
## Title screen: Endless, Daily, leaderboard and options (#23).

const GAME_SCENE: String = "res://scenes/main.tscn"
const MENU_DECK_SEED: int = 5 # stencils the number on the right, clear of the buttons

var _aim_assist_button: Button = null
var _flash_button: Button = null
var _vibration_button: Button = null

@onready var _buttons: VBoxContainer = $Center/Column/Buttons
@onready var _leaderboard: LeaderboardPanel = $Leaderboard


func _ready() -> void:
	_buttons.add_child(UiKit.button("ENDLESS RUN", UiKit.CYAN, _start_run.bind(false)))
	_buttons.add_child(UiKit.button("DAILY RUN", UiKit.CYAN, _start_run.bind(true)))
	_buttons.add_child(UiKit.button("LEADERBOARD", Color.WHITE, _leaderboard.open))
	_aim_assist_button = UiKit.button("", UiKit.MUTED, _toggle_aim_assist)
	_buttons.add_child(_aim_assist_button)
	_flash_button = UiKit.button("", UiKit.MUTED, _toggle_screen_flashes)
	_buttons.add_child(_flash_button)
	_vibration_button = UiKit.button("", UiKit.MUTED, _toggle_vibration)
	_buttons.add_child(_vibration_button)
	if not OS.has_feature("mobile") and not OS.has_feature("web"):
		_buttons.add_child(UiKit.button("QUIT", UiKit.MUTED, get_tree().quit))
	_refresh_options()
	for button: Button in _buttons.get_children():
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT


func _start_run(daily: bool) -> void:
	# Browsers only allow fullscreen after a tap. iPhones ignore the request.
	if OS.has_feature("web") and GameSettings.is_handheld():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	RunState.start_new_run(-1, daily)
	get_tree().change_scene_to_file(GAME_SCENE)


func _toggle_aim_assist() -> void:
	GameSettings.set_aim_assist(not GameSettings.aim_assist_enabled)
	_refresh_options()


func _toggle_screen_flashes() -> void:
	GameSettings.set_screen_flashes(not GameSettings.screen_flashes_enabled)
	_refresh_options()


func _toggle_vibration() -> void:
	GameSettings.set_vibration(not GameSettings.vibration_enabled)
	_refresh_options()


func _refresh_options() -> void:
	_aim_assist_button.text = "TOUCH AIM ASSIST: %s" % ("ON" if GameSettings.aim_assist_enabled else "OFF")
	_flash_button.text = "SCREEN FLASHES: %s" % ("ON" if GameSettings.screen_flashes_enabled else "OFF")
	_vibration_button.text = "VIBRATION: %s" % ("ON" if GameSettings.vibration_enabled else "OFF")


## The menu stands on the same painted deck the game is played on.
func _draw() -> void:
	var deck := Vector2(1792.0, 1152.0)
	draw_set_transform(Vector2(size.x - deck.x + 64.0, (size.y - deck.y) * 0.5))
	FloorPainter.paint(self, deck, 1, MENU_DECK_SEED, false)
