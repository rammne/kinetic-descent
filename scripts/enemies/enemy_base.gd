class_name EnemyBase
extends CharacterBody2D
## Base enemy contract (Slice 0 #03).
## Subclassed by Swarmer & Pouncer (#07) and Spitter & Bulwark (#11).

const GROUP_NAME: StringName = &"enemies"
const KNOCKBACK_DECEL: float = 1300.0
const SIGHT_MASK: int = 33 # world (1) + destructible (32)
const STEER_REFRESH: float = 0.25
const SEPARATION_REFRESH: float = 0.1
## At least as wide as the two largest bodies touching.
const CROWD_CELL: float = 64.0
const SEPARATION_SPEED: float = 120.0
const NAV_AGENT_RADIUS: float = 16.0
const WAYPOINT_TOLERANCE: float = 5.0
## How long an overcharged hit keeps an enemy primed for Volatile Shells.
const OVERCHARGED_HIT_WINDOW: float = 1.5
# Strong enough to read over the orange Swarmers: fire yellow, electric white.
const BURNING_TINT: Color = Color(1.5, 2.1, 0.6, 1.0)
const BURN_TICK: float = 0.25
const WIRED_TINT: Color = Color(0.95, 2.3, 4.6, 1.0)
# Half of the 1280x720 view minus a margin, so a Special is fully visible before it attacks.
const VIEW_HALF_EXTENTS: Vector2 = Vector2(600.0, 325.0)
const STALL_SPEED_RATIO: float = 0.3
const DETOUR_DURATION: float = 0.6
const REACTION_DURATION: float = 0.22
const REACTION_RECOIL: float = 7.0
const REFERENCE_BODY_RADIUS: float = 12.0
## Thrown into something solid faster than this, a body slams and lies stunned.
const SLAM_SPEED: float = 300.0
const SLAM_STUN: float = 0.8
## A shot this far off center (share of the body's radius) clips the body instead of hitting it square.
const CLIP_OFFSET: float = 0.5
const CLIP_DEFLECTION: float = deg_to_rad(55.0)
const TOPPLE_SPIN: float = 17.0
const BOWL_RANGE: float = 62.0
const BOWL_HALF_ANGLE: float = deg_to_rad(50.0)

static var _crowd_grid: Dictionary = {}
static var _crowd_grid_tick: int = -1

@export_group("Identity")
@export var archetype: StringName = &"swarmer"
@export var is_special: bool = false
@export var base_points: int = 10

@export_group("Baseline Stats (Floor 1)")
@export var base_hp: float = 28.0
@export var move_speed: float = 185.0
@export var spawn_grace_duration: float = 0.8

var max_hp: float = 28.0
var current_hp: float = 28.0
var is_dead: bool = false
## Raised by the Director on deeper floors.
var damage_multiplier: float = 1.0
var stun_timer: float = 0.0
var knocked_timer: float = 0.0
var wired_timer: float = 0.0
var overcharged_hit_timer: float = 0.0
var burn_timer: float = 0.0
var _burn_damage_per_second: float = 0.0
var _burn_tick_timer: float = 0.0
var spawn_grace_timer: float = 0.8
## Uniform scale of the visual. Subclasses animate this; hit reactions squash on top of it.
var body_scale: float = 1.0
## Direction of the latest directional hit, so a kill can break apart along it.
var last_hit_direction: Vector2 = Vector2.ZERO
var _body_visual: Node2D = null
var _reaction_timer: float = 0.0
var _reaction_strength: float = 0.0
var _reaction_direction: Vector2 = Vector2.RIGHT
var _knockback_velocity: Vector2 = Vector2.ZERO
var _body_radius: float = 12.0
var _spin: float = 0.0
var _separation: Vector2 = Vector2.ZERO
var _separation_timer: float = 0.0
var _steer_timer: float = 0.0
var _steer_waypoint: Vector2 = Vector2.ZERO
var _sees_target: bool = true
var _detour_timer: float = 0.0
# Kept small so a body touching cover first steps back onto the navmesh instead of cutting
# the corner. Bodies wider than the baked agent can never touch a corner point, so they get slack.
var _waypoint_reached: float = WAYPOINT_TOLERANCE


func _ready() -> void:
	add_to_group(GROUP_NAME)
	max_hp = base_hp
	current_hp = max_hp
	spawn_grace_timer = spawn_grace_duration
	_body_visual = get_node_or_null("Visual") as Node2D
	var collider := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collider != null and collider.shape is CircleShape2D:
		_body_radius = (collider.shape as CircleShape2D).radius
		_waypoint_reached += maxf(_body_radius - NAV_AGENT_RADIUS, 0.0)
	# Enemies push apart by steering instead of colliding: body-to-body contacts between
	# clumped Swarmers were half of the whole physics budget.
	collision_mask = SIGHT_MASK
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	# Spread refreshes across frames so a full horde never updates at once.
	var phase: float = randf()
	_steer_timer = phase * STEER_REFRESH
	_separation_timer = phase * SEPARATION_REFRESH


func _get_player() -> Player:
	return get_tree().get_first_node_in_group(&"player") as Player


func apply_floor_scaling(hp_multiplier: float) -> void:
	max_hp = base_hp * maxf(hp_multiplier, 1.0)
	current_hp = max_hp


func take_damage(amount: float, hit_direction: Vector2 = Vector2.ZERO, is_crit: bool = false) -> void:
	if is_dead or amount <= 0.0:
		return
	if hit_direction.length_squared() > 0.0001:
		last_hit_direction = hit_direction.normalized()
		react_to_hit(last_hit_direction, 0.8 if is_crit else 0.5)
	current_hp = maxf(current_hp - amount, 0.0)
	if current_hp <= 0.0:
		die()


## Damage multiplier for a directional hit: 0.0 = deflected by armor, >1.0 = weakpoint crit.
func get_hit_multiplier(_hit_direction: Vector2) -> float:
	return 1.0


func apply_knockback(impulse: Vector2) -> void:
	if is_dead:
		return
	_knockback_velocity = impulse
	knocked_timer = 0.6
	react_to_hit(impulse.normalized(), 1.0)


## Where a shot lands decides how the body moves: dead center drives it straight back, a clipped
## edge throws it aside. Returns the direction it is thrown in. Called before the damage.
func receive_shot(shot_direction: Vector2, hit_position: Vector2) -> Vector2:
	var side: float = clampf(shot_direction.cross(global_position - hit_position) / _body_radius, -1.0, 1.0)
	if absf(side) < CLIP_OFFSET:
		_on_shot(shot_direction, 0.0)
		return shot_direction
	var thrown: Vector2 = shot_direction.rotated(signf(side) * CLIP_DEFLECTION)
	_on_shot(thrown, signf(side))
	return thrown


## `side` is 0 for a square hit, otherwise the way the body spins.
func _on_shot(_direction: Vector2, _side: float) -> void:
	pass


## A shot stopped by armor.
func on_shot_deflected(_direction: Vector2) -> void:
	pass


## Knocks a light body off its feet: it slides, spins and can't bite until it gets up.
func topple(push: Vector2, duration: float, spin_side: float = 1.0) -> void:
	if is_dead or is_special:
		return
	stun_timer = maxf(stun_timer, duration)
	_knockback_velocity = push
	_spin = TOPPLE_SPIN * spin_side


## A body shot dead flies on and bowls over whoever runs right behind it.
func bowl_over_crowd(direction: Vector2, count: int) -> void:
	for other: EnemyBase in CombatUtils.get_nearest_enemies(get_tree(), global_position, BOWL_RANGE, 8, [self]):
		if count <= 0:
			return
		var offset: Vector2 = other.global_position - global_position
		if other.is_special or other.stun_timer > 0.0 or absf(direction.angle_to(offset)) > BOWL_HALF_ANGLE:
			continue
		other.topple(direction * 250.0, 0.45, 1.0 if direction.cross(offset) >= 0.0 else -1.0)
		count -= 1


func get_body_radius() -> float:
	return _body_radius


## Squashes the visual along the hit, then springs it back. Heavier bodies flinch less.
func react_to_hit(direction: Vector2, strength: float) -> void:
	_reaction_direction = direction
	_reaction_strength = strength * minf(REFERENCE_BODY_RADIUS / _body_radius, 1.0)
	_reaction_timer = REACTION_DURATION
	# Posed immediately: physics is frozen during hitstop, which is when this should be seen.
	_pose_visual()


func _pose_visual() -> void:
	if _body_visual == null:
		return
	if _reaction_timer <= 0.0:
		_body_visual.scale = Vector2.ONE * body_scale
		_body_visual.position = Vector2.ZERO
		return
	var t: float = 1.0 - _reaction_timer / REACTION_DURATION
	var squash: float = _reaction_strength * cos(t * PI * 1.5) * (1.0 - t)
	var along: float = 1.0 - 0.5 * squash
	var across: float = 1.0 + 0.45 * squash
	var facing_x: float = absf(_reaction_direction.dot(Vector2.from_angle(_body_visual.rotation)))
	_body_visual.scale = Vector2(lerpf(across, along, facing_x), lerpf(along, across, facing_x)) * body_scale
	_body_visual.position = _reaction_direction * REACTION_RECOIL * _reaction_strength * (1.0 - t)


## A hotter fire replaces a cooler one, never the other way around.
func apply_burn(duration: float, damage_per_second: float) -> void:
	if is_dead:
		return
	if burn_timer <= 0.0:
		_burn_damage_per_second = 0.0
		_burn_tick_timer = BURN_TICK
	burn_timer = maxf(burn_timer, duration)
	_burn_damage_per_second = maxf(_burn_damage_per_second, damage_per_second)


func _update_burn(delta: float) -> void:
	if burn_timer <= 0.0:
		return
	_burn_tick_timer -= delta
	if _burn_tick_timer <= 0.0:
		_burn_tick_timer += BURN_TICK
		JuiceManager.trigger_burn_tick(global_position)
		# Dealt before the timer runs down, so a death on the last tick still spreads the fire.
		take_damage(_burn_damage_per_second * BURN_TICK)
	burn_timer = maxf(burn_timer - delta, 0.0)


func apply_wire(duration: float) -> void:
	wired_timer = maxf(wired_timer, duration)


func can_deal_damage() -> bool:
	return not is_dead and spawn_grace_timer <= 0.0 and stun_timer <= 0.0 and knocked_timer <= 0.0


func die() -> void:
	if is_dead:
		return
	is_dead = true
	EventBus.enemy_died.emit(self, archetype, global_position, base_points)
	queue_free()

func _compute_move_velocity(_delta: float) -> Vector2:
	return Vector2.ZERO

func is_in_player_view(player_position: Vector2) -> bool:
	var offset: Vector2 = (global_position - player_position).abs()
	return offset.x <= VIEW_HALF_EXTENTS.x and offset.y <= VIEW_HALF_EXTENTS.y


func has_line_of_sight(target_position: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(global_position, target_position, SIGHT_MASK)
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## Direction to walk toward a target: straight when visible, along the navmesh when cover blocks it.
func _steer_toward(target_position: Vector2, delta: float) -> Vector2:
	_steer_timer -= delta
	if _steer_timer <= 0.0 or (not _sees_target and global_position.distance_to(_steer_waypoint) < _waypoint_reached):
		_steer_timer = STEER_REFRESH
		_sees_target = _detour_timer <= 0.0 and has_line_of_sight(target_position)
		if not _sees_target:
			_steer_waypoint = _next_path_point(target_position)
	return global_position.direction_to(target_position if _sees_target else _steer_waypoint)


func _next_path_point(target_position: Vector2) -> Vector2:
	var map: RID = get_world_2d().navigation_map
	# The map is empty until its first sync, right after a floor is built.
	if NavigationServer2D.map_get_iteration_id(map) == 0:
		return target_position
	var path: PackedVector2Array = NavigationServer2D.map_get_path(map, global_position, target_position, true)
	for point: Vector2 in path:
		if global_position.distance_to(point) >= _waypoint_reached:
			return point
	return target_position


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	_update_burn(delta)
	if is_dead:
		return
	spawn_grace_timer = maxf(spawn_grace_timer - delta, 0.0)
	stun_timer = maxf(stun_timer - delta, 0.0)
	knocked_timer = maxf(knocked_timer - delta, 0.0)
	wired_timer = maxf(wired_timer - delta, 0.0)
	overcharged_hit_timer = maxf(overcharged_hit_timer - delta, 0.0)
	modulate = _get_status_tint()
	_knockback_velocity = _knockback_velocity.move_toward(Vector2.ZERO, KNOCKBACK_DECEL * delta)
	var steer: Vector2 = Vector2.ZERO
	if stun_timer <= 0.0 and knocked_timer <= 0.0:
		steer = _compute_move_velocity(delta)
	_separation_timer -= delta
	if _separation_timer <= 0.0:
		_separation_timer += SEPARATION_REFRESH
		_separation = _compute_separation()
	if _reaction_timer > 0.0 or body_scale != 1.0:
		_reaction_timer = maxf(_reaction_timer - delta, 0.0)
		_pose_visual()
	if stun_timer <= 0.0:
		_spin = 0.0
	elif _spin != 0.0 and _body_visual != null:
		# Spins fast, then winds down as it is about to get up.
		_body_visual.rotation += _spin * minf(stun_timer * 2.5, 1.0) * delta
	velocity = steer + _separation + _knockback_velocity
	move_and_slide()
	if _knockback_velocity.length_squared() > SLAM_SPEED * SLAM_SPEED and _is_against_cover():
		_slam_into_wall()

	_detour_timer = maxf(_detour_timer - delta, 0.0)
	if steer.length() > 1.0 and get_real_velocity().length() < steer.length() * STALL_SPEED_RATIO and _is_against_cover():
		# Walking into a pillar: ignore the straight line for a moment and follow the navmesh.
		_detour_timer = DETOUR_DURATION
		_steer_timer = 0.0


func _slam_into_wall() -> void:
	stun_timer = maxf(stun_timer, SLAM_STUN)
	JuiceManager.trigger_wall_slam(global_position, _knockback_velocity.normalized())
	react_to_hit(_knockback_velocity.normalized(), 1.0)
	_knockback_velocity = Vector2.ZERO


func _get_status_tint() -> Color:
	if wired_timer > 0.0:
		return WIRED_TINT
	return BURNING_TINT if burn_timer > 0.0 else Color.WHITE


## Push away from overlapping neighbors, stronger the deeper the overlap.
func _compute_separation() -> Vector2:
	_refresh_crowd_grid(get_tree())
	var push := Vector2.ZERO
	var cell := Vector2i((global_position / CROWD_CELL).floor())
	for x: int in range(cell.x - 1, cell.x + 2):
		for y: int in range(cell.y - 1, cell.y + 2):
			for other: EnemyBase in _crowd_grid.get(Vector2i(x, y), []):
				if other == self:
					continue
				var offset: Vector2 = global_position - other.global_position
				var min_distance: float = _body_radius + other._body_radius
				var distance_sq: float = offset.length_squared()
				if distance_sq >= min_distance * min_distance:
					continue
				var distance: float = sqrt(distance_sq)
				# Two enemies on the exact same spot need some direction to split along.
				var away: Vector2 = offset / distance if distance > 0.01 else Vector2.from_angle(float(get_instance_id() % 64))
				push += away * (1.0 - distance / min_distance) * 2.0
	return push.limit_length(1.0) * SEPARATION_SPEED


## Sorts the horde into map cells once per tick, so each enemy only looks at its own neighborhood
## instead of at everyone.
static func _refresh_crowd_grid(tree: SceneTree) -> void:
	var tick: int = Engine.get_physics_frames()
	if tick == _crowd_grid_tick:
		return
	_crowd_grid_tick = tick
	_crowd_grid.clear()
	for node: Node in tree.get_nodes_in_group(GROUP_NAME):
		var enemy := node as EnemyBase
		if enemy.is_dead:
			continue
		var cell := Vector2i((enemy.global_position / CROWD_CELL).floor())
		if not _crowd_grid.has(cell):
			_crowd_grid[cell] = []
		_crowd_grid[cell].append(enemy)


func _is_against_cover() -> bool:
	for i: int in get_slide_collision_count():
		var body := get_slide_collision(i).get_collider() as CollisionObject2D
		if body != null and (body.collision_layer & SIGHT_MASK) != 0:
			return true
	return false
