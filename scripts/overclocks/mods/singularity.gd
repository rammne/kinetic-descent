class_name Singularity
extends OverclockResource
## At a full reload streak, every landed reload opens a well that drags enemies together and bursts.

const THROW_DISTANCE: float = 190.0


func _init() -> void:
	id = &"singularity"
	display_name = "Singularity"
	tier = OverclockTier.UNSTABLE
	description = "At a x5 reload streak, each landed reload drags enemies into a clump ahead of you, then bursts."
	upgrade_notes = ["Works from a x4 streak, with a stronger burst.", "Works from a x3 streak, with a wider pull and a huge burst."]
	accent_color = Color(0.6, 0.3, 1.0)


func on_active_reload(player: Node, position: Vector2) -> void:
	if RunState.reload_streak < int(scaled(5, 4, 3)):
		return
	var source := player as Player
	var well := GravityWell.new()
	well.pull_radius = scaled(300.0, 340.0, 400.0)
	well.blast_radius = scaled(130.0, 150.0, 175.0)
	well.blast_damage = scaled(60.0, 90.0, 130.0)
	if OverclockFusion.is_active(&"solar_well"):
		well.fire = OverclockFusion.get_owned(&"wildfire") as Wildfire
	well.position = position + source.aim_direction * THROW_DISTANCE
	source.get_parent().add_child.call_deferred(well)


func get_charge() -> float:
	return minf(float(RunState.reload_streak) / (scaled(5.0, 4.0, 3.0) - 1.0), 1.0)
