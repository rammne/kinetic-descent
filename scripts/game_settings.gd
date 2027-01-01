class_name GameSettings
extends RefCounted
## Player options persisted in user://settings.cfg.

const PATH: String = "user://settings.cfg"

static var aim_assist_enabled: bool = true
## Off replaces full-screen impact frames and flashes with in-world effects only.
static var screen_flashes_enabled: bool = true
static var vibration_enabled: bool = true


static func _static_init() -> void:
	var config := ConfigFile.new()
	if config.load(PATH) == OK:
		aim_assist_enabled = bool(config.get_value("controls", "aim_assist", true))
		screen_flashes_enabled = bool(config.get_value("accessibility", "screen_flashes", true))
		vibration_enabled = bool(config.get_value("accessibility", "vibration", true))


## Phones and tablets, as an app or in a browser.
static func is_handheld() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")


static func set_aim_assist(enabled: bool) -> void:
	aim_assist_enabled = enabled
	_save()


static func set_screen_flashes(enabled: bool) -> void:
	screen_flashes_enabled = enabled
	_save()


static func set_vibration(enabled: bool) -> void:
	vibration_enabled = enabled
	_save()


static func _save() -> void:
	var config := ConfigFile.new()
	config.set_value("controls", "aim_assist", aim_assist_enabled)
	config.set_value("accessibility", "screen_flashes", screen_flashes_enabled)
	config.set_value("accessibility", "vibration", vibration_enabled)
	var error: Error = config.save(PATH)
	if error != OK:
		push_warning("GameSettings: could not save settings (%s)" % error_string(error))
