class_name AcidOrb
extends Projectile
## Lobbed orb. Splashes an acid pool wherever it lands.

const SPLASH_MIN_FLIGHT: float = 0.3

@export var pool_scene: PackedScene = preload("res://scenes/combat/acid_pool.tscn")


func launch_at(target_position: Vector2, orb_speed: float, orb_damage: float) -> void:
	var to_target: Vector2 = target_position - global_position
	initialize(to_target, OwnerFaction.ENEMY, orb_speed, orb_damage)
	lifetime = maxf(to_target.length() / maxf(orb_speed, 1.0), SPLASH_MIN_FLIGHT)


func _on_impact() -> void:
	if pool_scene == null or not is_inside_tree():
		return
	var pool := pool_scene.instantiate() as Node2D
	pool.position = global_position
	get_parent().add_child.call_deferred(pool)
