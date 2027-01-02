class_name SpikedBall
extends Node2D
## Rolls through the horde, curving toward whoever it has not hit yet, and bounces off walls.
## It hunts around the ship, so the player gets to watch it work.

const GROUP_NAME: StringName = &"spiked_balls"
const LIFETIME: float = 3.0
const SPEED: float = 640.0
const TURN_RATE: float = 5.0
const SEEK_RANGE: float = 520.0
## About the distance from the ship to the top and bottom of the screen.
const LEASH: float = 340.0
## Each enemy can be hit again once the ball has come around.
const REHIT_DELAY: float = 0.45
const KNOCKBACK: float = 420.0
const WALL_MASK: int = 1
const SHOCK_INTERVAL: float = 0.22
const SHOCK_RANGE: float = 190.0
const SPIKES: int = 9
const INK: Color = Color(0.02, 0.027, 0.043)

## True while a ball deals its damage, so kill effects can tell what caused the kill.
static var is_striking: bool = false

var direction: Vector2 = Vector2.RIGHT
var radius: float = 28.0
var damage: float = 40.0
var color: Color = Color.WHITE
## Above zero with the Storm Ball fusion: shocks enemies it passes for this much.
var shock_damage: float = 0.0

var _age: float = 0.0
var _shock_timer: float = 0.0
var _hit_at: Dictionary[int, float] = {}
var _trail: Array[Vector2] = []


func _ready() -> void:
	add_to_group(GROUP_NAME)
	z_index = 5
	EventBus.run_started.connect(queue_free.unbind(2))
	EventBus.floor_descended.connect(queue_free.unbind(1))


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		JuiceManager.trigger_ball_broke(global_position, radius, color)
		queue_free()
		return
	_steer(delta)
	_bounce(SPEED * delta)
	_trail.push_front(global_position)
	_trail.resize(mini(_trail.size(), 7))
	global_position += direction * SPEED * delta
	_strike()
	if shock_damage > 0.0:
		_shock(delta)
	queue_redraw()


func _steer(delta: float) -> void:
	var ship := get_tree().get_first_node_in_group(&"player") as Node2D
	var fresh: EnemyBase = null
	var best: float = SEEK_RANGE * SEEK_RANGE
	for enemy: EnemyBase in CombatUtils.get_enemies_in_radius(get_tree(), global_position, SEEK_RANGE):
		var distance: float = global_position.distance_squared_to(enemy.global_position)
		if distance < best and _can_hit(enemy) and (ship == null or ship.global_position.distance_to(enemy.global_position) < LEASH):
			best = distance
			fresh = enemy
	var goal: Node2D = fresh
	if goal == null and ship != null and ship.global_position.distance_to(global_position) > LEASH:
		goal = ship
	if goal != null:
		var wanted: float = global_position.direction_to(goal.global_position).angle()
		direction = Vector2.from_angle(rotate_toward(direction.angle(), wanted, TURN_RATE * delta))


func _bounce(step: float) -> void:
	var query := PhysicsRayQueryParameters2D.create(global_position, global_position + direction * (step + radius), WALL_MASK)
	var hit: Dictionary = get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or direction.dot(hit["normal"]) >= 0.0:
		return
	direction = direction.bounce(hit["normal"])
	JuiceManager.trigger_ball_bounced(hit["position"], hit["normal"], color)


func _can_hit(enemy: EnemyBase) -> bool:
	return _age - float(_hit_at.get(enemy.get_instance_id(), -REHIT_DELAY)) >= REHIT_DELAY


func _strike() -> void:
	for enemy: EnemyBase in CombatUtils.get_enemies_in_radius(get_tree(), global_position, radius + 14.0):
		if enemy.is_dead or not _can_hit(enemy):
			continue
		_hit_at[enemy.get_instance_id()] = _age
		var push: Vector2 = (direction + global_position.direction_to(enemy.global_position)).normalized()
		JuiceManager.trigger_ball_hit(enemy.global_position, push, color)
		enemy.apply_knockback(push * KNOCKBACK)
		is_striking = true
		enemy.take_damage(damage, push)
		is_striking = false


func _shock(delta: float) -> void:
	_shock_timer -= delta
	if _shock_timer > 0.0:
		return
	_shock_timer = SHOCK_INTERVAL
	for enemy: EnemyBase in CombatUtils.get_nearest_enemies(get_tree(), global_position, SHOCK_RANGE, 3):
		if enemy.is_dead:
			continue
		JuiceManager.trigger_chain_arc(global_position, enemy.global_position, color.lerp(Color.WHITE, 0.35))
		enemy.take_damage(shock_damage, global_position.direction_to(enemy.global_position))


## Solid steel with a hard rim. Shrinking copies behind it show where it has been.
func _draw() -> void:
	for i: int in range(_trail.size() - 1, 0, -1):
		var fade: float = 1.0 - float(i) / float(_trail.size())
		draw_circle(_trail[i] - global_position, radius * (0.35 + 0.5 * fade), color.darkened(0.65 - 0.4 * fade))
	var turn: float = _age * 13.0 * signf(direction.x + 0.001)
	_draw_star(radius * 1.5 + 4.0, radius * 0.9 + 4.0, turn, INK)
	_draw_star(radius * 1.45, radius * 0.9, turn, Color.WHITE)
	draw_circle(Vector2.ZERO, radius, INK)
	draw_circle(Vector2.ZERO, radius - 3.5, color)
	draw_circle(Vector2(radius, radius) * 0.18, radius * 0.66, color.darkened(0.35))
	draw_circle(Vector2(-radius, -radius) * 0.34, radius * 0.2, Color.WHITE)


func _draw_star(outer: float, inner: float, turn: float, tone: Color) -> void:
	var points := PackedVector2Array()
	for i: int in SPIKES * 2:
		points.append(Vector2.from_angle(turn + TAU * float(i) / float(SPIKES * 2)) * (outer if i % 2 == 0 else inner))
	draw_colored_polygon(points, tone)
