extends Node
## Centralized game-feel, lightweight geometric VFX, floor debris, and procedural SFX controller (Issue #09).
## Runs with PROCESS_MODE_ALWAYS so hitstop/pause never freezes recovery timers.

const HITSTOP_TIME_SCALE: float = 0.001
const IMPACT_SHADER: Shader = preload("res://shaders/impact_frame.gdshader")
const HIT_FLASH_SHADER: Shader = preload("res://shaders/hit_flash.gdshader")

const SFX_POOL_SIZE: int = 16
const SFX_BUS_NAME: StringName = &"SFX"
const SFX_DIR: String = "res://assets/audio/sfx/"
const SFX_MUFFLE_DURATION: float = 0.40
const SFX_MUFFLE_CUTOFF_HZ: float = 550.0
const SFX_OPEN_CUTOFF_HZ: float = 20500.0
const KILL_COMBO_SEMITONES: Array[int] = [0, 3, 5, 7, 10, 12, 15, 17, 19, 22, 24]
const SFX_MANIFEST: Dictionary = {
	&"ammo_low": ["ammo_low_01.wav", "ammo_low_02.wav"],
	&"reload_hit": ["reload_hit_01.wav", "reload_hit_02.wav"],
	&"reload_miss": ["reload_miss_01.wav", "reload_miss_02.wav"],
	&"reload_normal": ["reload_normal_01.wav", "reload_normal_02.wav"],
	&"kill_chime": ["kill_chime_01.wav", "kill_chime_02.wav", "kill_chime_03.wav"],
	&"special_kill": ["special_kill_01.wav", "special_kill_02.wav"],
	&"player_hit": ["player_hit_01.wav", "player_hit_02.wav"],
	&"bullet_hit": ["bullet_hit_01.wav", "bullet_hit_02.wav", "bullet_hit_03.wav"],
	&"explosion": ["explosion_01.wav", "explosion_02.wav", "explosion_03.wav"],
	&"cover_shatter": ["cover_shatter_01.wav", "cover_shatter_02.wav"],
	&"telegraph_pouncer": ["telegraph_pouncer_01.wav"],
	&"telegraph_spitter": ["telegraph_spitter_01.wav"],
	&"telegraph_bulwark": ["telegraph_bulwark_01.wav"],
	&"armor_deflect": ["armor_deflect_01.wav", "armor_deflect_02.wav"],
	&"chain_arc": ["chain_arc_01.wav", "chain_arc_02.wav"],
	&"portal_open": ["portal_open_01.wav"],
	&"shrapnel": ["shrapnel_01.wav", "shrapnel_02.wav"],
	&"fusion": ["fusion_01.wav"],
	&"split_shot": ["split_shot_01.wav", "split_shot_02.wav"],
	&"fire_jump": ["fire_jump_01.wav", "fire_jump_02.wav"],
	&"thunderclap": ["thunderclap_01.wav", "thunderclap_02.wav"],
	&"starburst": ["starburst_01.wav"],
	&"ball_launch": ["ball_launch_01.wav"],
	&"ball_hit": ["ball_hit_01.wav", "ball_hit_02.wav"],
	&"volatile_blast": ["volatile_blast_01.wav", "volatile_blast_02.wav"],
	&"wire_zap": ["wire_zap_01.wav", "wire_zap_02.wav"],
	&"overclock_install": ["overclock_install_01.wav"],
	&"chain_tier": ["chain_tier_01.wav"],
}
const BULLET_HIT_SFX_COOLDOWN_USEC: int = 28000
const KILL_COMBO_WINDOW_USEC: int = 1200000
const MAX_KILL_COMBO: int = 12
## Links this close together count as one chain and climb in pitch.
const CHAIN_WINDOW_USEC: int = 450000
const CHAIN_MAX_STEPS: int = 14
const CHAIN_SFX_GAP_USEC: int = 22000

const MAX_RINGS: int = 16
const MAX_SHARDS: int = 200
const MAX_FLASH_MATERIALS: int = 16
const MAX_BURSTS: int = 32
const MAX_DEBRIS_TRIANGLES: int = 720
## Outlines of the props that break apart. They match the canister and cover scenes.
const HAZARD_SHAPE: Array[Vector2] = [Vector2(0, -26), Vector2(26, 0), Vector2(0, 26), Vector2(-26, 0)]
const COVER_SHAPE: Array[Vector2] = [Vector2(-26, -26), Vector2(26, -26), Vector2(26, 26), Vector2(-26, 26)]

const INK: Color = Color(0.02, 0.027, 0.043, 1.0)
const IMPACT_POSE_USEC: int = 33000
## Keeps full-screen frames under three per second, the usual photosensitivity limit.
const IMPACT_MIN_INTERVAL_USEC: int = 400000
const LOW_AMMO_ROUNDS: int = 6
const BURST_LIFE: float = 0.1

const TELEGRAPH_START_RADIUS: float = 54.0
const TELEGRAPH_END_RADIUS: float = 18.0

const GLOW_INTENSITY_RANGE: Vector2 = Vector2(0.3, 0.6)
const GLOW_BLEND_RATE: float = 4.0

const MAX_ARCS: int = 24
const ARC_LIFE: float = 0.2
## Above this many live arcs, new ones stop growing side branches.
const ARC_FORK_LIMIT: int = 12
const ARC_SEGMENT_LENGTH: float = 22.0
const COLOR_ARC: Color = Color(0.45, 0.85, 1.0)
const COLOR_SHRAPNEL: Color = Color(1.0, 0.92, 0.8)
const COLOR_FUSION: Color = Color(1.0, 0.86, 0.3)
## Yellow, because orange would vanish against the orange Swarmers.
const COLOR_FIRE: Color = Color(1.0, 0.8, 0.16)

const COLOR_EMBER: Color = Color(1.0, 0.3, 0.06)
const COLOR_SMOKE: Color = Color(0.13, 0.14, 0.18)

## Everything else drops in volume for a moment under the biggest hits, so they feel huge.
## Done with bus volume because browsers ignore bus effects.
const IMPACT_BUS_NAME: StringName = &"SFXImpact"
const DUCK_RECOVERY_DB: float = 26.0
## Keeps the arena from darkening over and over during long chains.
const DIM_MIN_INTERVAL_USEC: int = 700000

const SHAKE_DECAY_RATE: float = 16.0
const SHAKE_MAX_OFFSET: float = 28.0
const DEFAULT_FLASH_COLOR: Color = Color(1.0, 1.0, 1.0, 1.0)
const COLOR_CYAN: Color = Color(0.0, 0.960784, 1.0, 1.0)
const COLOR_WHITE: Color = Color(1.0, 1.0, 1.0, 1.0)
const COLOR_ORANGE: Color = Color(1.0, 0.419608, 0.207843, 1.0)
const COLOR_CRIMSON: Color = Color(1.0, 0.117647, 0.337255, 1.0)
const COLOR_ACID: Color = Color(0.486275, 0.988235, 0.0, 1.0)
const COLOR_VIOLET: Color = Color(0.541176, 0.168627, 0.886275, 1.0)
const COLOR_AMBER: Color = Color(1.0, 0.65, 0.12, 1.0)
const COLOR_SLATE: Color = Color(0.32, 0.39, 0.52, 1.0)

# --- Camera State ---
var _active_camera: Camera2D = null
var _last_shake_camera: Camera2D = null
var _shake_intensity: float = 0.0
var _shake_kick: Vector2 = Vector2.ZERO
var _shake_active: bool = false
var _shake_time: float = 0.0

var _zoom_camera: Camera2D = null
var _camera_base_zoom: Vector2 = Vector2.ONE
var _zoom_peak_mult: float = 1.0
var _zoom_duration: float = 0.14
var _zoom_elapsed: float = 0.0
var _zoom_active: bool = false

# --- Wall-clock Hitstop & Impact Frame ---
var _hitstop_active: bool = false
var _hitstop_end_usec: int = 0
var _slow_motion_scale: float = 1.0
var _slow_motion_end_usec: int = 0
var _last_process_usec: int = 0

var _impact_poses: int = 0
var _impact_start_usec: int = 0
var _impact_last_usec: int = -IMPACT_MIN_INTERVAL_USEC

# --- Screen Overlays ---
var _overlay_layer: CanvasLayer = null
var _impact_rect: ColorRect = null
var _impact_material: ShaderMaterial = null
var _flash_rect: ColorRect = null
var _flash_color: Color = Color(0.0, 0.96, 1.0, 0.0)
var _flash_elapsed: float = 0.0
var _flash_duration: float = 0.0
var _flash_active: bool = false

var _edge_frame: EdgeFrame = null

# --- Overdrive Escalation ---
var _environment: Environment = null
var _overdrive_tier: int = 1
var _glow_level: float = 0.0

# --- Overclock chains ---
var _chain_steps: int = 0
var _chain_last_usec: int = 0
var _chain_sfx_usec: Dictionary = {}

# --- Hit Flash Pool ---
var _flash_material_pool: Array[ShaderMaterial] = []
var _active_flashes: Dictionary = {}

# --- Geometric VFX & Debris Drawers ---
var _debris_drawer: Node2D = null
var _vfx_drawer: Node2D = null
var _rings: Array[Dictionary] = []
var _shards: Array[Dictionary] = []
var _telegraphs: Array[Dictionary] = []
var _arcs: Array[Dictionary] = []
# Darkens the floor under the fighters, so a big effect is the brightest thing on screen.
var _dim_drawer: Node2D = null
var _dim_strength: float = 0.0
var _dim_hold: float = 0.0
var _dim_last_usec: int = -DIM_MIN_INTERVAL_USEC
var _bursts: Array[Dictionary] = []
# Settled enemy fragments, stored as flat triangles so the whole floor is one draw call.
var _debris_points: PackedVector2Array = PackedVector2Array()
var _debris_colors: PackedColorArray = PackedColorArray()
var _debris_write_idx: int = 0
# Triangles queued during one draw pass, flushed as a single batch.
var _batch_points: PackedVector2Array = PackedVector2Array()
var _batch_colors: PackedColorArray = PackedColorArray()
var _saw_shape: PackedVector2Array = PackedVector2Array()
var _sequence: PackedInt32Array = PackedInt32Array()
var _vfx_rng: RandomNumberGenerator = RandomNumberGenerator.new()

# --- SFX Asset Bank & Bus Mastering ---
var _sfx_bank: Dictionary = {}
var _sfx_last_variant: Dictionary = {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_pool_idx: int = 0
var _sfx_bus_idx: int = -1
var _impact_bus_idx: int = -1
var _duck_db: float = 0.0
var _muffle_effect: AudioEffectLowPassFilter = null
var _muffle_effect_idx: int = -1
var _muffle_elapsed: float = 0.0
var _muffle_active: bool = false
var _last_bullet_hit_sfx_usec: int = 0
var _last_kill_usec: int = 0
var _kill_combo: int = 0
var _last_ammo: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_vfx_rng.seed = 9001337
	_last_process_usec = Time.get_ticks_usec()
	_setup_overlay()
	_setup_vfx_drawers()
	_setup_flash_pool()
	_setup_sfx()
	_connect_events()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	_reset_audio_muffle()
	_restore_all_flashes()
	_restore_camera_state()
	_disconnect_events()


func _process(delta: float) -> void:
	var now_usec: int = Time.get_ticks_usec()
	var real_delta: float = clampf(float(now_usec - _last_process_usec) / 1000000.0, 0.0, 0.1)
	_last_process_usec = now_usec

	_update_hitstop(now_usec)
	_update_impact_frame(now_usec)
	_update_screen_flash(real_delta)
	_edge_frame.advance(real_delta)
	_update_audio_muffle(real_delta)
	_update_duck(real_delta)
	_update_dim(real_delta)
	_update_overdrive_escalation(real_delta)
	_update_hit_flashes(now_usec)
	_update_camera_fx(real_delta)
	_update_vfx(delta)


# ==============================================================================
# Public API
# ==============================================================================

func register_camera(camera: Camera2D) -> void:
	if not is_instance_valid(_active_camera) or _active_camera != camera:
		_restore_camera_state()
		_active_camera = camera if is_instance_valid(camera) else null
		if _active_camera != null:
			_camera_base_zoom = _active_camera.zoom


## The zoom that punches start from and return to.
func set_base_zoom(zoom: Vector2) -> void:
	_camera_base_zoom = zoom
	var cam: Camera2D = _resolve_camera()
	if cam != null and not _zoom_active:
		cam.zoom = zoom


## Gives JuiceManager the scene's glow settings so bloom can follow the Overdrive tier.
func register_environment(environment: Environment) -> void:
	_environment = environment
	_apply_glow()


## Called when the game scene closes, so no debris or Overdrive pulse leak into the menu.
func reset_scene_effects() -> void:
	_overdrive_tier = 1
	_environment = null
	_edge_frame.clear()
	_clear_world_fx()
	_restore_all_flashes()


func trigger_armor_deflect(hit_position: Vector2, hit_direction: Vector2) -> void:
	_spawn_spark_burst(hit_position, -hit_direction, 7, 220.0, 420.0, 0.16, COLOR_AMBER, 1.0, 9.0)
	play_sfx(&"armor_deflect", _vfx_rng.randf_range(0.94, 1.08), -6.0)


func trigger_hitstop(duration_ms: float) -> void:
	if duration_ms <= 0.0:
		return
	var now_usec: int = Time.get_ticks_usec()
	var end_usec: int = now_usec + int(duration_ms * 1000.0)
	if not _hitstop_active or end_usec > _hitstop_end_usec:
		_hitstop_end_usec = end_usec
	if not _hitstop_active:
		_hitstop_active = true
		Engine.time_scale = HITSTOP_TIME_SCALE


## Slows the game for a real-time duration. Hitstop takes priority and resumes into it.
func trigger_slow_motion(time_scale: float, duration_ms: float) -> void:
	_slow_motion_scale = clampf(time_scale, 0.05, 1.0)
	_slow_motion_end_usec = Time.get_ticks_usec() + int(duration_ms * 1000.0)
	if not _hitstop_active:
		Engine.time_scale = _slow_motion_scale


func trigger_screen_shake(intensity_px: float, direction: Vector2 = Vector2.ZERO) -> void:
	if intensity_px <= 0.0:
		return
	_shake_intensity = minf(maxf(_shake_intensity, intensity_px), SHAKE_MAX_OFFSET)
	if direction.length_squared() > 0.0001:
		var kick: Vector2 = direction.normalized() * intensity_px
		_shake_kick = (_shake_kick * 0.35 + kick).limit_length(SHAKE_MAX_OFFSET)
	_shake_active = true


## Freezes the picture into held two-tone poses with speed lines converging on `focus`.
## Poses alternate light and dark backgrounds, starting with light when `start_light` is set.
func trigger_impact_frame(focus: Vector2, poses: int = 2, paper: Color = COLOR_WHITE, start_light: bool = true) -> void:
	if poses <= 0 or _impact_rect == null or not GameSettings.screen_flashes_enabled:
		return
	var now_usec: int = Time.get_ticks_usec()
	if now_usec - _impact_last_usec < IMPACT_MIN_INTERVAL_USEC:
		return
	_impact_last_usec = now_usec
	_impact_start_usec = now_usec
	_impact_poses = poses
	var viewport: Viewport = get_viewport()
	var view_size: Vector2 = viewport.get_visible_rect().size
	_impact_material.set_shader_parameter(&"focus", viewport.get_canvas_transform() * focus / view_size)
	_impact_material.set_shader_parameter(&"aspect", view_size.x / maxf(view_size.y, 1.0))
	_impact_material.set_shader_parameter(&"paper", paper)
	_impact_material.set_shader_parameter(&"ink", INK)
	_impact_rect.set_meta(&"start_light", start_light)
	_set_impact_pose(0)
	_impact_rect.visible = true


func _set_impact_pose(pose: int) -> void:
	var starts_light: bool = _impact_rect.get_meta(&"start_light", true)
	_impact_material.set_shader_parameter(&"inverted", (pose % 2 == 0) == starts_light)
	_impact_material.set_shader_parameter(&"line_seed", float(pose) + float(_impact_start_usec % 997))


func trigger_hit_flash(target: Node, duration: float = 0.05) -> void:
	if target == null or not is_instance_valid(target) or duration <= 0.0:
		return
	var visual: CanvasItem = _find_flash_target(target)
	if visual == null:
		return

	var id: int = visual.get_instance_id()
	var now_usec: int = Time.get_ticks_usec()
	var dur_usec: int = int(duration * 1000000.0)

	if _active_flashes.has(id):
		var existing: Dictionary = _active_flashes[id]
		existing["end_usec"] = maxi(int(existing["end_usec"]), now_usec + dur_usec)
		existing["duration_usec"] = maxi(int(existing["duration_usec"]), dur_usec)
		var existing_mat: ShaderMaterial = existing["material"] as ShaderMaterial
		if existing_mat != null:
			existing_mat.set_shader_parameter(&"flash_amount", 1.0)
		return

	var mat: ShaderMaterial = _acquire_flash_material()
	if mat == null:
		return
	mat.set_shader_parameter(&"flash_color", DEFAULT_FLASH_COLOR)
	mat.set_shader_parameter(&"flash_amount", 1.0)
	var orig_mat: Material = visual.material
	visual.material = mat
	_active_flashes[id] = {
		"node": visual,
		"orig_material": orig_mat,
		"material": mat,
		"end_usec": now_usec + dur_usec,
		"duration_usec": dur_usec,
	}


func trigger_screen_flash(color: Color, duration: float = 0.12) -> void:
	if _flash_rect == null or duration <= 0.0 or color.a <= 0.0 or not GameSettings.screen_flashes_enabled:
		return
	_flash_color = color
	_flash_duration = duration
	_flash_elapsed = 0.0
	_flash_active = true
	_flash_rect.color = color
	_flash_rect.visible = true


## Red teeth on the screen edge facing the attacker.
func trigger_damage_edges(source_direction: Vector2, duration: float = 0.3) -> void:
	_edge_frame.show_damage(source_direction, duration)


func trigger_zoom_punch(peak_zoom: float = 1.06, duration: float = 0.14) -> void:
	var cam: Camera2D = _resolve_camera()
	if cam == null or duration <= 0.0 or peak_zoom <= 1.0:
		return
	if not _zoom_active or _zoom_camera != cam:
		if is_instance_valid(_zoom_camera) and _zoom_camera != cam:
			_zoom_camera.zoom = _camera_base_zoom
		_zoom_camera = cam
		_camera_base_zoom = cam.zoom
	_zoom_peak_mult = maxf(_zoom_peak_mult, peak_zoom) if _zoom_active else peak_zoom
	_zoom_duration = maxf(duration, 0.02)
	_zoom_elapsed = 0.0
	_zoom_active = true


func trigger_bullet_hit(hit_position: Vector2, hit_direction: Vector2, target: Node = null) -> void:
	trigger_screen_shake(1.0, hit_direction)
	if target != null:
		trigger_hit_flash(target, 0.05)
		_spawn_burst(hit_position, hit_direction, 11.0, COLOR_WHITE)
	_spawn_spark_burst(hit_position, -hit_direction, 3, 190.0, 330.0, 0.13, COLOR_WHITE, 0.7, 9.0)
	var now_usec: int = Time.get_ticks_usec()
	if now_usec - _last_bullet_hit_sfx_usec >= BULLET_HIT_SFX_COOLDOWN_USEC:
		_last_bullet_hit_sfx_usec = now_usec
		if OverclockFusion.get_owned(&"kinetic_overclock") != null:
			# The fastest gun also lands the heaviest: a lower, louder knock with a red spray.
			_spawn_spark_burst(hit_position, hit_direction, 3, 320.0, 620.0, 0.16, COLOR_CRIMSON, 0.5, 20.0)
			play_sfx(&"bullet_hit", _vfx_rng.randf_range(0.74, 0.84), -2.5)
		else:
			play_sfx(&"bullet_hit", _vfx_rng.randf_range(0.94, 1.08), -5.0)


## A shot ending on a wall, cover or the player.
func trigger_projectile_splash(pos: Vector2, direction: Vector2, color: Color) -> void:
	_spawn_spark_burst(pos, -direction, 4, 130.0, 260.0, 0.14, color, 0.8, 8.0)


## Cartoon explosion: a fat two-tone star, flying smoke and a hard ring at its real reach.
func trigger_blast(pos: Vector2, radius: float, color: Color) -> void:
	trigger_screen_shake(6.0)
	_spawn_burst(pos, Vector2.ZERO, radius * 0.72, color, 0.15)
	_spawn_burst(pos, Vector2.ZERO, radius * 0.4, COLOR_WHITE, 0.12)
	_spawn_ring(pos, radius * 0.4, radius, 0.2, color, 7.0)
	_spawn_triangle_shards(pos, 6, 180.0, 400.0, 0.3, color, 11.0)
	_spawn_triangle_shards(pos, 5, 90.0, 230.0, 0.5, COLOR_SMOKE, 17.0)
	_play_chain_sfx(&"volatile_blast", -5.0)


## The reload shockwave. The wave itself always shows its reach; the weight comes from
## how many enemies it throws back.
func trigger_reload_shockwave(pos: Vector2, radius: float, targets: Array[EnemyBase]) -> void:
	var bonus: float = float(RunState.get_reload_streak_bonus())
	_spawn_ring(pos, 16.0, radius, 0.2, COLOR_WHITE, 9.0 + 2.0 * bonus)
	_spawn_ring(pos, 10.0, radius * 0.8, 0.26, COLOR_CYAN, 4.0 + 1.5 * bonus)
	if RunState.reload_streak == RunState.RELOAD_STREAK_MAX:
		# Reaching the cap is the one reload that earns an impact frame.
		trigger_impact_frame(pos, 2)
	if targets.is_empty():
		return
	var weight: float = clampf(float(targets.size()) / 6.0, 0.2, 1.0)
	trigger_hitstop(lerpf(25.0, 50.0, weight))
	trigger_screen_shake(lerpf(4.0, 9.0, weight))
	for enemy: EnemyBase in targets:
		var push: Vector2 = pos.direction_to(enemy.global_position)
		trigger_hit_flash(enemy, 0.1)
		_spawn_burst(enemy.global_position - push * enemy.get_body_radius() * 1.2, push, 14.0, COLOR_WHITE)
	play_sfx(&"explosion", 0.8, lerpf(-9.0, -4.0, weight))


## An armor segment bursting: the reload wave in crimson, with the plating flying off the ship.
func trigger_armor_shockwave(pos: Vector2, radius: float, targets: Array[EnemyBase]) -> void:
	_spawn_ring(pos, 16.0, radius, 0.24, COLOR_WHITE, 13.0)
	_spawn_ring(pos, 10.0, radius * 0.82, 0.3, COLOR_CRIMSON, 9.0)
	_spawn_triangle_shards(pos, 9, 340.0, 620.0, 0.4, COLOR_WHITE, 12.0)
	trigger_impact_frame(pos, 2, COLOR_CRIMSON.lerp(COLOR_WHITE, 0.3))
	trigger_hitstop(80.0)
	trigger_zoom_punch(1.07, 0.2)
	for enemy: EnemyBase in targets:
		trigger_hit_flash(enemy, 0.1)
	play_sfx(&"cover_shatter", 1.25, 0.0)
	play_sfx(&"explosion", 0.7, -2.0)


func trigger_wall_slam(pos: Vector2, direction: Vector2) -> void:
	_spawn_burst(pos + direction * 10.0, -direction, 20.0, COLOR_WHITE)
	_spawn_spark_burst(pos, -direction, 4, 160.0, 320.0, 0.18, COLOR_SLATE.lightened(0.3), 1.1, 10.0)
	trigger_screen_shake(3.0, direction)
	_play_chain_sfx(&"bullet_hit", -3.0)


func trigger_plate_break(plate: Polygon2D, facing: Vector2) -> void:
	var pos: Vector2 = plate.global_position
	_shatter_shape(Geometry2D.convex_hull(plate.polygon).slice(1), Transform2D(plate.global_rotation, pos), facing, plate.color, 1, 1.5)
	_spawn_burst(pos + facing * 20.0, facing, 52.0, COLOR_WHITE, 0.13)
	_spawn_ring(pos, 20.0, 90.0, 0.22, COLOR_VIOLET, 8.0)
	trigger_hitstop(45.0)
	trigger_screen_shake(8.0)
	play_sfx(&"cover_shatter", 0.85, 0.5)
	play_sfx(&"armor_deflect", 0.6, 0.0)


func _on_horde_routed(pos: Vector2) -> void:
	_spawn_ring(pos, 30.0, HordeMorale.ROUT_RADIUS, 0.35, COLOR_ORANGE, 5.0)


func _on_trick_shot(kind: StringName, pos: Vector2) -> void:
	if kind == &"swat":
		_spawn_burst(pos, Vector2.ZERO, 40.0, COLOR_WHITE, 0.12)
		trigger_hitstop(45.0)
		trigger_screen_shake(6.0)
		play_sfx(&"bullet_hit", 0.55, 1.5)
	elif kind == &"midair_kill":
		trigger_slow_motion(0.35, 160.0)
		trigger_zoom_punch(1.06, 0.18)


## A white star snaps open with one long point per shot.
func trigger_starburst(pos: Vector2, aim: Vector2, count: int, color: Color) -> void:
	trigger_dim(0.5, 0.14)
	_spawn_burst(pos, aim, 92.0, color, 0.15)
	_spawn_burst(pos, aim, 58.0, COLOR_WHITE, 0.12)
	_spawn_ring(pos, 20.0, 260.0, 0.24, color, 11.0)
	for i: int in count:
		_spawn_spark_burst(pos, aim.rotated(TAU * float(i) / float(count)), 1, 900.0, 1300.0, 0.2, COLOR_WHITE, 0.02, 52.0)
	trigger_hitstop(35.0)
	trigger_screen_shake(9.0)
	trigger_zoom_punch(1.05, 0.18)
	_duck(-7.0)
	play_impact_sfx(&"starburst", _vfx_rng.randf_range(0.97, 1.04), -1.0)


func trigger_ball_launched(pos: Vector2, direction: Vector2, color: Color) -> void:
	_spawn_burst(pos, direction, 84.0, color, 0.16)
	_spawn_burst(pos, direction, 48.0, COLOR_WHITE, 0.12)
	_spawn_ring(pos, 18.0, 170.0, 0.26, color, 11.0)
	_spawn_triangle_shards(pos, 9, 260.0, 560.0, 0.36, color, 12.0)
	trigger_hitstop(40.0)
	trigger_screen_shake(10.0, direction)
	trigger_zoom_punch(1.05, 0.2)
	_duck(-8.0)
	play_impact_sfx(&"ball_launch", _vfx_rng.randf_range(0.96, 1.04), 0.0)


func trigger_ball_hit(pos: Vector2, direction: Vector2, color: Color) -> void:
	_spawn_burst(pos, direction, 38.0, color, 0.13)
	_spawn_burst(pos, direction, 22.0, COLOR_WHITE)
	_spawn_spark_burst(pos, direction, 4, 420.0, 820.0, 0.18, COLOR_WHITE, 0.6, 26.0)
	trigger_screen_shake(4.0, direction)
	_play_chain_sfx(&"ball_hit", -4.0)


func trigger_ball_bounced(pos: Vector2, normal: Vector2, color: Color) -> void:
	_spawn_burst(pos, normal, 46.0, COLOR_WHITE, 0.13)
	_spawn_spark_burst(pos, normal, 8, 300.0, 720.0, 0.24, color, 1.1, 26.0)
	trigger_screen_shake(7.0, normal)
	play_sfx(&"ball_hit", 0.62, -2.0)


func trigger_ball_broke(pos: Vector2, radius: float, color: Color) -> void:
	_spawn_burst(pos, Vector2.ZERO, radius * 1.8, color, 0.14)
	_spawn_triangle_shards(pos, 8, 200.0, 480.0, 0.4, COLOR_WHITE, 11.0)
	play_sfx(&"ball_hit", 0.8, -5.0)


func trigger_shrapnel(pos: Vector2, direction: Vector2, reach: float, half_cone: float, is_buzzsaw: bool) -> void:
	# Shards slow down as they fly; this launch speed stops them right at the edge of the reach.
	var speed: float = reach * 7.5
	_spawn_burst(pos, direction, 30.0, COLOR_SHRAPNEL, 0.12)
	_spawn_spark_burst(pos, direction, 6, speed * 0.6, speed, 0.2, COLOR_SHRAPNEL, half_cone, 24.0)
	_spawn_triangle_shards(pos, 3, 160.0, 380.0, 0.32, COLOR_ORANGE, 11.0)
	if is_buzzsaw:
		for side: float in [-0.5, 0.5]:
			_spawn_saw(pos, direction.rotated(side * minf(half_cone, 1.2)) * reach * 5.0)
	trigger_screen_shake(3.0, direction)
	_play_chain_sfx(&"shrapnel", -6.0)


func trigger_shrapnel_hit(from: Vector2, to: Vector2) -> void:
	_spawn_arc(from, to, 0.0, COLOR_SHRAPNEL, 0.9)
	_spawn_burst(to, from.direction_to(to), 18.0, COLOR_WHITE)


## The ship takes a new part or a better one. Parts fly in, lock, and the Overclock shows its power.
func _on_overclock_installed(overclock: Resource, pos: Vector2) -> void:
	var mod := overclock as OverclockResource
	var color: Color = mod.accent_color
	var is_maxed: bool = mod.level == OverclockResource.MAX_LEVEL
	trigger_slow_motion(0.3, 260.0 + 60.0 * float(mod.level))
	trigger_dim(0.72, 0.32, true)
	trigger_zoom_punch(1.05 + 0.02 * float(mod.level), 0.36)
	trigger_screen_shake(5.0 + 2.0 * float(mod.level))
	_spawn_burst(pos, Vector2.ZERO, 60.0 + 18.0 * float(mod.level), color, 0.14)
	_spawn_burst(pos, Vector2.ZERO, 36.0, COLOR_WHITE, 0.1)
	_spawn_ring(pos, 20.0, 230.0 + 80.0 * float(mod.level), 0.36, color, 12.0)
	_spawn_triangle_shards(pos, 12, 300.0, 680.0, 0.42, color, 12.0)
	_play_signature(mod.id, pos, color, 5 + 2 * mod.level)
	if is_maxed:
		trigger_impact_frame(pos, 2, color.lerp(COLOR_WHITE, 0.3))
		_spawn_ring(pos, 20.0, 560.0, 0.5, COLOR_WHITE, 9.0)
	_duck(-9.0)
	play_impact_sfx(&"overclock_install", 1.0 + 0.1 * float(mod.level - 1), 0.0)


## A harmless display of what was just installed, thrown outward from the ship.
func _play_signature(id: StringName, pos: Vector2, color: Color, count: int) -> void:
	var turn: float = _vfx_rng.randf() * TAU
	for i: int in count:
		var dir: Vector2 = Vector2.from_angle(turn + TAU * float(i) / float(count))
		var tip: Vector2 = pos + dir * _vfx_rng.randf_range(130.0, 210.0)
		match id:
			&"chain_arc", &"live_wire", &"thunderclap":
				_spawn_arc(pos, tip, 16.0, color, 1.5)
				_spawn_burst(tip, dir, 18.0, COLOR_WHITE)
			&"wildfire":
				_spawn_flames(pos + dir * 74.0, 4, 20.0)
			&"starburst":
				_spawn_spark_burst(pos, dir, 2, 900.0, 1300.0, 0.28, COLOR_WHITE, 0.03, 60.0)
			&"volatile_shells":
				_spawn_burst(pos + dir * 104.0, dir, 42.0, color, 0.16)
			&"shrapnel_burst":
				_spawn_saw(pos, dir * 760.0)
			&"wrecking_ball":
				_spawn_burst(tip, dir, 40.0, color, 0.16)
				_spawn_triangle_shards(tip, 2, 200.0, 420.0, 0.3, COLOR_WHITE, 11.0)
			_:
				_spawn_spark_burst(pos, dir, 3, 500.0, 1000.0, 0.3, color, 0.1, 44.0)


func _on_overclock_fused(fusion: Dictionary, pos: Vector2) -> void:
	var colors: Array[Color] = []
	for part: StringName in fusion["parts"]:
		var mod: OverclockResource = OverclockFusion.get_owned(part)
		colors.append(mod.accent_color if mod != null else COLOR_FUSION)
	trigger_slow_motion(0.18, 620.0)
	trigger_dim(0.85, 0.6, true)
	trigger_impact_frame(pos, 3, COLOR_FUSION)
	trigger_zoom_punch(1.14, 0.55)
	trigger_screen_shake(16.0)
	_spawn_burst(pos, Vector2.ZERO, 128.0, COLOR_FUSION, 0.2)
	_spawn_burst(pos, Vector2.ZERO, 66.0, COLOR_WHITE, 0.14)
	_spawn_ring(pos, 20.0, 380.0, 0.4, colors[0], 14.0)
	_spawn_ring(pos, 20.0, 520.0, 0.52, colors[1], 14.0)
	_spawn_ring(pos, 20.0, 680.0, 0.64, COLOR_FUSION, 10.0)
	for i: int in 2:
		_play_signature(fusion["parts"][i], pos, colors[i], 8)
		_spawn_triangle_shards(pos, 12, 360.0, 820.0, 0.5, colors[i], 14.0)
	_duck(-14.0)
	play_impact_sfx(&"fusion", 1.0, 1.0)


## A long chain just crossed a tier, from 1 to 3.
func trigger_chain_tier(pos: Vector2, tier: int, color: Color) -> void:
	_spawn_ring(pos, 24.0, 200.0 + 110.0 * float(tier), 0.34, color, 9.0 + 2.0 * float(tier))
	trigger_zoom_punch(1.03 + 0.02 * float(tier), 0.22)
	trigger_screen_shake(5.0 + 3.0 * float(tier))
	if tier >= 2:
		trigger_dim(0.55, 0.2)
		trigger_slow_motion(0.45, 130.0 * float(tier - 1))
	if tier >= 3:
		trigger_impact_frame(pos, 2, color)
	_duck(-5.0 - 2.0 * float(tier))
	play_impact_sfx(&"chain_tier", [1.0, 1.189, 1.335][tier - 1], -3.0 + float(tier))


## `heat` recolors the bolt for a fusion, so a Firestorm arc never looks like a plain one.
func trigger_chain_arc(from: Vector2, to: Vector2, heat: Color = COLOR_ARC) -> void:
	# A chain swings harder the longer it runs.
	_spawn_arc(from, to, 13.0, heat, 1.0 + 0.05 * float(_chain_steps))
	_spawn_burst(to, from.direction_to(to), 20.0, heat.lerp(COLOR_WHITE, 0.5), 0.13)
	_spawn_spark_burst(to, from.direction_to(to), 3, 200.0, 420.0, 0.16, heat, 1.3, 16.0)
	trigger_screen_shake(1.5)
	_play_chain_sfx(&"chain_arc", -6.0)


func trigger_wire_hop(from: Vector2, to: Vector2) -> void:
	_spawn_arc(from, to, 5.0, COLOR_CYAN, 1.5 + 0.06 * float(_chain_steps))
	_spawn_burst(to, from.direction_to(to), 24.0, COLOR_WHITE, 0.13)
	_spawn_ring(to, 6.0, 42.0, 0.18, COLOR_CYAN, 5.0)
	trigger_screen_shake(2.5)
	_play_chain_sfx(&"wire_zap", -5.0)


func trigger_split(pos: Vector2, direction: Vector2, color: Color) -> void:
	_spawn_burst(pos, direction, 26.0, color, 0.12)
	_spawn_spark_burst(pos, direction, 6, 320.0, 620.0, 0.18, color, 1.0, 24.0)
	_play_chain_sfx(&"split_shot", -7.0)


func trigger_fire_jump(from: Vector2, to: Vector2) -> void:
	_spawn_arc(from, to, 9.0, COLOR_FIRE, 1.7)
	_spawn_flames(to, 5, 24.0)
	_spawn_burst(to, Vector2.UP, 22.0, COLOR_FIRE, 0.13)
	_play_chain_sfx(&"fire_jump", -6.0)


func trigger_burn_tick(pos: Vector2) -> void:
	_spawn_flames(pos, 1, 15.0)


## The arena goes dark, the sky rips open, and bolts crawl from the crater to everyone hit.
func trigger_thunderclap(pos: Vector2, radius: float, color: Color, victims: Array[EnemyBase]) -> void:
	var sky: Vector2 = pos + Vector2(_vfx_rng.randf_range(-130.0, 130.0), -760.0)
	trigger_dim(0.8, 0.22)
	_spawn_arc(sky, pos, 34.0, color, 5.0)
	for side: float in [-1.0, 1.0]:
		var split: Vector2 = sky.lerp(pos, _vfx_rng.randf_range(0.35, 0.6))
		_spawn_arc(split, pos + Vector2(side * _vfx_rng.randf_range(70.0, 130.0), _vfx_rng.randf_range(-30.0, 40.0)), 22.0, color, 2.2)
	for i: int in mini(victims.size(), 7):
		_spawn_arc(pos, victims[i].global_position, 12.0, COLOR_WHITE, 1.3)
	_spawn_burst(pos, Vector2.UP, radius * 0.75, color, 0.17)
	_spawn_burst(pos, Vector2.UP, radius * 0.5, COLOR_WHITE, 0.14)
	_spawn_ring(pos, 20.0, radius, 0.22, COLOR_WHITE, 14.0)
	_spawn_ring(pos, 10.0, radius * 1.5, 0.36, color, 6.0)
	_spawn_triangle_shards(pos, 10, 260.0, 600.0, 0.4, color, 12.0)
	_spawn_triangle_shards(pos, 6, 100.0, 260.0, 0.55, COLOR_SMOKE, 17.0)
	trigger_hitstop(60.0)
	trigger_impact_frame(pos, 1, color.lerp(COLOR_WHITE, 0.4), false)
	trigger_screen_shake(17.0, Vector2.DOWN)
	trigger_zoom_punch(1.06, 0.24)
	_duck(-12.0)
	play_impact_sfx(&"thunderclap", _vfx_rng.randf_range(0.95, 1.05), 0.5)


## Darkens the arena floor under the fighters. Long chains cannot make it flicker, because only
## rare moments pass `force`.
func trigger_dim(strength: float, hold: float, force: bool = false) -> void:
	var now_usec: int = Time.get_ticks_usec()
	if not force and now_usec - _dim_last_usec < DIM_MIN_INTERVAL_USEC:
		return
	_dim_last_usec = now_usec
	_dim_strength = maxf(_dim_strength, strength)
	_dim_hold = maxf(_dim_hold, hold)
	_dim_drawer.queue_redraw()


func _update_dim(real_delta: float) -> void:
	if _dim_strength <= 0.0:
		return
	_dim_hold -= real_delta
	if _dim_hold <= 0.0:
		_dim_strength = move_toward(_dim_strength, 0.0, real_delta * 2.6)
	_dim_drawer.queue_redraw()


func _on_draw_dim() -> void:
	var cam: Camera2D = _resolve_camera()
	if _dim_strength <= 0.0 or cam == null:
		return
	_dim_drawer.draw_rect(Rect2(cam.get_screen_center_position() - Vector2(1600.0, 1000.0), Vector2(3200.0, 2000.0)), Color(INK, _dim_strength))


func _duck(volume_db: float) -> void:
	_duck_db = minf(_duck_db, volume_db)


func _update_duck(real_delta: float) -> void:
	if _duck_db >= 0.0 or _sfx_bus_idx < 0:
		return
	AudioServer.set_bus_volume_db(_sfx_bus_idx, _duck_db)
	_duck_db = move_toward(_duck_db, 0.0, DUCK_RECOVERY_DB * real_delta)
	if _duck_db >= 0.0:
		AudioServer.set_bus_volume_db(_sfx_bus_idx, 0.0)


func _spawn_arc(from: Vector2, to: Vector2, jitter: float, color: Color, width: float) -> void:
	if _vfx_drawer == null:
		return
	if _arcs.size() >= MAX_ARCS:
		_arcs.remove_at(0)
	var trunk: PackedVector2Array = _make_bolt(from, to, jitter)
	_add_bolt(trunk, _make_bolt(from, to, jitter * 1.3), ARC_LIFE, color, width)
	if jitter >= 9.0 and _arcs.size() < ARC_FORK_LIMIT:
		# A short dead-end branch, which is what makes a bolt read as lightning.
		var root: Vector2 = trunk[trunk.size() / 2]
		var tip: Vector2 = root + from.direction_to(to).rotated(_vfx_rng.randf_range(0.5, 1.0) * (1.0 if _vfx_rng.randf() < 0.5 else -1.0)) * from.distance_to(to) * 0.35
		_add_bolt(_make_bolt(root, tip, jitter * 0.7), _make_bolt(root, tip, jitter * 0.7), ARC_LIFE * 0.7, color, width * 0.5)
	_vfx_drawer.queue_redraw()


## Builds both shapes of a bolt once: thick at first, thinner for the rest. Ink goes under the
## color and white on top, so it cuts through a bright crowd.
func _add_bolt(first: PackedVector2Array, second: PackedVector2Array, life: float, color: Color, width: float) -> void:
	var arc: Dictionary = {"age": 0.0, "life": life}
	for pose: int in 2:
		var line: PackedVector2Array = first if pose == 0 else second
		var size: float = width * (0.5 if pose == 0 else 0.28)
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for layer: Array in [[10.0, INK], [6.5, color], [2.6, COLOR_WHITE]]:
			_add_line(points, line, float(layer[0]) * size)
			var tone: Color = layer[1]
			while colors.size() < points.size():
				colors.append_array(PackedColorArray([tone, tone, tone, tone, tone, tone]))
		arc["points_%d" % pose] = points
		arc["colors_%d" % pose] = colors
	_arcs.append(arc)


## Two triangles per segment, overlapping a little so the corners stay closed.
func _add_line(points: PackedVector2Array, line: PackedVector2Array, half: float) -> void:
	for i: int in line.size() - 1:
		var along: Vector2 = line[i].direction_to(line[i + 1])
		var side: Vector2 = along.orthogonal() * half
		var a: Vector2 = line[i] - along * half * 0.5
		var b: Vector2 = line[i + 1] + along * half * 0.5
		points.append_array(PackedVector2Array([a - side, a + side, b + side, a - side, b + side, b - side]))


func _make_bolt(from: Vector2, to: Vector2, jitter: float) -> PackedVector2Array:
	var points := PackedVector2Array([from])
	var side: Vector2 = from.direction_to(to).orthogonal()
	var segments: int = maxi(int(from.distance_to(to) / ARC_SEGMENT_LENGTH), 2) if jitter > 0.0 else 1
	for i: int in range(1, segments):
		points.append(from.lerp(to, float(i) / float(segments)) + side * _vfx_rng.randf_range(-jitter, jitter))
	points.append(to)
	return points


## Each link of a chain sounds a step higher. Links in the same instant share one sound, so a
## big chain stays a rising run instead of a wall of noise.
func _play_chain_sfx(sfx_id: StringName, volume_db: float) -> void:
	var now_usec: int = Time.get_ticks_usec()
	_chain_steps = mini(_chain_steps + 1, CHAIN_MAX_STEPS) if now_usec - _chain_last_usec <= CHAIN_WINDOW_USEC else 0
	_chain_last_usec = now_usec
	if now_usec - int(_chain_sfx_usec.get(sfx_id, -CHAIN_SFX_GAP_USEC)) < CHAIN_SFX_GAP_USEC:
		return
	_chain_sfx_usec[sfx_id] = now_usec
	play_sfx(sfx_id, 0.9 + 0.06 * float(_chain_steps), volume_db)


## Arena-wide pulse when an objective is cleared.
func trigger_objective_cleared(pos: Vector2) -> void:
	trigger_slow_motion(0.35, 350.0)
	trigger_screen_shake(8.0)
	trigger_screen_flash(Color(0.0, 0.960784, 1.0, 0.18), 0.3)
	_spawn_ring(pos, 30.0, 900.0, 0.5, COLOR_CYAN, 9.0)
	play_sfx(&"portal_open")


## Plays on a bus of its own, so a big hit is not turned down by its own duck.
func play_impact_sfx(sfx_id: StringName, pitch_scale: float = 1.0, volume_db: float = 0.0) -> void:
	play_sfx(sfx_id, pitch_scale, volume_db, IMPACT_BUS_NAME if _impact_bus_idx >= 0 else &"Master")


func play_sfx(sfx_id: StringName, pitch_scale: float = 1.0, volume_db: float = 0.0, bus: StringName = SFX_BUS_NAME) -> void:
	if not _sfx_bank.has(sfx_id) or _sfx_players.is_empty():
		return
	var variants: Array = _sfx_bank[sfx_id] as Array
	if variants.is_empty():
		return
	var variant_idx: int = 0
	if variants.size() > 1:
		var last_idx: int = int(_sfx_last_variant.get(sfx_id, -1))
		variant_idx = _vfx_rng.randi_range(0, variants.size() - 1)
		if variant_idx == last_idx:
			variant_idx = (variant_idx + 1 + _vfx_rng.randi_range(0, variants.size() - 2)) % variants.size()
	_sfx_last_variant[sfx_id] = variant_idx
	var stream: AudioStreamWAV = variants[variant_idx] as AudioStreamWAV
	if stream == null:
		return
	var player: AudioStreamPlayer = _pick_sfx_player()
	player.stream = stream
	player.bus = bus
	player.pitch_scale = clampf(pitch_scale, 0.4, 2.5)
	player.volume_db = clampf(volume_db, -36.0, 6.0)
	player.play()


# ==============================================================================
# Setup & Teardown
# ==============================================================================

func _setup_overlay() -> void:
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.name = &"JuiceOverlayLayer"
	_overlay_layer.layer = 100
	_overlay_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_overlay_layer)

	_impact_rect = ColorRect.new()
	_impact_rect.name = &"ImpactFrameRect"
	_impact_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_impact_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_impact_rect.color = Color.WHITE
	_impact_material = ShaderMaterial.new()
	_impact_material.shader = IMPACT_SHADER
	_impact_rect.material = _impact_material
	_impact_rect.visible = false
	_overlay_layer.add_child(_impact_rect)

	_flash_rect = ColorRect.new()
	_flash_rect.name = &"ScreenFlashRect"
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	_flash_rect.visible = false
	_overlay_layer.add_child(_flash_rect)

	_edge_frame = EdgeFrame.new()
	_edge_frame.name = &"EdgeFrame"
	_edge_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_edge_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_layer.add_child(_edge_frame)


func _setup_vfx_drawers() -> void:
	_debris_drawer = Node2D.new()
	_debris_drawer.name = &"JuiceDebrisLayer"
	_debris_drawer.z_index = -5
	_debris_drawer.draw.connect(_on_draw_debris)
	add_child(_debris_drawer)

	_dim_drawer = Node2D.new()
	_dim_drawer.name = &"JuiceDimLayer"
	_dim_drawer.z_index = -4
	_dim_drawer.draw.connect(_on_draw_dim)
	add_child(_dim_drawer)

	_vfx_drawer = Node2D.new()
	_vfx_drawer.name = &"JuiceVfxLayer"
	_vfx_drawer.z_index = 20
	_vfx_drawer.draw.connect(_on_draw_vfx)
	add_child(_vfx_drawer)


func _setup_flash_pool() -> void:
	_flash_material_pool.clear()
	for i in MAX_FLASH_MATERIALS:
		var mat := ShaderMaterial.new()
		mat.shader = HIT_FLASH_SHADER
		mat.set_shader_parameter(&"flash_amount", 0.0)
		mat.set_shader_parameter(&"flash_color", DEFAULT_FLASH_COLOR)
		_flash_material_pool.append(mat)


func _setup_sfx() -> void:
	_setup_sfx_bus()
	var target_bus: StringName = SFX_BUS_NAME if _sfx_bus_idx >= 0 else &"Master"
	_sfx_players.clear()
	for i in SFX_POOL_SIZE:
		var player := AudioStreamPlayer.new()
		player.name = StringName("SfxPlayer_%d" % i)
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		player.bus = target_bus
		add_child(player)
		_sfx_players.append(player)

	_sfx_bank.clear()
	_sfx_last_variant.clear()
	for sfx_id: StringName in SFX_MANIFEST:
		var filenames: Array = SFX_MANIFEST[sfx_id] as Array
		var loaded: Array[AudioStreamWAV] = []
		for filename: String in filenames:
			var stream: AudioStreamWAV = _load_sfx_stream(SFX_DIR + filename)
			if stream != null:
				loaded.append(stream)
		if not loaded.is_empty():
			_sfx_bank[sfx_id] = loaded


func _setup_sfx_bus() -> void:
	_sfx_bus_idx = AudioServer.get_bus_index(SFX_BUS_NAME)
	if _sfx_bus_idx < 0:
		AudioServer.add_bus()
		_sfx_bus_idx = AudioServer.get_bus_count() - 1
		if _sfx_bus_idx < 0:
			return
		AudioServer.set_bus_name(_sfx_bus_idx, SFX_BUS_NAME)
		AudioServer.set_bus_send(_sfx_bus_idx, &"Master")

	_impact_bus_idx = AudioServer.get_bus_index(IMPACT_BUS_NAME)
	if _impact_bus_idx < 0:
		AudioServer.add_bus()
		_impact_bus_idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(_impact_bus_idx, IMPACT_BUS_NAME)
		AudioServer.set_bus_send(_impact_bus_idx, &"Master")
		var limiter := AudioEffectLimiter.new()
		limiter.ceiling_db = -0.5
		AudioServer.add_bus_effect(_impact_bus_idx, limiter)

	_muffle_effect = null
	_muffle_effect_idx = -1
	var existing_count: int = AudioServer.get_bus_effect_count(_sfx_bus_idx)
	for i in existing_count:
		var fx: AudioEffect = AudioServer.get_bus_effect(_sfx_bus_idx, i)
		if fx is AudioEffectLowPassFilter:
			_muffle_effect = fx as AudioEffectLowPassFilter
			_muffle_effect_idx = i
			break

	if existing_count == 0:
		var lpf := AudioEffectLowPassFilter.new()
		lpf.cutoff_hz = SFX_OPEN_CUTOFF_HZ
		lpf.resonance = 0.55
		AudioServer.add_bus_effect(_sfx_bus_idx, lpf)
		_muffle_effect = lpf
		_muffle_effect_idx = AudioServer.get_bus_effect_count(_sfx_bus_idx) - 1
		AudioServer.set_bus_effect_enabled(_sfx_bus_idx, _muffle_effect_idx, false)

		var comp := AudioEffectCompressor.new()
		comp.threshold = -8.0
		comp.ratio = 3.0
		comp.attack_us = 2000.0
		comp.release_ms = 60.0
		comp.gain = 1.0
		AudioServer.add_bus_effect(_sfx_bus_idx, comp)

		var limiter := AudioEffectLimiter.new()
		limiter.ceiling_db = -0.5
		AudioServer.add_bus_effect(_sfx_bus_idx, limiter)
	elif _muffle_effect != null and _muffle_effect_idx >= 0:
		_muffle_effect.cutoff_hz = SFX_OPEN_CUTOFF_HZ
		AudioServer.set_bus_effect_enabled(_sfx_bus_idx, _muffle_effect_idx, false)


func _load_sfx_stream(res_path: String) -> AudioStreamWAV:
	if ResourceLoader.exists(res_path):
		var res: Resource = load(res_path)
		if res is AudioStreamWAV:
			return res as AudioStreamWAV
	if FileAccess.file_exists(res_path):
		return AudioStreamWAV.load_from_file(res_path)
	push_warning("JuiceManager: missing SFX asset %s" % res_path)
	return null


func _trigger_audio_muffle(_duration: float = SFX_MUFFLE_DURATION) -> void:
	if _sfx_bus_idx < 0 or _muffle_effect == null or _muffle_effect_idx < 0:
		return
	_muffle_elapsed = 0.0
	_muffle_active = true
	_muffle_effect.cutoff_hz = SFX_MUFFLE_CUTOFF_HZ
	AudioServer.set_bus_effect_enabled(_sfx_bus_idx, _muffle_effect_idx, true)


func _update_audio_muffle(real_delta: float) -> void:
	if not _muffle_active or _sfx_bus_idx < 0 or _muffle_effect == null or _muffle_effect_idx < 0:
		return
	_muffle_elapsed += real_delta
	var t: float = clampf(_muffle_elapsed / maxf(SFX_MUFFLE_DURATION, 0.001), 0.0, 1.0)
	if t >= 1.0:
		_reset_audio_muffle()
		return
	var ratio: float = SFX_OPEN_CUTOFF_HZ / SFX_MUFFLE_CUTOFF_HZ
	_muffle_effect.cutoff_hz = SFX_MUFFLE_CUTOFF_HZ * pow(ratio, t * t)


func _reset_audio_muffle() -> void:
	_muffle_active = false
	_muffle_elapsed = 0.0
	if _sfx_bus_idx >= 0 and _muffle_effect != null and _muffle_effect_idx >= 0:
		_muffle_effect.cutoff_hz = SFX_OPEN_CUTOFF_HZ
		AudioServer.set_bus_effect_enabled(_sfx_bus_idx, _muffle_effect_idx, false)


func _connect_events() -> void:
	if not EventBus.ammo_changed.is_connected(_on_ammo_changed):
		EventBus.ammo_changed.connect(_on_ammo_changed)
	if not EventBus.active_reload_triggered.is_connected(_on_active_reload_triggered):
		EventBus.active_reload_triggered.connect(_on_active_reload_triggered)
	if not EventBus.enemy_died.is_connected(_on_enemy_died):
		EventBus.enemy_died.connect(_on_enemy_died)
	if not EventBus.player_damaged.is_connected(_on_player_damaged):
		EventBus.player_damaged.connect(_on_player_damaged)
	if not EventBus.player_died.is_connected(_on_player_died):
		EventBus.player_died.connect(_on_player_died)
	if not EventBus.cover_destroyed.is_connected(_on_cover_destroyed):
		EventBus.cover_destroyed.connect(_on_cover_destroyed)
	if not EventBus.hazard_detonated.is_connected(_on_hazard_detonated):
		EventBus.hazard_detonated.connect(_on_hazard_detonated)
	if not EventBus.run_started.is_connected(_on_run_started):
		EventBus.run_started.connect(_on_run_started)
	if not EventBus.floor_descended.is_connected(_on_floor_descended):
		EventBus.floor_descended.connect(_on_floor_descended)
	if not EventBus.overclock_installed.is_connected(_on_overclock_installed):
		EventBus.overclock_installed.connect(_on_overclock_installed)
	if not EventBus.overclock_fused.is_connected(_on_overclock_fused):
		EventBus.overclock_fused.connect(_on_overclock_fused)
	if not EventBus.enemy_telegraph_started.is_connected(_on_enemy_telegraph_started):
		EventBus.enemy_telegraph_started.connect(_on_enemy_telegraph_started)
	if not EventBus.overdrive_changed.is_connected(_on_overdrive_changed):
		EventBus.overdrive_changed.connect(_on_overdrive_changed)
	if not EventBus.trick_shot.is_connected(_on_trick_shot):
		EventBus.trick_shot.connect(_on_trick_shot)
	if not EventBus.horde_routed.is_connected(_on_horde_routed):
		EventBus.horde_routed.connect(_on_horde_routed)


func _disconnect_events() -> void:
	if EventBus.trick_shot.is_connected(_on_trick_shot):
		EventBus.trick_shot.disconnect(_on_trick_shot)
	if EventBus.horde_routed.is_connected(_on_horde_routed):
		EventBus.horde_routed.disconnect(_on_horde_routed)
	if EventBus.ammo_changed.is_connected(_on_ammo_changed):
		EventBus.ammo_changed.disconnect(_on_ammo_changed)
	if EventBus.active_reload_triggered.is_connected(_on_active_reload_triggered):
		EventBus.active_reload_triggered.disconnect(_on_active_reload_triggered)
	if EventBus.enemy_died.is_connected(_on_enemy_died):
		EventBus.enemy_died.disconnect(_on_enemy_died)
	if EventBus.player_damaged.is_connected(_on_player_damaged):
		EventBus.player_damaged.disconnect(_on_player_damaged)
	if EventBus.player_died.is_connected(_on_player_died):
		EventBus.player_died.disconnect(_on_player_died)
	if EventBus.cover_destroyed.is_connected(_on_cover_destroyed):
		EventBus.cover_destroyed.disconnect(_on_cover_destroyed)
	if EventBus.hazard_detonated.is_connected(_on_hazard_detonated):
		EventBus.hazard_detonated.disconnect(_on_hazard_detonated)
	if EventBus.run_started.is_connected(_on_run_started):
		EventBus.run_started.disconnect(_on_run_started)
	if EventBus.floor_descended.is_connected(_on_floor_descended):
		EventBus.floor_descended.disconnect(_on_floor_descended)
	if EventBus.overclock_installed.is_connected(_on_overclock_installed):
		EventBus.overclock_installed.disconnect(_on_overclock_installed)
	if EventBus.overclock_fused.is_connected(_on_overclock_fused):
		EventBus.overclock_fused.disconnect(_on_overclock_fused)
	if EventBus.enemy_telegraph_started.is_connected(_on_enemy_telegraph_started):
		EventBus.enemy_telegraph_started.disconnect(_on_enemy_telegraph_started)
	if EventBus.overdrive_changed.is_connected(_on_overdrive_changed):
		EventBus.overdrive_changed.disconnect(_on_overdrive_changed)


# ==============================================================================
# EventBus Handlers (GDD §9)
# ==============================================================================

## A white-to-colored ring closes on the Special and lands exactly when it attacks.
func _on_enemy_telegraph_started(enemy: Node, archetype: StringName, duration: float) -> void:
	var source := enemy as EnemyBase
	if source == null or duration <= 0.0:
		return
	_telegraphs.append({
		"enemy": source,
		"age": 0.0,
		"life": duration,
		"color": _archetype_color(archetype),
	})
	play_sfx(StringName("telegraph_%s" % archetype), _vfx_rng.randf_range(0.97, 1.03), -4.0)


func _on_overdrive_changed(_multiplier: float, tier: int) -> void:
	_overdrive_tier = tier
	_edge_frame.set_overdrive(tier >= 5)


## Counts down the last rounds with a rising tick, then a low clunk when the gun runs dry.
func _on_ammo_changed(current: int, _max_ammo: int, _overcharged: bool) -> void:
	var was_shot: bool = current == _last_ammo - 1
	_last_ammo = current
	if not was_shot or current >= LOW_AMMO_ROUNDS:
		return
	if current == 0:
		play_sfx(&"ammo_low", 0.55, 0.0)
	else:
		play_sfx(&"ammo_low", 1.0 + 0.1 * float(LOW_AMMO_ROUNDS - current), -5.0)


func _on_active_reload_triggered(result: StringName) -> void:
	match result:
		&"hit":
			trigger_hitstop(20.0)
			trigger_screen_flash(Color(0.0, 0.960784, 1.0, 0.14), 0.12)
			trigger_screen_shake(3.0)
			trigger_zoom_punch(1.03, 0.14)
			# Each hit of a streak rings a little higher than the last.
			play_sfx(&"reload_hit", 1.0 + 0.07 * float(RunState.get_reload_streak_bonus()), 0.0)
		&"miss":
			trigger_screen_shake(2.0, Vector2.DOWN)
			play_sfx(&"reload_miss", _vfx_rng.randf_range(0.96, 1.03), -1.0)
		&"normal":
			play_sfx(&"reload_normal", _vfx_rng.randf_range(0.97, 1.04), -2.5)


func _on_enemy_died(enemy: Node, archetype: StringName, pos: Vector2, _base_points: int) -> void:
	var is_special: bool = archetype in [&"pouncer", &"spitter", &"bulwark"]
	if not is_special and is_instance_valid(enemy):
		var flag: Variant = enemy.get("is_special")
		if flag is bool and flag:
			is_special = true

	var color: Color = _archetype_color(archetype)
	var od_ratio: float = clampf((RunState.overdrive_multiplier - 1.0) / 4.0, 0.0, 1.0)
	if is_special:
		trigger_hitstop(40.0)
		trigger_impact_frame(pos, 1, color.lerp(COLOR_WHITE, 0.25), false)
		trigger_screen_shake(7.0)
		_spawn_burst(pos, _last_hit_direction(enemy), 48.0, COLOR_WHITE)
		_spawn_ring(pos, 10.0, 96.0, 0.26, color, 8.0)
		_shatter_silhouette(enemy, pos, color, 2)
		play_sfx(&"special_kill", _vfx_rng.randf_range(0.97, 1.03) + od_ratio * 0.05, lerpf(0.0, 1.2, od_ratio))
	else:
		trigger_screen_shake(2.0)
		_spawn_kill_burst(enemy as EnemyBase, pos)
		_shatter_silhouette(enemy, pos, color, 1)
		var now_usec: int = Time.get_ticks_usec()
		if now_usec - _last_kill_usec <= KILL_COMBO_WINDOW_USEC:
			_kill_combo = mini(_kill_combo + 1, MAX_KILL_COMBO)
		else:
			_kill_combo = 0
		_last_kill_usec = now_usec
		# Each Overdrive tier starts the combo one step higher up the scale.
		var scale_idx: int = mini(_kill_combo + _overdrive_tier - 1, KILL_COMBO_SEMITONES.size() - 1)
		var pitch: float = pow(2.0, float(KILL_COMBO_SEMITONES[scale_idx]) / 12.0)
		play_sfx(&"kill_chime", pitch, lerpf(-3.5, -1.5, od_ratio))


## A kill looks like whatever caused it, so a build can be read from how the horde dies.
func _spawn_kill_burst(enemy: EnemyBase, pos: Vector2) -> void:
	var direction: Vector2 = _last_hit_direction(enemy)
	if enemy != null and enemy.burn_timer > 0.0:
		_spawn_burst(pos, Vector2.UP, 27.0, COLOR_FIRE, 0.13)
		_spawn_flames(pos, 4, 25.0)
	elif enemy != null and enemy.wired_timer > 0.0:
		_spawn_burst(pos, direction, 25.0, COLOR_CYAN, 0.13)
	else:
		_spawn_burst(pos, direction, 19.0, COLOR_WHITE)


func _on_player_damaged(_amount: float, _current_hp: float, _max_hp: float, source_position: Vector2) -> void:
	trigger_hitstop(50.0)
	_trigger_audio_muffle(SFX_MUFFLE_DURATION)
	var player: Node2D = _get_player_node()
	var away_dir: Vector2 = Vector2.RIGHT
	if player != null:
		var delta_vec: Vector2 = player.global_position - source_position
		if delta_vec.length_squared() > 0.001:
			away_dir = delta_vec.normalized()
		_spawn_triangle_shards(player.global_position, 10, 150.0, 340.0, 0.32, COLOR_CYAN, 7.5)
		_spawn_triangle_shards(player.global_position, 6, 120.0, 270.0, 0.25, COLOR_WHITE, 5.5)
		_spawn_burst(player.global_position, away_dir, 34.0, COLOR_CRIMSON)
	trigger_damage_edges(-away_dir, 0.34)
	trigger_screen_shake(12.0, away_dir)
	play_sfx(&"player_hit", _vfx_rng.randf_range(0.97, 1.03), 0.5)


func _on_player_died() -> void:
	var player: Node2D = _get_player_node()
	if player == null:
		return
	# Death outranks whatever frame just played.
	_impact_last_usec = -IMPACT_MIN_INTERVAL_USEC
	trigger_impact_frame(player.global_position, 3, COLOR_CRIMSON.lerp(COLOR_WHITE, 0.15))
	trigger_hitstop(110.0)
	trigger_slow_motion(0.3, 450.0)
	_shatter_silhouette(player, player.global_position, COLOR_WHITE, 3)


func _on_cover_destroyed(pos: Vector2) -> void:
	trigger_screen_shake(5.5)
	_shatter_shape(PackedVector2Array(COVER_SHAPE), Transform2D(0.0, pos), Vector2.ZERO, COLOR_SLATE.lightened(0.25), 2, 1.3)
	play_sfx(&"cover_shatter", _vfx_rng.randf_range(0.94, 1.06), -1.5)


func _on_hazard_detonated(pos: Vector2, radius: float) -> void:
	var r: float = maxf(radius, 80.0)
	trigger_hitstop(25.0)
	trigger_screen_shake(11.0)
	trigger_screen_flash(Color(1.0, 0.65, 0.1, 0.14), 0.14)
	_spawn_ring(pos, 18.0, r, 0.28, COLOR_AMBER, 6.0)
	_spawn_ring(pos, 10.0, r * 0.7, 0.22, COLOR_WHITE, 3.5)
	_spawn_triangle_shards(pos, 8, 200.0, 480.0, 0.38, COLOR_AMBER, 10.0)
	_shatter_shape(PackedVector2Array(HAZARD_SHAPE), Transform2D(0.0, pos), Vector2.ZERO, COLOR_AMBER, 3, 2.6)
	play_sfx(&"explosion", _vfx_rng.randf_range(0.94, 1.05), 0.5)


func _on_run_started(_run_seed: int, _is_daily: bool) -> void:
	_kill_combo = 0
	_last_kill_usec = 0
	_overdrive_tier = 1
	_edge_frame.clear()
	_clear_world_fx()
	_restore_all_flashes()
	_restore_camera_state()


func _on_floor_descended(_new_floor: int) -> void:
	_clear_world_fx()


# ==============================================================================
# Per-Frame Updates
# ==============================================================================

func _update_hitstop(now_usec: int) -> void:
	if _slow_motion_scale < 1.0 and now_usec >= _slow_motion_end_usec:
		_slow_motion_scale = 1.0
		if not _hitstop_active:
			Engine.time_scale = 1.0
	if _hitstop_active and now_usec >= _hitstop_end_usec:
		_hitstop_active = false
		Engine.time_scale = _slow_motion_scale


## Poses are timed in real milliseconds. Counting rendered frames made the effect last
## only 7 ms on a 144 Hz screen.
func _update_impact_frame(now_usec: int) -> void:
	if _impact_poses <= 0:
		return
	var pose: int = (now_usec - _impact_start_usec) / IMPACT_POSE_USEC
	if pose >= _impact_poses:
		_impact_poses = 0
		_impact_rect.visible = false
	else:
		_set_impact_pose(pose)


func _update_screen_flash(real_delta: float) -> void:
	if not _flash_active or _flash_rect == null:
		return
	_flash_elapsed += real_delta
	var t: float = clampf(_flash_elapsed / maxf(_flash_duration, 0.001), 0.0, 1.0)
	if t >= 1.0:
		_flash_active = false
		_flash_rect.visible = false
		return
	var c: Color = _flash_color
	c.a = _flash_color.a * (1.0 - t) * (1.0 - t)
	_flash_rect.color = c


func _update_overdrive_escalation(real_delta: float) -> void:
	var target: float = float(_overdrive_tier - 1) / 4.0
	if not is_equal_approx(_glow_level, target):
		_glow_level = move_toward(_glow_level, target, GLOW_BLEND_RATE * 0.25 * real_delta)
		_apply_glow()



func _apply_glow() -> void:
	if _environment == null:
		return
	_environment.glow_intensity = lerpf(GLOW_INTENSITY_RANGE.x, GLOW_INTENSITY_RANGE.y, _glow_level)


func _update_telegraphs(delta: float) -> void:
	for i: int in range(_telegraphs.size() - 1, -1, -1):
		var telegraph: Dictionary = _telegraphs[i]
		telegraph["age"] = float(telegraph["age"]) + delta
		var enemy: Variant = telegraph["enemy"]
		var cancelled: bool = not is_instance_valid(enemy)
		if not cancelled:
			var source: EnemyBase = enemy
			cancelled = source.is_dead or source.stun_timer > 0.0 or source.knocked_timer > 0.0
		if cancelled or float(telegraph["age"]) >= float(telegraph["life"]):
			_telegraphs.remove_at(i)


func _update_hit_flashes(now_usec: int) -> void:
	if _active_flashes.is_empty():
		return
	var expired_ids: Array[int] = []
	for id: int in _active_flashes:
		var entry: Dictionary = _active_flashes[id]
		var raw_node: Variant = entry["node"]
		var raw_mat: Variant = entry["material"]
		var mat: ShaderMaterial = raw_mat as ShaderMaterial if is_instance_valid(raw_mat) else null
		var end_usec: int = int(entry["end_usec"])
		if not is_instance_valid(raw_node) or now_usec >= end_usec:
			if is_instance_valid(raw_node):
				var node: CanvasItem = raw_node as CanvasItem
				var raw_orig: Variant = entry["orig_material"]
				node.material = raw_orig as Material if is_instance_valid(raw_orig) else null
			if mat != null:
				_release_flash_material(mat)
			expired_ids.append(id)
		elif mat != null:
			var dur_usec: float = maxf(float(entry["duration_usec"]), 1.0)
			var rem: float = clampf(float(end_usec - now_usec) / dur_usec, 0.0, 1.0)
			mat.set_shader_parameter(&"flash_amount", rem)
	for id: int in expired_ids:
		_active_flashes.erase(id)


func _update_camera_fx(real_delta: float) -> void:
	var cam: Camera2D = _resolve_camera()

	if _shake_active:
		if not is_instance_valid(_last_shake_camera) or _last_shake_camera != cam:
			if is_instance_valid(_last_shake_camera):
				_last_shake_camera.offset = Vector2.ZERO
			_last_shake_camera = cam

		_shake_time += real_delta * 58.0
		var decay: float = exp(-SHAKE_DECAY_RATE * real_delta)
		_shake_intensity *= decay
		_shake_kick *= decay

		if _shake_intensity < 0.12 and _shake_kick.length_squared() < 0.04:
			_shake_intensity = 0.0
			_shake_kick = Vector2.ZERO
			_shake_active = false
			if cam != null:
				cam.offset = Vector2.ZERO
		elif cam != null:
			var jitter := Vector2(
				sin(_shake_time * 1.91) * cos(_shake_time * 0.73),
				cos(_shake_time * 2.37) * sin(_shake_time * 1.13)
			) * _shake_intensity
			cam.offset = (_shake_kick + jitter).limit_length(SHAKE_MAX_OFFSET)

	if _zoom_active:
		if not is_instance_valid(_zoom_camera) or _zoom_camera != cam:
			if is_instance_valid(_zoom_camera):
				_zoom_camera.zoom = _camera_base_zoom
			_zoom_camera = cam
			if cam != null:
				_camera_base_zoom = cam.zoom
			else:
				_zoom_active = false
				return

		_zoom_elapsed += real_delta
		var t: float = clampf(_zoom_elapsed / maxf(_zoom_duration, 0.001), 0.0, 1.0)
		if t >= 1.0:
			_zoom_active = false
			_zoom_peak_mult = 1.0
			if cam != null:
				cam.zoom = _camera_base_zoom
		elif cam != null:
			var pulse: float
			if t < 0.2:
				pulse = t / 0.2
			else:
				var fall: float = (t - 0.2) / 0.8
				pulse = (1.0 - fall) * (1.0 - fall)
			cam.zoom = _camera_base_zoom * lerpf(1.0, _zoom_peak_mult, pulse)


func _update_vfx(delta: float) -> void:
	if _rings.is_empty() and _shards.is_empty() and _telegraphs.is_empty() and _arcs.is_empty() \
			and _bursts.is_empty():
		return
	_age_out(_bursts, delta)
	_age_out(_arcs, delta)
	_update_telegraphs(delta)

	var i: int = _rings.size() - 1
	while i >= 0:
		var ring: Dictionary = _rings[i]
		ring["age"] = float(ring["age"]) + delta
		if float(ring["age"]) >= float(ring["life"]):
			_rings.remove_at(i)
		i -= 1

	i = _shards.size() - 1
	while i >= 0:
		var s: Dictionary = _shards[i]
		var age: float = float(s["age"]) + delta
		if age >= float(s["life"]):
			if int(s["kind"]) == 2:
				_settle_debris(s)
			_shards.remove_at(i)
		else:
			s["age"] = age
			var vel: Vector2 = s["vel"] as Vector2
			s["pos"] = (s["pos"] as Vector2) + vel * delta
			s["vel"] = vel * maxf(1.0 - 4.5 * delta, 0.0)
			s["rot"] = float(s["rot"]) + float(s["spin"]) * delta
		i -= 1

	if is_inside_tree() and _vfx_drawer != null:
		_vfx_drawer.queue_redraw()


# ==============================================================================
# Camera & Target Helpers
# ==============================================================================

func _resolve_camera() -> Camera2D:
	if _active_camera != null and is_instance_valid(_active_camera):
		return _active_camera
	_active_camera = null
	var vp: Viewport = get_viewport()
	if vp != null:
		return vp.get_camera_2d()
	return null


func _restore_camera_state() -> void:
	if is_instance_valid(_last_shake_camera):
		_last_shake_camera.offset = Vector2.ZERO
	_last_shake_camera = null
	if is_instance_valid(_zoom_camera):
		_zoom_camera.zoom = _camera_base_zoom
	_zoom_camera = null
	_shake_active = false
	_shake_intensity = 0.0
	_shake_kick = Vector2.ZERO
	_zoom_active = false
	_zoom_peak_mult = 1.0


func _get_player_node() -> Node2D:
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	return tree.get_first_node_in_group(&"player") as Node2D


func _find_flash_target(target: Node) -> CanvasItem:
	if target is Polygon2D or target is Sprite2D:
		return target as CanvasItem
	var body_poly: Node = target.get_node_or_null("BodyPolygon")
	if body_poly == null:
		body_poly = target.get_node_or_null("Visual/Body")
	if body_poly is CanvasItem:
		return body_poly as CanvasItem
	for child: Node in target.get_children():
		if child is Polygon2D or child is Sprite2D:
			return child as CanvasItem
	return null


func _acquire_flash_material() -> ShaderMaterial:
	if not _flash_material_pool.is_empty():
		return _flash_material_pool.pop_back()
	var mat := ShaderMaterial.new()
	mat.shader = HIT_FLASH_SHADER
	mat.set_shader_parameter(&"flash_color", DEFAULT_FLASH_COLOR)
	return mat


func _release_flash_material(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter(&"flash_amount", 0.0)
	if _flash_material_pool.size() < MAX_FLASH_MATERIALS:
		_flash_material_pool.append(mat)


func _restore_all_flashes() -> void:
	for id: int in _active_flashes:
		var entry: Dictionary = _active_flashes[id]
		var raw_node: Variant = entry["node"]
		if is_instance_valid(raw_node):
			var node: CanvasItem = raw_node as CanvasItem
			var raw_orig: Variant = entry["orig_material"]
			node.material = raw_orig as Material if is_instance_valid(raw_orig) else null
		var raw_mat: Variant = entry["material"]
		if is_instance_valid(raw_mat):
			_release_flash_material(raw_mat as ShaderMaterial)
	_active_flashes.clear()


func _archetype_color(archetype: StringName) -> Color:
	match archetype:
		&"pouncer":
			return COLOR_CRIMSON
		&"spitter":
			return COLOR_ACID
		&"bulwark":
			return COLOR_VIOLET
		_:
			return COLOR_ORANGE


# ==============================================================================
# Geometric VFX & Floor Debris
# ==============================================================================

func _clear_world_fx() -> void:
	_rings.clear()
	_shards.clear()
	_telegraphs.clear()
	_arcs.clear()
	_bursts.clear()
	_dim_strength = 0.0
	_dim_hold = 0.0
	_debris_points.clear()
	_debris_colors.clear()
	_debris_write_idx = 0
	if is_inside_tree():
		if _debris_drawer != null:
			_debris_drawer.queue_redraw()
		if _dim_drawer != null:
			_dim_drawer.queue_redraw()
		if _vfx_drawer != null:
			_vfx_drawer.queue_redraw()


func _age_out(items: Array[Dictionary], delta: float) -> void:
	for i: int in range(items.size() - 1, -1, -1):
		items[i]["age"] = float(items[i]["age"]) + delta
		if float(items[i]["age"]) >= float(items[i]["life"]):
			items.remove_at(i)


func _last_hit_direction(enemy: Node) -> Vector2:
	if is_instance_valid(enemy) and enemy is EnemyBase:
		return (enemy as EnemyBase).last_hit_direction
	return Vector2.ZERO


## Jagged contact star: solid color over an ink outline, stretched along the hit.
func _spawn_burst(pos: Vector2, direction: Vector2, radius: float, color: Color, life: float = BURST_LIFE) -> void:
	if _bursts.size() >= MAX_BURSTS:
		_bursts.remove_at(0)
	var axis: Vector2 = direction.normalized() if direction.length_squared() > 0.0001 else Vector2.from_angle(_vfx_rng.randf() * TAU)
	var outline := PackedVector2Array()
	var spikes: int = _vfx_rng.randi_range(6, 8)
	for i: int in spikes * 2:
		var angle: float = TAU * (float(i) + _vfx_rng.randf_range(-0.25, 0.25)) / float(spikes * 2)
		var reach: float = _vfx_rng.randf_range(0.8, 1.35) if i % 2 == 0 else _vfx_rng.randf_range(0.3, 0.42)
		var point: Vector2 = Vector2.from_angle(angle) * reach
		point.x *= 1.35 if point.x > 0.0 else 0.8
		outline.append(point.rotated(axis.angle()) * radius)
	var fan := PackedVector2Array()
	for i: int in outline.size():
		fan.append(Vector2.ZERO)
		fan.append(outline[i])
		fan.append(outline[(i + 1) % outline.size()])
	_bursts.append({"pos": pos, "fan": fan, "color": color, "age": 0.0, "life": life})
	_vfx_drawer.queue_redraw()


## Tongues of flame that rise, shrink and cool from white to ember.
func _spawn_flames(pos: Vector2, count: int, size: float) -> void:
	for i: int in count:
		if _shards.size() >= MAX_SHARDS:
			_shards.remove_at(0)
		_shards.append({
			"kind": 3,
			"pos": pos + Vector2(_vfx_rng.randf_range(-0.7, 0.7), _vfx_rng.randf_range(-0.3, 0.4)) * size,
			"vel": Vector2(_vfx_rng.randf_range(-40.0, 40.0), _vfx_rng.randf_range(-190.0, -90.0)),
			"rot": 0.0,
			"spin": _vfx_rng.randf_range(-1.5, 1.5),
			"age": 0.0,
			"life": _vfx_rng.randf_range(0.24, 0.42),
			"color": COLOR_FIRE,
			"size": size * _vfx_rng.randf_range(0.8, 1.35),
		})
	_vfx_drawer.queue_redraw()


func _spawn_saw(pos: Vector2, velocity: Vector2) -> void:
	if _shards.size() >= MAX_SHARDS:
		_shards.remove_at(0)
	_shards.append({
		"kind": 4, "pos": pos, "vel": velocity, "rot": 0.0, "spin": 42.0,
		"age": 0.0, "life": 0.42, "color": COLOR_SHRAPNEL, "size": 21.0,
	})
	_vfx_drawer.queue_redraw()


## Breaks the enemy's own shape into pieces that fly along the killing blow and stay on the floor.
func _shatter_silhouette(enemy: Node, pos: Vector2, color: Color, splits: int) -> void:
	var body: Polygon2D = null
	if is_instance_valid(enemy):
		body = _find_flash_target(enemy) as Polygon2D
	if body == null or body.polygon.size() < 3:
		_spawn_triangle_shards(pos, 6, 110.0, 260.0, 0.24, color, 6.5)
		return
	# The hull skips notches, which would cut a body like the Pouncer's into thin slivers.
	var hull: PackedVector2Array = Geometry2D.convex_hull(body.polygon)
	hull.remove_at(hull.size() - 1)
	_shatter_shape(hull, Transform2D(body.global_rotation, pos), _last_hit_direction(enemy), color, splits)


## Cuts a shape into triangles around its middle and sends every piece flying.
func _shatter_shape(shape: PackedVector2Array, xform: Transform2D, hit: Vector2, color: Color, splits: int, force: float = 1.0) -> void:
	if not is_inside_tree() or _vfx_drawer == null:
		return
	var count: int = shape.size()
	var center := Vector2.ZERO
	for vertex: Vector2 in shape:
		center += vertex / float(count)
	for i: int in count:
		var a: Vector2 = shape[i]
		var b: Vector2 = shape[(i + 1) % count]
		for part: int in splits:
			var from: Vector2 = a.lerp(b, float(part) / float(splits))
			var to: Vector2 = a.lerp(b, float(part + 1) / float(splits))
			_spawn_fragment(xform * center, xform * from, xform * to, xform.origin, hit, color, force)
	_vfx_drawer.queue_redraw()


func _spawn_fragment(a: Vector2, b: Vector2, c: Vector2, origin: Vector2, hit: Vector2, color: Color, force: float = 1.0) -> void:
	if _shards.size() >= MAX_SHARDS:
		_shards.remove_at(0)
	var middle: Vector2 = (a + b + c) / 3.0
	var outward: Vector2 = origin.direction_to(middle)
	_shards.append({
		"kind": 2,
		"pos": middle,
		"vel": hit * _vfx_rng.randf_range(210.0, 430.0) + outward * _vfx_rng.randf_range(90.0, 210.0) * force,
		"rot": 0.0,
		"spin": _vfx_rng.randf_range(-11.0, 11.0),
		"age": 0.0,
		"life": _vfx_rng.randf_range(0.38, 0.6),
		"color": color,
		"size": 1.0,
		"tri": PackedVector2Array([a - middle, b - middle, c - middle]),
	})


func _settle_debris(fragment: Dictionary) -> void:
	var xform := Transform2D(float(fragment["rot"]), fragment["pos"] as Vector2)
	var tone: Color = (fragment["color"] as Color).darkened(0.62)
	tone.a = 1.0
	for local: Vector2 in fragment["tri"] as PackedVector2Array:
		if _debris_points.size() < MAX_DEBRIS_TRIANGLES * 3:
			_debris_points.append(xform * (local * 0.9))
			_debris_colors.append(tone)
		else:
			_debris_points[_debris_write_idx] = xform * (local * 0.9)
			_debris_colors[_debris_write_idx] = tone
			_debris_write_idx = (_debris_write_idx + 1) % _debris_points.size()
	_debris_drawer.queue_redraw()


func _batch_triangle(a: Vector2, b: Vector2, c: Vector2, color: Color) -> void:
	# Two bulk appends are about twice as fast as six single ones, and this runs for every shard.
	_batch_points.append_array(PackedVector2Array([a, b, c]))
	_batch_colors.append_array(PackedColorArray([color, color, color]))


## One draw call for every queued triangle, instead of one per shard.
func _flush_batch(canvas: CanvasItem) -> void:
	_draw_triangles(canvas, _batch_points, _batch_colors)
	_batch_points.clear()
	_batch_colors.clear()


func _draw_triangles(canvas: CanvasItem, points: PackedVector2Array, colors: PackedColorArray) -> void:
	if points.is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), get_sequence(points.size()), points, colors)


## 0, 1, 2 and so on, for triangles that share no corners. Built once and cut to length.
func get_sequence(count: int) -> PackedInt32Array:
	if _sequence.size() < count:
		_sequence = PackedInt32Array(range(count * 2))
	return _sequence.slice(0, count)


func _spawn_ring(pos: Vector2, start_r: float, end_r: float, life: float, color: Color, width: float) -> void:
	if not is_inside_tree() or _vfx_drawer == null:
		return
	if _rings.size() >= MAX_RINGS:
		_rings.remove_at(0)
	_rings.append({
		"pos": pos,
		"start_r": start_r,
		"end_r": end_r,
		"age": 0.0,
		"life": life,
		"color": color,
		"width": width,
	})
	_vfx_drawer.queue_redraw()


func _spawn_triangle_shards(pos: Vector2, count: int, min_spd: float, max_spd: float, life: float, color: Color, size: float) -> void:
	if not is_inside_tree() or _vfx_drawer == null:
		return
	for i in count:
		if _shards.size() >= MAX_SHARDS:
			_shards.remove_at(0)
		var angle: float = _vfx_rng.randf_range(0.0, TAU)
		var spd: float = _vfx_rng.randf_range(min_spd, max_spd)
		_shards.append({
			"kind": 0,
			"pos": pos,
			"vel": Vector2.from_angle(angle) * spd,
			"rot": _vfx_rng.randf_range(0.0, TAU),
			"spin": _vfx_rng.randf_range(-14.0, 14.0),
			"age": 0.0,
			"life": life * _vfx_rng.randf_range(0.7, 1.25),
			"color": color,
			"size": size * _vfx_rng.randf_range(0.65, 1.2),
		})
	_vfx_drawer.queue_redraw()


func _spawn_spark_burst(pos: Vector2, dir: Vector2, count: int, min_spd: float, max_spd: float, life: float, color: Color, spread_rad: float, length: float) -> void:
	if not is_inside_tree() or _vfx_drawer == null:
		return
	var base_angle: float = dir.angle() if dir.length_squared() > 0.001 else 0.0
	for i in count:
		if _shards.size() >= MAX_SHARDS:
			_shards.remove_at(0)
		var angle: float = base_angle + _vfx_rng.randf_range(-spread_rad, spread_rad)
		var spd: float = _vfx_rng.randf_range(min_spd, max_spd)
		_shards.append({
			"kind": 1,
			"pos": pos,
			"vel": Vector2.from_angle(angle) * spd,
			"rot": angle,
			"spin": 0.0,
			"age": 0.0,
			"life": life * _vfx_rng.randf_range(0.7, 1.2),
			"color": color,
			"size": length * _vfx_rng.randf_range(0.7, 1.3),
		})
	_vfx_drawer.queue_redraw()


func _on_draw_debris() -> void:
	if _debris_drawer == null:
		return
	_draw_triangles(_debris_drawer, _debris_points, _debris_colors)


func _on_draw_vfx() -> void:
	if _vfx_drawer == null:
		return

	for ring: Dictionary in _rings:
		var t: float = clampf(float(ring["age"]) / maxf(float(ring["life"]), 0.001), 0.0, 1.0)
		var ease_out: float = 1.0 - (1.0 - t) * (1.0 - t)
		var radius: float = lerpf(float(ring["start_r"]), float(ring["end_r"]), ease_out)
		# Rings thin out instead of fading, so they stay crisp until they vanish.
		var width: float = maxf(float(ring["width"]) * (1.0 - t) * (1.0 - t), 0.8)
		_vfx_drawer.draw_arc(ring["pos"] as Vector2, radius, 0.0, TAU, 36, ring["color"] as Color, width)

	# Every bolt flickers through two shapes.
	for arc: Dictionary in _arcs:
		var pose: int = 0 if float(arc["age"]) < float(arc["life"]) * 0.4 else 1
		_batch_points.append_array(arc["points_%d" % pose])
		_batch_colors.append_array(arc["colors_%d" % pose])

	for telegraph: Dictionary in _telegraphs:
		if not is_instance_valid(telegraph["enemy"]):
			continue
		var at: Vector2 = (telegraph["enemy"] as Node2D).global_position
		var t: float = clampf(float(telegraph["age"]) / float(telegraph["life"]), 0.0, 1.0)
		var tint: Color = COLOR_WHITE.lerp(telegraph["color"] as Color, 1.0 - t)
		tint.a = 0.35 + 0.65 * t
		_vfx_drawer.draw_arc(at, lerpf(TELEGRAPH_START_RADIUS, TELEGRAPH_END_RADIUS, t), 0.0, TAU, 28, tint, 2.0 + 2.0 * t)

	for s: Dictionary in _shards:
		_draw_shard(s)
	for burst: Dictionary in _bursts:
		_draw_burst(burst)
	_flush_batch(_vfx_drawer)


func _draw_shard(s: Dictionary) -> void:
	var t: float = clampf(float(s["age"]) / maxf(float(s["life"]), 0.001), 0.0, 1.0)
	var color: Color = s["color"]
	var at: Vector2 = s["pos"]
	match int(s["kind"]):
		0:
			var size: float = float(s["size"]) * (1.0 - t * t)
			var rot: float = float(s["rot"])
			_batch_triangle(
				at + Vector2.from_angle(rot) * size,
				at + Vector2.from_angle(rot + 2.2) * size * 0.65,
				at + Vector2.from_angle(rot - 2.2) * size * 0.65,
				color
			)
		1:
			var velocity: Vector2 = s["vel"]
			var heading: Vector2 = velocity.normalized() if velocity.length_squared() > 1.0 else Vector2.from_angle(float(s["rot"]))
			var side: Vector2 = heading.orthogonal() * 2.4 * (1.0 - t)
			_batch_triangle(at - side, at + side, at - heading * float(s["size"]) * 1.6 * (1.0 - t * 0.5), color)
		2:
			# Pieces of an enemy darken as they come to rest, then become floor debris.
			var xform := Transform2D(float(s["rot"]), at)
			var tri: PackedVector2Array = s["tri"]
			var tone: Color = color.darkened(0.62 * t * t)
			_batch_points.append_array(xform * tri)
			_batch_colors.append_array(PackedColorArray([tone, tone, tone]))
		3:
			_draw_flame(at, float(s["size"]), t, float(s["spin"]))
		4:
			_draw_saw(at, float(s["rot"]), float(s["size"]) * (1.0 - t * t * t))


func _draw_flame(at: Vector2, size: float, t: float, lean: float) -> void:
	var tone: Color = COLOR_WHITE if t < 0.18 else (COLOR_FIRE if t < 0.58 else COLOR_EMBER)
	var height: float = size * 1.9 * (1.0 - t * 0.75)
	var half: float = size * 0.5 * (1.0 - t)
	var tip: Vector2 = at + Vector2(sin(lean * 9.0 + t * 14.0) * size * 0.35, -height)
	_batch_triangle(at + Vector2(-half, 0.0), at + Vector2(half, 0.0), tip, tone)
	_batch_triangle(at + Vector2(-half, 0.0), at + Vector2(half, 0.0), at + Vector2(0.0, half * 1.2), tone)


func _draw_saw(at: Vector2, rot: float, size: float) -> void:
	if _saw_shape.is_empty():
		for i: int in 8:
			var from: float = TAU * float(i) / 8.0
			_saw_shape.append_array(PackedVector2Array([Vector2.ZERO, Vector2.from_angle(from) * 1.25, Vector2.from_angle(from + 0.95) * 0.75]))
	_batch_shape(Transform2D(rot, Vector2(1.22, 1.22) * size, 0.0, at) * _saw_shape, INK)
	_batch_shape(Transform2D(rot, Vector2(size, size), 0.0, at) * _saw_shape, COLOR_SHRAPNEL)
	_batch_shape(Transform2D(rot, Vector2(size, size) * 0.3, 0.0, at) * _saw_shape, COLOR_CRIMSON)


func _batch_shape(points: PackedVector2Array, color: Color) -> void:
	var colors := PackedColorArray()
	colors.resize(points.size())
	colors.fill(color)
	_batch_points.append_array(points)
	_batch_colors.append_array(colors)


## Two held poses: a full star with an ink outline, then a small bare one.
func _draw_burst(burst: Dictionary) -> void:
	var at: Vector2 = burst["pos"]
	var fan: PackedVector2Array = burst["fan"]
	var first_pose: bool = float(burst["age"]) < float(burst["life"]) * 0.55
	if first_pose:
		_batch_shape(Transform2D(0.0, Vector2(1.3, 1.3), 0.0, at) * fan, INK)
	var size: float = 1.0 if first_pose else 0.5
	_batch_shape(Transform2D(0.0, Vector2(size, size), 0.0, at) * fan, burst["color"])


# ==============================================================================
# SFX Voice Pool Helper
# ==============================================================================

func _pick_sfx_player() -> AudioStreamPlayer:
	var total: int = _sfx_players.size()
	for offset in total:
		var idx: int = (_sfx_pool_idx + offset) % total
		var p: AudioStreamPlayer = _sfx_players[idx]
		if not p.playing:
			_sfx_pool_idx = (idx + 1) % total
			return p
	var fallback: AudioStreamPlayer = _sfx_players[_sfx_pool_idx]
	_sfx_pool_idx = (_sfx_pool_idx + 1) % total
	return fallback
