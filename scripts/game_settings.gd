class_name GameSettings
extends RefCounted
## Player options persisted in user://settings.cfg.

const PATH: String = "user://settings.cfg"

static var aim_assist_enabled: bool = true


static func _static_init() -> void:
	var config := ConfigFile.new()
	if config.load(PATH) == OK:
		aim_assist_enabled = bool(config.get_value("controls", "aim_assist", true))


static func set_aim_assist(enabled: bool) -> void:
	aim_assist_enabled = enabled
	var config := ConfigFile.new()
	config.set_value("controls", "aim_assist", enabled)
	var error: Error = config.save(PATH)
	if error != OK:
		push_warning("GameSettings: could not save settings (%s)" % error_string(error))
