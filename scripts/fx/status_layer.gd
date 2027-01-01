class_name StatusLayer
extends Node2D
## Draws what the Overclocks have done to each enemy: ice around frozen ones, fire on burning
## ones, and a live web between wired ones. Everything goes out as a single batch.

const LINK_REFRESH: float = 0.1
const LINK_RANGE: float = 210.0
const INK: Color = Color(0.02, 0.027, 0.043)
const ICE_SPIKES: int = 5

var _points: PackedVector2Array = PackedVector2Array()
var _colors: PackedColorArray = PackedColorArray()
var _links: Array[Array] = []
var _link_timer: float = 0.0
var _time: float = 0.0


func _process(delta: float) -> void:
	_time += delta
	_link_timer -= delta
	if _link_timer <= 0.0:
		_link_timer = LINK_REFRESH
		_refresh_links()
	queue_redraw()


## Joins every wired enemy to its nearest wired neighbor that is not joined to it already.
func _refresh_links() -> void:
	_links.clear()
	var wired: Array[EnemyBase] = []
	for node: Node in get_tree().get_nodes_in_group(EnemyBase.GROUP_NAME):
		var enemy := node as EnemyBase
		if enemy.wired_timer > 0.0 and not enemy.is_dead:
			wired.append(enemy)
	for i: int in range(1, wired.size()):
		var best: EnemyBase = null
		var best_distance: float = LINK_RANGE * LINK_RANGE
		for j: int in i:
			var distance: float = wired[i].global_position.distance_squared_to(wired[j].global_position)
			if distance < best_distance:
				best_distance = distance
				best = wired[j]
		if best != null:
			_links.append([wired[i], best])


func _draw() -> void:
	_points.clear()
	_colors.clear()
	for link: Array in _links:
		if is_instance_valid(link[0]) and is_instance_valid(link[1]):
			_add_wire((link[0] as Node2D).global_position, (link[1] as Node2D).global_position)
	for node: Node in get_tree().get_nodes_in_group(EnemyBase.GROUP_NAME):
		var enemy := node as EnemyBase
		if enemy.is_dead:
			continue
		if enemy.freeze_timer > 0.0:
			_add_ice(enemy)
		if enemy.burn_timer > 0.0:
			_add_fire(enemy)
	if not _points.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), JuiceManager.get_sequence(_points.size()), _points, _colors)


func _add(a: Vector2, b: Vector2, c: Vector2, color: Color) -> void:
	_points.append_array(PackedVector2Array([a, b, c]))
	_colors.append_array(PackedColorArray([color, color, color]))


func _add_ice(enemy: EnemyBase) -> void:
	var at: Vector2 = enemy.global_position
	var radius: float = enemy.get_body_radius()
	# A fixed pattern per enemy, so the crystals stand still.
	var turn: float = float(enemy.get_instance_id() % 97)
	for i: int in ICE_SPIKES:
		var dir: Vector2 = Vector2.from_angle(turn + TAU * float(i) / float(ICE_SPIKES))
		var base: Vector2 = at + dir * radius * 0.45
		var tip: Vector2 = at + dir * radius * (1.5 + 0.45 * fposmod(turn * float(i + 1) * 0.37, 1.0))
		var side: Vector2 = dir.orthogonal() * radius * 0.34
		_add(base - side * 1.3, base + side * 1.3, tip + dir * 3.0, INK)
		_add(base - side, base, tip, Color.WHITE)
		_add(base, base + side, tip, JuiceManager.COLOR_ICE.darkened(0.18))


func _add_fire(enemy: EnemyBase) -> void:
	var radius: float = enemy.get_body_radius()
	var seed_offset: float = float(enemy.get_instance_id() % 61)
	for i: int in 3:
		var flicker: float = 0.7 + 0.45 * sin(_time * (17.0 + 4.0 * float(i)) + seed_offset + float(i) * 2.0)
		var base: Vector2 = enemy.global_position + Vector2(float(i - 1) * radius * 0.6, radius * 0.2)
		var tip: Vector2 = base + Vector2(sin(_time * 11.0 + seed_offset + float(i)) * 5.0, -radius * (2.5 if i == 1 else 1.7) * flicker)
		var half := Vector2(radius * 0.38, 0.0)
		_add(base - half, base + half, tip, JuiceManager.COLOR_EMBER if i != 1 else JuiceManager.COLOR_FIRE)
		_add(base - half * 0.5, base + half * 0.5, base.lerp(tip, 0.55), Color.WHITE if i == 1 else JuiceManager.COLOR_FIRE)


func _add_wire(from: Vector2, to: Vector2) -> void:
	var side: Vector2 = from.direction_to(to).orthogonal()
	var previous: Vector2 = from
	for i: int in range(1, 6):
		var along: float = float(i) / 5.0
		var wave: float = sin(along * 9.0 + _time * 38.0) * 5.0 * sin(along * PI)
		var point: Vector2 = from.lerp(to, along) + side * wave
		_add(previous - side * 1.7, previous + side * 1.7, point + side * 1.7, JuiceManager.COLOR_CYAN)
		_add(previous - side * 1.7, point + side * 1.7, point - side * 1.7, JuiceManager.COLOR_CYAN)
		previous = point
	# A bright pulse races along every wire.
	var pulse: Vector2 = from.lerp(to, fposmod(_time * 3.0, 1.0))
	_add(pulse - side * 4.0, pulse + side * 4.0, pulse + from.direction_to(to) * 11.0, Color.WHITE)
