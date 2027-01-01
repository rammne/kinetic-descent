class_name CombatUtils
extends RefCounted
## Shared area-of-effect helpers. Uses the "enemies" group instead of physics queries,
## so it is safe to call from inside physics callbacks.


static func get_enemies_in_radius(tree: SceneTree, origin: Vector2, radius: float, exclude: Node = null) -> Array[EnemyBase]:
	var found: Array[EnemyBase] = []
	if tree == null:
		return found
	var radius_sq: float = radius * radius
	for node: Node in tree.get_nodes_in_group(EnemyBase.GROUP_NAME):
		var enemy := node as EnemyBase
		if enemy == null or enemy == exclude or enemy.is_dead:
			continue
		if enemy.global_position.distance_squared_to(origin) <= radius_sq:
			found.append(enemy)
	return found


## The closest living enemies first, skipping everything in `exclude`.
static func get_nearest_enemies(tree: SceneTree, origin: Vector2, radius: float, count: int, exclude: Array = []) -> Array[EnemyBase]:
	var found: Array[EnemyBase] = []
	for enemy: EnemyBase in get_enemies_in_radius(tree, origin, radius):
		if enemy not in exclude:
			found.append(enemy)
	found.sort_custom(func(a: EnemyBase, b: EnemyBase) -> bool:
		return a.global_position.distance_squared_to(origin) < b.global_position.distance_squared_to(origin))
	return found.slice(0, count)


## Damages every living enemy in range, ignoring directional armor. Returns how many were hit.
static func explode(tree: SceneTree, origin: Vector2, radius: float, damage: float, knockback: float = 0.0, exclude: Node = null) -> int:
	var hits: int = 0
	for enemy: EnemyBase in get_enemies_in_radius(tree, origin, radius, exclude):
		# An earlier victim's on-kill effects may already have finished this one off.
		if not is_instance_valid(enemy) or enemy.is_dead:
			continue
		var push: Vector2 = origin.direction_to(enemy.global_position)
		if knockback > 0.0:
			enemy.apply_knockback(push * knockback)
		enemy.take_damage(damage, push, false)
		hits += 1
	return hits
