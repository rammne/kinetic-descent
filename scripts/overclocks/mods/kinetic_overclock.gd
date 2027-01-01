class_name KineticOverclock
extends OverclockResource
## Raw fire rate and pierce, paid for with a much tighter Active Reload.


func _init() -> void:
	id = &"kinetic_overclock"
	display_name = "Kinetic Overclock"
	tier = OverclockTier.UNSTABLE
	description = "+60% fire rate and +1 pierce, but the Active Reload sweet spot is 35% narrower."
	accent_color = Color(1.0, 0.117647, 0.337255)
	fire_rate_multiplier = 1.6
	bonus_pierce = 1
	active_reload_sweet_spot_scale = 0.65
