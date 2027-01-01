class_name KineticOverclock
extends OverclockResource
## Raw fire rate and pierce, paid for with a much tighter Active Reload.


func _init() -> void:
	id = &"kinetic_overclock"
	display_name = "Kinetic Overclock"
	tier = OverclockTier.UNSTABLE
	description = "+60% fire rate and +1 pierce, but the Active Reload sweet spot is 35% narrower."
	upgrade_notes = ["+80% fire rate. The sweet spot stays 35% narrower.", "+100% fire rate and +2 pierce. The sweet spot stays 35% narrower."]
	accent_color = Color(1.0, 0.117647, 0.337255)
	active_reload_sweet_spot_scale = 0.65
	_on_level_changed()


func _on_level_changed() -> void:
	fire_rate_multiplier = scaled(1.6, 1.8, 2.0)
	bonus_pierce = int(scaled(1, 1, 2))
