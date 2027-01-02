class_name Starburst
extends OverclockResource
## Every landed reload fires piercing shots in all directions. They are real bullets, so their
## kills feed every other Overclock.

const SHOT_SPEED: float = 900.0
const SHOT_LIFETIME: float = 0.5
const SHOT_COLOR: Color = Color(0.8, 0.92, 1.0)


func _init() -> void:
	id = &"starburst"
	display_name = "Starburst"
	tier = OverclockTier.BALANCED
	description = "Landing an Active Reload fires 16 piercing shots in every direction."
	upgrade_notes = ["Fires 20 harder shots that pierce 4 enemies.", "Fires 28 heavy shots that pierce 6 enemies."]
	accent_color = SHOT_COLOR


func on_active_reload(player: Node, position: Vector2) -> void:
	# The reload can land inside a physics callback, where new bodies cannot be added yet.
	_fire.call_deferred(player, position)


func _fire(player: Player, position: Vector2) -> void:
	var is_burning: bool = OverclockFusion.is_active(&"sunburst")
	var color: Color = JuiceManager.COLOR_FIRE if is_burning else SHOT_COLOR
	var count: int = int(scaled(16, 20, 28))
	# Loaded on use: a preload here would be circular (projectile -> player -> overclocks).
	var scene := load("res://scenes/combat/projectile.tscn") as PackedScene
	for i: int in count:
		var direction: Vector2 = player.aim_direction.rotated(TAU * float(i) / float(count))
		var shot := scene.instantiate() as Projectile
		player.get_parent().add_child(shot)
		shot.global_position = position
		shot.initialize(direction, Projectile.OwnerFaction.PLAYER, SHOT_SPEED, player.weapon.damage * scaled(1.25, 1.6, 2.2), int(scaled(3, 4, 6)))
		shot.set_look(color, 1.9)
		shot.lifetime = SHOT_LIFETIME
		shot.is_from_overclock = true
		shot.ignites = is_burning
	JuiceManager.trigger_starburst(position, player.aim_direction, count, color)
