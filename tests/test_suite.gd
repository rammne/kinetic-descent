class_name TestSuite
extends Node
## Base class for headless suites. Every method named `test_*` runs in its own clean world.

var failures: Array[String] = []
var checks: int = 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func check_eq(actual: Variant, expected: Variant, message: String) -> void:
	check(actual == expected, "%s (expected %s, got %s)" % [message, expected, actual])


func check_near(actual: float, expected: float, message: String, tolerance: float = 0.001) -> void:
	check(absf(actual - expected) <= tolerance, "%s (expected %.4f, got %.4f)" % [message, expected, actual])


func wait_physics(frames: int = 1) -> void:
	for _i: int in frames:
		await get_tree().physics_frame


## Waits in game time. Hitstop slows the clock for a real-time duration, so counting
## frames would be wrong whenever the suite runs faster than real time.
func wait_seconds(seconds: float) -> void:
	var elapsed: float = 0.0
	while elapsed < seconds - 0.0001:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()


## Waits until `condition` holds or `timeout` game seconds pass. Returns whether it held.
func wait_until(condition: Callable, timeout: float) -> bool:
	var elapsed: float = 0.0
	while elapsed < timeout:
		if condition.call():
			return true
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
	return condition.call()


func spawn(scene_path: String, at: Vector2 = Vector2.ZERO) -> Node:
	var node: Node = (load(scene_path) as PackedScene).instantiate()
	if node is Node2D:
		(node as Node2D).position = at
	add_child(node)
	return node


## Player with mouse aim replaced by a fixed direction, so tests do not depend on a cursor.
func spawn_player(at: Vector2 = Vector2.ZERO, aim: Vector2 = Vector2.RIGHT) -> Player:
	var player := spawn("res://scenes/player/player.tscn", at) as Player
	player.set_virtual_aim_direction(aim)
	return player


func cleanup() -> void:
	get_tree().paused = false
	for child: Node in get_children():
		child.queue_free()
	await wait_physics(2)
	while Engine.time_scale < 1.0:
		await get_tree().process_frame
