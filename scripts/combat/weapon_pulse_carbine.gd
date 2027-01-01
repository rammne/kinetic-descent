class_name WeaponPulseCarbine
extends Node2D
## Pulse Carbine with Active Reload state machine, Overcharged rounds,
## and lightweight muzzle flash (Issue #06). The Reticle draws ammo and reload timing.

signal fired

enum ReloadState {
	READY,
	RELOADING,
	JAMMED,
}

const WEAPON_RNG_SALT: int = 0x5EED42
## Presses this early in a reload are leftovers, not attempts: a last tap of the trigger, or
## Reload pressed just as the magazine ran dry and the gun had already started by itself.
const EARLY_PRESS_GRACE: float = 0.3
## The same mistake at the other end: a late press must not throw away a fresh magazine.
const LATE_PRESS_GRACE: float = 0.15
## Hidden slack on both sides of the sweet spot, covering input and display delay.
const SWEET_SPOT_FORGIVENESS: float = 0.04
## Bolts grow 6% per drafted level, up to the tenth.
const SHOT_GROWTH: float = 0.06
const SHOT_GROWTH_LEVELS: int = 10
const MUZZLE_FLASH_DURATION: float = 0.045

const MUZZLE_FLASH_NORMAL_COLOR: Color = Color(0.86, 0.98, 1.0, 0.90)
const MUZZLE_FLASH_OVERCHARGED_COLOR: Color = Color(0.0, 0.960784, 1.0, 0.98)

@export_group("Pulse Carbine")
@export var damage: float = 18.0
@export var fire_rate: float = 8.5
@export var mag_size: int = 24
@export var reload_duration: float = 1.1
@export var sweet_spot_start: float = 0.42
@export var sweet_spot_end: float = 0.62
@export var jam_duration: float = 0.45
@export var overcharge_duration: float = 3.0
@export var overcharge_fire_rate_mult: float = 1.35
@export var overcharge_bonus_pierce: int = 1
## Extra overcharged damage per streak step, as a share of base damage.
@export var streak_damage_bonus: float = 0.15
@export var projectile_speed: float = 950.0
@export var base_spread_degrees: float = 2.5
@export var overcharged_spread_degrees: float = 1.0
@export var projectile_scene: PackedScene = preload("res://scenes/combat/projectile.tscn")

# Overclock modifiers, recomputed by OverclockController whenever the loadout changes (#15).
var fire_rate_mult: float = 1.0
var bonus_pierce: int = 0
var sweet_spot_scale: float = 1.0
## Each shot wears the color of the next owned Overclock, and grows with every level drafted.
var _shot_tints: Array[Color] = []
var _shot_size: float = 1.0
var _shot_count: int = 0

var _current_ammo: int = 24
var _reload_state: ReloadState = ReloadState.READY
var _reload_elapsed: float = 0.0
var _jam_timer: float = 0.0
var _active_reload_attempted: bool = false
var _overcharge_timer: float = 0.0
var _fire_cooldown: float = 0.0
var _reload_lockout: float = 0.0
var _muzzle_flash_timer: float = 0.0

var _firing: bool = false
var _aim_direction: Vector2 = Vector2.RIGHT
var _muzzle: Node2D = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _muzzle_flash: Polygon2D = null


func _ready() -> void:
	_current_ammo = mag_size
	_reseed_rng(RunState.run_seed)
	if not EventBus.run_started.is_connected(_on_run_started):
		EventBus.run_started.connect(_on_run_started)

	_setup_visuals()
	EventBus.ammo_changed.emit(_current_ammo, mag_size, false)


func _setup_visuals() -> void:
	_muzzle_flash = Polygon2D.new()
	_muzzle_flash.name = "MuzzleFlash"
	_muzzle_flash.visible = false
	_muzzle_flash.z_index = 15
	_muzzle_flash.top_level = true
	_muzzle_flash.polygon = PackedVector2Array([
		Vector2(-2, -3),
		Vector2(5, -12),
		Vector2(8, -4),
		Vector2(26, 0),
		Vector2(8, 3),
		Vector2(3, 9),
		Vector2(-2, 3),
	])
	_muzzle_flash.color = MUZZLE_FLASH_NORMAL_COLOR
	add_child(_muzzle_flash)


func _on_run_started(run_seed: int, _is_daily: bool) -> void:
	_reseed_rng(run_seed)
	_current_ammo = mag_size
	_reload_state = ReloadState.READY
	_reload_elapsed = 0.0
	_jam_timer = 0.0
	_active_reload_attempted = false
	_overcharge_timer = 0.0
	_fire_cooldown = 0.0
	_reload_lockout = 0.0
	EventBus.reload_progress_changed.emit(0.0, false, _get_sweet_spot_start_norm(), _get_sweet_spot_end_norm())
	EventBus.ammo_changed.emit(_current_ammo, mag_size, false)


func _reseed_rng(run_seed: int) -> void:
	_rng.seed = run_seed ^ WEAPON_RNG_SALT


func _physics_process(delta: float) -> void:
	if _fire_cooldown > 0.0:
		_fire_cooldown = maxf(_fire_cooldown - delta, 0.0)

	_reload_lockout = maxf(_reload_lockout - delta, 0.0)

	if _overcharge_timer > 0.0:
		_overcharge_timer = maxf(_overcharge_timer - delta, 0.0)
		if _overcharge_timer <= 0.0:
			EventBus.ammo_changed.emit(_current_ammo, mag_size, false)

	_update_reload_state(delta)

	if _firing and _reload_state == ReloadState.READY:
		try_fire()

	_update_visuals(delta)


func _update_reload_state(delta: float) -> void:
	if _reload_state == ReloadState.READY:
		return

	var ss_start_norm: float = _get_sweet_spot_start_norm()
	var ss_end_norm: float = _get_sweet_spot_end_norm()

	if _reload_state == ReloadState.JAMMED:
		if delta >= _jam_timer:
			var overflow: float = delta - _jam_timer
			_jam_timer = 0.0
			_reload_state = ReloadState.RELOADING
			if overflow > 0.0:
				_reload_elapsed += overflow
				if _reload_elapsed >= reload_duration:
					_complete_normal_reload()
					return
		else:
			_jam_timer = maxf(_jam_timer - delta, 0.0)
		EventBus.reload_progress_changed.emit(get_reload_progress(), true, ss_start_norm, ss_end_norm)
		return

	# ReloadState.RELOADING
	_reload_elapsed += delta
	if _reload_elapsed >= reload_duration:
		_complete_normal_reload()
		return

	EventBus.reload_progress_changed.emit(get_reload_progress(), true, ss_start_norm, ss_end_norm)


func _complete_normal_reload() -> void:
	_current_ammo = mag_size
	_reload_state = ReloadState.READY
	_reload_elapsed = 0.0
	_jam_timer = 0.0
	_active_reload_attempted = false
	_reload_lockout = LATE_PRESS_GRACE
	EventBus.active_reload_triggered.emit(&"normal")
	EventBus.reload_progress_changed.emit(1.0, false, _get_sweet_spot_start_norm(), _get_sweet_spot_end_norm())
	EventBus.ammo_changed.emit(_current_ammo, mag_size, is_overcharged())


func _start_reload() -> void:
	_reload_state = ReloadState.RELOADING
	_reload_elapsed = 0.0
	_jam_timer = 0.0
	_active_reload_attempted = false
	EventBus.reload_progress_changed.emit(0.0, true, _get_sweet_spot_start_norm(), _get_sweet_spot_end_norm())


func _update_visuals(delta: float) -> void:
	if _muzzle_flash != null and _muzzle_flash.visible:
		_muzzle_flash_timer = maxf(_muzzle_flash_timer - delta, 0.0)
		if _muzzle_flash_timer <= 0.0:
			_muzzle_flash.visible = false


func _trigger_muzzle_flash(spawn_pos: Vector2, shot_dir: Vector2) -> void:
	if _muzzle_flash == null:
		return
	_muzzle_flash.global_position = spawn_pos
	_muzzle_flash.global_rotation = shot_dir.angle()
	var overcharged: bool = is_overcharged()
	_muzzle_flash.color = MUZZLE_FLASH_OVERCHARGED_COLOR if overcharged else MUZZLE_FLASH_NORMAL_COLOR
	# Mirrored and resized every shot so rapid fire never looks like one repeated sprite.
	# Uses the global RNG: `_rng` drives seeded bullet spread and must not be disturbed.
	if not _shot_tints.is_empty() and not overcharged:
		_muzzle_flash.color = _shot_tints[_shot_count % _shot_tints.size()].lerp(Color.WHITE, 0.45)
	var size: float = randf_range(0.75, 1.15) * (1.3 if overcharged else 1.0) * _shot_size
	_muzzle_flash.scale = Vector2(size, size if randf() < 0.5 else -size)
	_muzzle_flash.modulate.a = 1.0
	_muzzle_flash.visible = true
	_muzzle_flash_timer = MUZZLE_FLASH_DURATION


func _get_sweet_spot_start_norm() -> float:
	return clampf(get_effective_sweet_spot().x / maxf(reload_duration, 0.001), 0.0, 1.0)


func _get_sweet_spot_end_norm() -> float:
	return clampf(get_effective_sweet_spot().y / maxf(reload_duration, 0.001), 0.0, 1.0)


func _get_spawn_parent() -> Node:
	if owner != null and owner.get_parent() != null:
		return owner.get_parent()
	if get_parent() != null and get_parent().get_parent() != null:
		return get_parent().get_parent()
	if is_inside_tree() and get_tree().current_scene != null:
		return get_tree().current_scene
	return get_parent()


func set_firing(firing: bool) -> void:
	_firing = firing


func set_aim_direction(dir: Vector2) -> void:
	if dir.length_squared() > 0.0001:
		_aim_direction = dir.normalized()


func set_muzzle(muzzle_node: Node2D) -> void:
	_muzzle = muzzle_node


func try_fire() -> bool:
	if _reload_state != ReloadState.READY:
		return false

	if _current_ammo <= 0:
		_start_reload()
		return false

	if _fire_cooldown > 0.0:
		return false

	if projectile_scene == null:
		return false

	var spawn_parent: Node = _get_spawn_parent()
	if spawn_parent == null:
		return false

	var proj_instance: Node = projectile_scene.instantiate()
	var proj := proj_instance as Projectile
	if proj == null:
		if proj_instance != null:
			proj_instance.queue_free()
		return false

	var base_dir: Vector2 = _aim_direction.normalized() if _aim_direction.length_squared() > 0.0001 else Vector2.RIGHT
	var spread_deg: float = get_effective_spread_degrees()
	var spread_rad: float = deg_to_rad(_rng.randf_range(-spread_deg, spread_deg))
	var shot_dir: Vector2 = base_dir.rotated(spread_rad).normalized()

	var spawn_pos: Vector2 = global_position
	if _muzzle != null and is_instance_valid(_muzzle):
		spawn_pos = _muzzle.global_position

	spawn_parent.add_child(proj)
	proj.global_position = spawn_pos
	proj.initialize(
		shot_dir,
		Projectile.OwnerFaction.PLAYER,
		projectile_speed,
		get_effective_damage(),
		get_effective_pierce(),
		is_overcharged()
	)

	if not _shot_tints.is_empty():
		proj.set_look(_shot_tints[_shot_count % _shot_tints.size()], _shot_size)
		_shot_count += 1
	_current_ammo -= 1
	_fire_cooldown = 1.0 / maxf(get_effective_fire_rate(), 0.001)
	_trigger_muzzle_flash(spawn_pos, shot_dir)
	fired.emit()
	EventBus.ammo_changed.emit(_current_ammo, mag_size, is_overcharged())

	if _current_ammo <= 0:
		_start_reload()

	return true


## The attack button doubles as the Active Reload button while a reload is running.
func request_attack_reload() -> void:
	if _reload_state == ReloadState.RELOADING:
		request_reload()


## Touch: a fresh press of Attack, so nobody has to reach for the Reload button.
## That press also means "keep shooting", so a mistimed one spends the chance but never jams.
func request_tap_reload() -> void:
	if not can_attempt_active_reload() or _reload_elapsed < EARLY_PRESS_GRACE:
		return
	if _is_in_sweet_spot():
		request_reload()
	else:
		_active_reload_attempted = true


func can_attempt_active_reload() -> bool:
	return _reload_state == ReloadState.RELOADING and not _active_reload_attempted


func get_reload_elapsed() -> float:
	return _reload_elapsed


func _is_in_sweet_spot() -> bool:
	var sweet_spot: Vector2 = get_effective_sweet_spot()
	return _reload_elapsed >= sweet_spot.x - SWEET_SPOT_FORGIVENESS and _reload_elapsed <= sweet_spot.y + SWEET_SPOT_FORGIVENESS


func request_reload() -> void:
	if _reload_state == ReloadState.READY:
		if _current_ammo < mag_size and _reload_lockout <= 0.0:
			_start_reload()
		return

	if _reload_elapsed < EARLY_PRESS_GRACE:
		return

	if _reload_state == ReloadState.RELOADING and not _active_reload_attempted:
		_active_reload_attempted = true
		var ss_start_norm: float = _get_sweet_spot_start_norm()
		var ss_end_norm: float = _get_sweet_spot_end_norm()
		if _is_in_sweet_spot():
			_current_ammo = mag_size
			_reload_state = ReloadState.READY
			_reload_elapsed = 0.0
			_jam_timer = 0.0
			_reload_lockout = LATE_PRESS_GRACE
			_overcharge_timer = overcharge_duration
			EventBus.active_reload_triggered.emit(&"hit")
			EventBus.reload_progress_changed.emit(1.0, false, ss_start_norm, ss_end_norm)
			EventBus.ammo_changed.emit(_current_ammo, mag_size, true)
		else:
			_reload_state = ReloadState.JAMMED
			_jam_timer = jam_duration
			EventBus.active_reload_triggered.emit(&"miss")
			EventBus.reload_progress_changed.emit(get_reload_progress(), true, ss_start_norm, ss_end_norm)


func is_reloading() -> bool:
	return _reload_state != ReloadState.READY


func is_jammed() -> bool:
	return _reload_state == ReloadState.JAMMED


func get_effective_damage() -> float:
	if not is_overcharged():
		return damage
	return damage * (1.0 + streak_damage_bonus * float(RunState.get_reload_streak_bonus()))


func is_overcharged() -> bool:
	return _overcharge_timer > 0.0


func get_ammo_ratio() -> float:
	return clampf(float(_current_ammo) / float(maxi(mag_size, 1)), 0.0, 1.0)


func get_current_ammo() -> int:
	return _current_ammo


func get_max_ammo() -> int:
	return mag_size


func get_effective_fire_rate() -> float:
	return fire_rate * fire_rate_mult * (overcharge_fire_rate_mult if is_overcharged() else 1.0)


func get_effective_spread_degrees() -> float:
	return overcharged_spread_degrees if is_overcharged() else base_spread_degrees


func get_effective_pierce() -> int:
	return bonus_pierce + (overcharge_bonus_pierce if is_overcharged() else 0)


## Sweet-spot (start, end) in seconds. Overclocks scale its width around a fixed center.
func get_effective_sweet_spot() -> Vector2:
	var center: float = (sweet_spot_start + sweet_spot_end) * 0.5
	var half_width: float = (sweet_spot_end - sweet_spot_start) * 0.5 * sweet_spot_scale
	return Vector2(center - half_width, center + half_width)


func set_overclock_modifiers(new_fire_rate_mult: float, new_bonus_pierce: int, new_sweet_spot_scale: float) -> void:
	fire_rate_mult = new_fire_rate_mult
	bonus_pierce = new_bonus_pierce
	sweet_spot_scale = new_sweet_spot_scale


func set_shot_look(tints: Array[Color], total_levels: int) -> void:
	_shot_tints = tints
	_shot_size = 1.0 + SHOT_GROWTH * float(mini(total_levels, SHOT_GROWTH_LEVELS))


func get_reload_progress() -> float:
	return clampf(_reload_elapsed / maxf(reload_duration, 0.001), 0.0, 1.0)


## Sweet-spot (start, end) as a share of the reload duration.
func get_sweet_spot_norm() -> Vector2:
	return Vector2(_get_sweet_spot_start_norm(), _get_sweet_spot_end_norm())


## Progress between physics ticks, so the timing marker glides on high refresh rate screens.
func get_smooth_reload_progress() -> float:
	if _reload_state != ReloadState.RELOADING:
		return get_reload_progress()
	var ahead: float = Engine.get_physics_interpolation_fraction() / float(Engine.physics_ticks_per_second)
	return clampf((_reload_elapsed + ahead) / maxf(reload_duration, 0.001), 0.0, 1.0)


func get_reload_state() -> int:
	return int(_reload_state)
