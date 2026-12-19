extends Node
## Centralized game-feel, lightweight geometric VFX/decals, and procedural SFX controller (Issue #09).
## Runs with PROCESS_MODE_ALWAYS so hitstop/pause never freezes recovery timers.

const HITSTOP_TIME_SCALE: float = 0.001
const IMPACT_SHADER: Shader = preload("res://shaders/impact_frame.gdshader")
const HIT_FLASH_SHADER: Shader = preload("res://shaders/hit_flash.gdshader")

const SFX_SAMPLE_RATE: int = 22050
const SFX_POOL_SIZE: int = 10
const BULLET_HIT_SFX_COOLDOWN_USEC: int = 28000
const KILL_COMBO_WINDOW_USEC: int = 1200000
const MAX_KILL_COMBO: int = 12

const MAX_DECALS: int = 40
const MAX_RINGS: int = 16
const MAX_SHARDS: int = 140
const MAX_FLASH_MATERIALS: int = 16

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
var _last_process_usec: int = 0

var _impact_frames_remaining: int = 0
var _impact_trigger_frame: int = -1

# --- Screen Overlays ---
var _overlay_layer: CanvasLayer = null
var _impact_rect: ColorRect = null
var _impact_material: ShaderMaterial = null
var _flash_rect: ColorRect = null
var _flash_color: Color = Color(0.0, 0.96, 1.0, 0.0)
var _flash_elapsed: float = 0.0
var _flash_duration: float = 0.0
var _flash_active: bool = false

var _vignette_rect: TextureRect = null
var _vignette_elapsed: float = 0.0
var _vignette_duration: float = 0.0
var _vignette_active: bool = false

# --- Hit Flash Pool ---
var _flash_material_pool: Array[ShaderMaterial] = []
var _active_flashes: Dictionary = {}

# --- Geometric VFX & Decal Drawers ---
var _decal_drawer: Node2D = null
var _vfx_drawer: Node2D = null
var _decals: Array[Dictionary] = []
var _decal_write_idx: int = 0
var _rings: Array[Dictionary] = []
var _shards: Array[Dictionary] = []
var _vfx_rng: RandomNumberGenerator = RandomNumberGenerator.new()

# --- Procedural SFX Bank ---
var _sfx_bank: Dictionary = {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_pool_idx: int = 0
var _last_bullet_hit_sfx_usec: int = 0
var _last_kill_usec: int = 0
var _kill_combo: int = 0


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
	_restore_all_flashes()
	_restore_camera_state()
	_disconnect_events()


func _process(delta: float) -> void:
	var now_usec: int = Time.get_ticks_usec()
	var real_delta: float = clampf(float(now_usec - _last_process_usec) / 1000000.0, 0.0, 0.1)
	_last_process_usec = now_usec

	_update_hitstop(now_usec)
	_update_impact_frame()
	_update_screen_flash(real_delta)
	_update_vignette(real_delta)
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


func trigger_screen_shake(intensity_px: float, direction: Vector2 = Vector2.ZERO) -> void:
	if intensity_px <= 0.0:
		return
	_shake_intensity = minf(maxf(_shake_intensity, intensity_px), SHAKE_MAX_OFFSET)
	if direction.length_squared() > 0.0001:
		var kick: Vector2 = direction.normalized() * intensity_px
		_shake_kick = (_shake_kick * 0.35 + kick).limit_length(SHAKE_MAX_OFFSET)
	_shake_active = true


func trigger_impact_frame(duration_frames: int = 1) -> void:
	if duration_frames <= 0 or _impact_rect == null or _impact_material == null:
		return
	_impact_frames_remaining = maxi(_impact_frames_remaining, duration_frames)
	_impact_trigger_frame = Engine.get_process_frames()
	_impact_material.set_shader_parameter(&"strength", 1.0)
	_impact_rect.visible = true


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
	if _flash_rect == null or duration <= 0.0 or color.a <= 0.0:
		return
	_flash_color = color
	_flash_duration = duration
	_flash_elapsed = 0.0
	_flash_active = true
	_flash_rect.color = color
	_flash_rect.visible = true


func trigger_red_vignette(duration: float = 0.22) -> void:
	if _vignette_rect == null or duration <= 0.0:
		return
	_vignette_duration = duration
	_vignette_elapsed = 0.0
	_vignette_active = true
	_vignette_rect.modulate = Color(1.0, 1.0, 1.0, 0.82)
	_vignette_rect.visible = true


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
	_spawn_spark_burst(hit_position, -hit_direction, 4, 170.0, 290.0, 0.13, COLOR_WHITE, 0.85, 6.0)
	var now_usec: int = Time.get_ticks_usec()
	if now_usec - _last_bullet_hit_sfx_usec >= BULLET_HIT_SFX_COOLDOWN_USEC:
		_last_bullet_hit_sfx_usec = now_usec
		play_sfx(&"bullet_hit", _vfx_rng.randf_range(0.94, 1.08), -7.5)


func play_sfx(sfx_id: StringName, pitch_scale: float = 1.0, volume_db: float = 0.0) -> void:
	if not _sfx_bank.has(sfx_id) or _sfx_players.is_empty():
		return
	var stream: AudioStreamWAV = _sfx_bank[sfx_id] as AudioStreamWAV
	if stream == null:
		return
	var player: AudioStreamPlayer = _pick_sfx_player()
	player.stream = stream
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
	_impact_material.set_shader_parameter(&"strength", 0.0)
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

	_vignette_rect = TextureRect.new()
	_vignette_rect.name = &"DamageVignetteRect"
	_vignette_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette_rect.texture = _build_vignette_texture()
	_vignette_rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_vignette_rect.visible = false
	_overlay_layer.add_child(_vignette_rect)


func _build_vignette_texture() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.48, 0.78, 1.0])
	grad.colors = PackedColorArray([
		Color(0.95, 0.08, 0.18, 0.0),
		Color(0.95, 0.08, 0.18, 0.0),
		Color(0.92, 0.06, 0.16, 0.42),
		Color(0.88, 0.02, 0.10, 0.92),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 256
	tex.height = 144
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex


func _setup_vfx_drawers() -> void:
	_decal_drawer = Node2D.new()
	_decal_drawer.name = &"JuiceDecalLayer"
	_decal_drawer.z_index = -5
	_decal_drawer.draw.connect(_on_draw_decals)
	add_child(_decal_drawer)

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
	_sfx_players.clear()
	for i in SFX_POOL_SIZE:
		var player := AudioStreamPlayer.new()
		player.name = StringName("SfxPlayer_%d" % i)
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		player.bus = &"Master"
		add_child(player)
		_sfx_players.append(player)

	_sfx_bank = {
		&"parry_clang": _bake_parry_clang(),
		&"reload_hit": _bake_reload_hit(),
		&"reload_miss": _bake_reload_miss(),
		&"reload_normal": _bake_reload_normal(),
		&"kill_chime": _bake_kill_chime(),
		&"special_kill": _bake_special_kill(),
		&"player_hit": _bake_player_hit(),
		&"shove": _bake_shove(),
		&"dash": _bake_dash(),
		&"bullet_hit": _bake_bullet_hit(),
		&"explosion": _bake_explosion(),
	}


func _connect_events() -> void:
	if not EventBus.parry_landed.is_connected(_on_parry_landed):
		EventBus.parry_landed.connect(_on_parry_landed)
	if not EventBus.active_reload_triggered.is_connected(_on_active_reload_triggered):
		EventBus.active_reload_triggered.connect(_on_active_reload_triggered)
	if not EventBus.enemy_died.is_connected(_on_enemy_died):
		EventBus.enemy_died.connect(_on_enemy_died)
	if not EventBus.player_damaged.is_connected(_on_player_damaged):
		EventBus.player_damaged.connect(_on_player_damaged)
	if not EventBus.shove_triggered.is_connected(_on_shove_triggered):
		EventBus.shove_triggered.connect(_on_shove_triggered)
	if not EventBus.dash_triggered.is_connected(_on_dash_triggered):
		EventBus.dash_triggered.connect(_on_dash_triggered)
	if not EventBus.cover_destroyed.is_connected(_on_cover_destroyed):
		EventBus.cover_destroyed.connect(_on_cover_destroyed)
	if not EventBus.hazard_detonated.is_connected(_on_hazard_detonated):
		EventBus.hazard_detonated.connect(_on_hazard_detonated)
	if not EventBus.run_started.is_connected(_on_run_started):
		EventBus.run_started.connect(_on_run_started)
	if not EventBus.floor_descended.is_connected(_on_floor_descended):
		EventBus.floor_descended.connect(_on_floor_descended)


func _disconnect_events() -> void:
	if EventBus.parry_landed.is_connected(_on_parry_landed):
		EventBus.parry_landed.disconnect(_on_parry_landed)
	if EventBus.active_reload_triggered.is_connected(_on_active_reload_triggered):
		EventBus.active_reload_triggered.disconnect(_on_active_reload_triggered)
	if EventBus.enemy_died.is_connected(_on_enemy_died):
		EventBus.enemy_died.disconnect(_on_enemy_died)
	if EventBus.player_damaged.is_connected(_on_player_damaged):
		EventBus.player_damaged.disconnect(_on_player_damaged)
	if EventBus.shove_triggered.is_connected(_on_shove_triggered):
		EventBus.shove_triggered.disconnect(_on_shove_triggered)
	if EventBus.dash_triggered.is_connected(_on_dash_triggered):
		EventBus.dash_triggered.disconnect(_on_dash_triggered)
	if EventBus.cover_destroyed.is_connected(_on_cover_destroyed):
		EventBus.cover_destroyed.disconnect(_on_cover_destroyed)
	if EventBus.hazard_detonated.is_connected(_on_hazard_detonated):
		EventBus.hazard_detonated.disconnect(_on_hazard_detonated)
	if EventBus.run_started.is_connected(_on_run_started):
		EventBus.run_started.disconnect(_on_run_started)
	if EventBus.floor_descended.is_connected(_on_floor_descended):
		EventBus.floor_descended.disconnect(_on_floor_descended)


# ==============================================================================
# EventBus Handlers (GDD §9)
# ==============================================================================

func _on_parry_landed(pos: Vector2, direction: Vector2, _parried_target: Node) -> void:
	trigger_hitstop(60.0)
	trigger_impact_frame(1)
	trigger_screen_shake(10.0, direction)
	trigger_zoom_punch(1.06, 0.14)
	_spawn_ring(pos, 14.0, 128.0, 0.24, COLOR_WHITE, 5.5)
	_spawn_ring(pos, 8.0, 96.0, 0.19, COLOR_CYAN, 3.0)
	_spawn_spark_burst(pos, direction, 14, 240.0, 520.0, 0.26, COLOR_WHITE, 1.3, 12.0)
	_spawn_spark_burst(pos, direction, 8, 180.0, 420.0, 0.22, COLOR_CYAN, 1.8, 9.0)
	play_sfx(&"parry_clang", 1.0, 1.5)


func _on_active_reload_triggered(result: StringName) -> void:
	match result:
		&"hit":
			trigger_hitstop(20.0)
			trigger_screen_flash(Color(0.0, 0.960784, 1.0, 0.14), 0.12)
			trigger_screen_shake(3.0)
			var player: Node2D = _get_player_node()
			if player != null:
				_spawn_ring(player.global_position, 14.0, 74.0, 0.22, COLOR_CYAN, 3.5)
			play_sfx(&"reload_hit", 1.0, 0.0)
		&"miss":
			trigger_screen_shake(2.0, Vector2.DOWN)
			play_sfx(&"reload_miss", 1.0, -1.0)
		&"normal":
			play_sfx(&"reload_normal", 1.0, -3.5)


func _on_enemy_died(enemy: Node, archetype: StringName, pos: Vector2, _base_points: int) -> void:
	var is_special: bool = archetype in [&"pouncer", &"spitter", &"bulwark"]
	if not is_special and is_instance_valid(enemy):
		var flag: Variant = enemy.get("is_special")
		if flag is bool and flag:
			is_special = true

	var color: Color = _archetype_color(archetype)
	if is_special:
		trigger_hitstop(40.0)
		trigger_screen_flash(Color(1.0, 1.0, 1.0, 0.18), 0.09)
		trigger_screen_shake(7.0)
		_spawn_ring(pos, 10.0, 96.0, 0.26, color, 4.5)
		_spawn_triangle_shards(pos, 14, 170.0, 390.0, 0.34, color, 9.5)
		_spawn_triangle_shards(pos, 5, 130.0, 300.0, 0.26, COLOR_WHITE, 6.5)
		_add_decal(pos, 28.0, Color(color.r * 0.45, color.g * 0.45, color.b * 0.45, 0.36), true)
		var od_boost: float = (RunState.overdrive_multiplier - 1.0) * 0.04
		play_sfx(&"special_kill", 1.0 + od_boost, 1.0)
	else:
		trigger_screen_shake(2.0)
		_spawn_triangle_shards(pos, 6, 110.0, 260.0, 0.24, COLOR_ORANGE, 6.5)
		_add_decal(pos, 16.0, Color(0.55, 0.19, 0.07, 0.34), false)
		var now_usec: int = Time.get_ticks_usec()
		if now_usec - _last_kill_usec <= KILL_COMBO_WINDOW_USEC:
			_kill_combo = mini(_kill_combo + 1, MAX_KILL_COMBO)
		else:
			_kill_combo = 0
		_last_kill_usec = now_usec
		var od_pitch: float = (RunState.overdrive_multiplier - 1.0) * 0.06
		var pitch: float = clampf(1.0 + float(_kill_combo) * 0.055 + od_pitch, 0.95, 1.85)
		play_sfx(&"kill_chime", pitch, -3.5)


func _on_player_damaged(_amount: float, _current_hp: float, _max_hp: float, source_position: Vector2) -> void:
	trigger_hitstop(50.0)
	trigger_red_vignette(0.28)
	var player: Node2D = _get_player_node()
	var away_dir: Vector2 = Vector2.RIGHT
	if player != null:
		var delta_vec: Vector2 = player.global_position - source_position
		if delta_vec.length_squared() > 0.001:
			away_dir = delta_vec.normalized()
		_spawn_triangle_shards(player.global_position, 10, 150.0, 340.0, 0.32, COLOR_CYAN, 7.5)
		_spawn_triangle_shards(player.global_position, 6, 120.0, 270.0, 0.25, COLOR_WHITE, 5.5)
	trigger_screen_shake(12.0, away_dir)
	play_sfx(&"player_hit", 1.0, 1.0)


func _on_shove_triggered(pos: Vector2, direction: Vector2) -> void:
	trigger_screen_shake(2.5, direction)
	_spawn_spark_burst(pos + direction * 20.0, direction, 5, 190.0, 320.0, 0.14, COLOR_CYAN, 0.9, 8.0)
	play_sfx(&"shove", _vfx_rng.randf_range(0.95, 1.06), -2.5)


func _on_dash_triggered(pos: Vector2, direction: Vector2) -> void:
	trigger_screen_shake(1.8, -direction)
	_spawn_spark_burst(pos, -direction, 6, 140.0, 280.0, 0.16, COLOR_CYAN, 0.75, 10.0)
	play_sfx(&"dash", _vfx_rng.randf_range(0.96, 1.08), -3.5)


func _on_cover_destroyed(pos: Vector2) -> void:
	trigger_screen_shake(5.5)
	_spawn_triangle_shards(pos, 10, 130.0, 300.0, 0.36, COLOR_SLATE, 9.0)
	_add_decal(pos, 26.0, Color(0.18, 0.22, 0.30, 0.42), true)
	play_sfx(&"explosion", 1.45, -8.0)


func _on_hazard_detonated(pos: Vector2, radius: float) -> void:
	var r: float = maxf(radius, 80.0)
	trigger_hitstop(25.0)
	trigger_screen_shake(11.0)
	trigger_screen_flash(Color(1.0, 0.65, 0.1, 0.14), 0.14)
	_spawn_ring(pos, 18.0, r, 0.28, COLOR_AMBER, 6.0)
	_spawn_ring(pos, 10.0, r * 0.7, 0.22, COLOR_WHITE, 3.5)
	_spawn_triangle_shards(pos, 16, 200.0, 480.0, 0.38, COLOR_AMBER, 10.0)
	_add_decal(pos, clampf(r * 0.34, 28.0, 62.0), Color(0.32, 0.16, 0.05, 0.48), true)
	play_sfx(&"explosion", _vfx_rng.randf_range(0.92, 1.04), 1.5)


func _on_run_started(_run_seed: int, _is_daily: bool) -> void:
	_kill_combo = 0
	_last_kill_usec = 0
	_clear_world_fx()
	_restore_all_flashes()
	_restore_camera_state()


func _on_floor_descended(_new_floor: int) -> void:
	_clear_world_fx()


# ==============================================================================
# Per-Frame Updates
# ==============================================================================

func _update_hitstop(now_usec: int) -> void:
	if _hitstop_active and now_usec >= _hitstop_end_usec:
		_hitstop_active = false
		Engine.time_scale = 1.0


func _update_impact_frame() -> void:
	if _impact_frames_remaining <= 0:
		return
	if Engine.get_process_frames() <= _impact_trigger_frame:
		return
	_impact_frames_remaining -= 1
	if _impact_frames_remaining <= 0:
		_impact_material.set_shader_parameter(&"strength", 0.0)
		_impact_rect.visible = false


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


func _update_vignette(real_delta: float) -> void:
	if not _vignette_active or _vignette_rect == null:
		return
	_vignette_elapsed += real_delta
	var t: float = clampf(_vignette_elapsed / maxf(_vignette_duration, 0.001), 0.0, 1.0)
	if t >= 1.0:
		_vignette_active = false
		_vignette_rect.visible = false
		return
	_vignette_rect.modulate = Color(1.0, 1.0, 1.0, 0.82 * (1.0 - t))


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
	if _rings.is_empty() and _shards.is_empty():
		return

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
# Geometric VFX & Capped Decal Ring Buffer
# ==============================================================================

func _clear_world_fx() -> void:
	_decals.clear()
	_decal_write_idx = 0
	_rings.clear()
	_shards.clear()
	if is_inside_tree():
		if _decal_drawer != null:
			_decal_drawer.queue_redraw()
		if _vfx_drawer != null:
			_vfx_drawer.queue_redraw()


func _add_decal(pos: Vector2, radius: float, color: Color, jagged: bool) -> void:
	if not is_inside_tree() or _decal_drawer == null:
		return
	var vert_count: int = 8 if jagged else 6
	var pts := PackedVector2Array()
	pts.resize(vert_count)
	var base_rot: float = _vfx_rng.randf_range(0.0, TAU)
	for i in vert_count:
		var angle: float = base_rot + (TAU * float(i) / float(vert_count))
		var r_scale: float = _vfx_rng.randf_range(0.76, 1.12)
		pts[i] = pos + Vector2.from_angle(angle) * (radius * r_scale)

	var spikes: Array[PackedVector2Array] = []
	if jagged:
		for i in 4:
			var sa: float = base_rot + (TAU * float(i) / 4.0) + _vfx_rng.randf_range(-0.35, 0.35)
			var dir: Vector2 = Vector2.from_angle(sa)
			var perp: Vector2 = Vector2(-dir.y, dir.x)
			var tip: Vector2 = pos + dir * (radius * _vfx_rng.randf_range(1.15, 1.55))
			var base_center: Vector2 = pos + dir * (radius * 0.52)
			var half_w: float = radius * _vfx_rng.randf_range(0.18, 0.28)
			spikes.append(PackedVector2Array([base_center + perp * half_w, tip, base_center - perp * half_w]))

	var decal := {
		"pos": pos,
		"radius": radius,
		"color": color,
		"pts": pts,
		"spikes": spikes,
		"jagged": jagged,
	}
	if _decals.size() < MAX_DECALS:
		_decals.append(decal)
	else:
		_decals[_decal_write_idx] = decal
		_decal_write_idx = (_decal_write_idx + 1) % MAX_DECALS
	_decal_drawer.queue_redraw()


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


func _on_draw_decals() -> void:
	if _decal_drawer == null:
		return
	for decal: Dictionary in _decals:
		var pts: PackedVector2Array = decal["pts"] as PackedVector2Array
		var col: Color = decal["color"] as Color
		_decal_drawer.draw_colored_polygon(pts, col)
		if bool(decal["jagged"]):
			var spikes: Array = decal["spikes"] as Array
			for spike: PackedVector2Array in spikes:
				_decal_drawer.draw_colored_polygon(spike, col)
			var core_col := Color(0.02, 0.02, 0.03, col.a * 0.65)
			_decal_drawer.draw_circle(decal["pos"] as Vector2, float(decal["radius"]) * 0.34, core_col)


func _on_draw_vfx() -> void:
	if _vfx_drawer == null:
		return

	for ring: Dictionary in _rings:
		var t: float = clampf(float(ring["age"]) / maxf(float(ring["life"]), 0.001), 0.0, 1.0)
		var ease_out: float = 1.0 - (1.0 - t) * (1.0 - t)
		var radius: float = lerpf(float(ring["start_r"]), float(ring["end_r"]), ease_out)
		var col: Color = ring["color"] as Color
		col.a *= (1.0 - t)
		var width: float = maxf(float(ring["width"]) * (1.0 - t * 0.65), 1.0)
		_vfx_drawer.draw_arc(ring["pos"] as Vector2, radius, 0.0, TAU, 28, col, width)

	for s: Dictionary in _shards:
		var t: float = clampf(float(s["age"]) / maxf(float(s["life"]), 0.001), 0.0, 1.0)
		var col: Color = s["color"] as Color
		col.a *= (1.0 - t)
		var p: Vector2 = s["pos"] as Vector2
		var sz: float = float(s["size"])
		if int(s["kind"]) == 0:
			var rot: float = float(s["rot"])
			var shrink: float = 1.0 - t * 0.55
			var tri := PackedVector2Array([
				p + Vector2.from_angle(rot) * sz * shrink,
				p + Vector2.from_angle(rot + 2.2) * sz * 0.65 * shrink,
				p + Vector2.from_angle(rot - 2.2) * sz * 0.65 * shrink,
			])
			_vfx_drawer.draw_colored_polygon(tri, col)
		else:
			var vel: Vector2 = s["vel"] as Vector2
			var seg_dir: Vector2 = vel.normalized() if vel.length_squared() > 1.0 else Vector2.from_angle(float(s["rot"]))
			var tail: Vector2 = p - seg_dir * sz * (1.0 - t * 0.5)
			_vfx_drawer.draw_line(tail, p, col, 2.2)


# ==============================================================================
# Procedural 16-bit PCM Mono SFX Synthesizer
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


func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var count: int = samples.size()
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var s: int = clampi(int(samples[i] * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SFX_SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav


func _soft_clip(x: float) -> float:
	return clampf(x / (1.0 + absf(x) * 0.35), -1.0, 1.0)


func _bake_parry_clang() -> AudioStreamWAV:
	var dur: float = 0.42
	var n: int = int(dur * SFX_SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	var sub_phase: float = 0.0
	for i in n:
		var t: float = float(i) / float(SFX_SAMPLE_RATE)
		# Heavy resonant steel clang partials + transient click + sub-bass drop
		var metal_env: float = exp(-t * 8.5)
		var ring: float = (
			sin(TAU * 620.0 * t) * 0.42
			+ sin(TAU * 983.0 * t) * 0.30
			+ sin(TAU * 1510.0 * t) * 0.22
			+ sin(TAU * 2340.0 * t) * 0.14 * exp(-t * 16.0)
		) * metal_env
		var click: float = rng.randf_range(-1.0, 1.0) * exp(-t * 85.0) * 0.55
		var sub_freq: float = lerpf(145.0, 42.0, clampf(t / 0.22, 0.0, 1.0))
		sub_phase += TAU * sub_freq / float(SFX_SAMPLE_RATE)
		var sub: float = sin(sub_phase) * exp(-t * 7.2) * 0.58
		out[i] = _soft_clip((ring + click + sub) * 1.15)
	return _make_wav(out)


func _bake_reload_hit() -> AudioStreamWAV:
	var dur: float = 0.20
	var n: int = int(dur * SFX_SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 202
	for i in n:
		var t: float = float(i) / float(SFX_SAMPLE_RATE)
		var clack: float = rng.randf_range(-1.0, 1.0) * exp(-t * 140.0) * 0.5
		var ping_t: float = maxf(t - 0.025, 0.0)
		var zing_env: float = exp(-ping_t * 16.0) if t >= 0.025 else 0.0
		var zing: float = (
			sin(TAU * 980.0 * ping_t) * 0.45
			+ sin(TAU * 1960.0 * ping_t) * 0.35
			+ sin(TAU * 2940.0 * ping_t) * 0.18
		) * zing_env
		out[i] = clampf(clack + zing, -1.0, 1.0)
	return _make_wav(out)


func _bake_reload_miss() -> AudioStreamWAV:
	var dur: float = 0.18
	var n: int = int(dur * SFX_SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 303
	var phase: float = 0.0
	for i in n:
		var t: float = float(i) / float(SFX_SAMPLE_RATE)
		var freq: float = lerpf(165.0, 72.0, clampf(t / 0.12, 0.0, 1.0))
		phase += TAU * freq / float(SFX_SAMPLE_RATE)
		var thud: float = sin(phase) * exp(-t * 24.0) * 0.65
		var grit: float = rng.randf_range(-1.0, 1.0) * exp(-t * 45.0) * 0.25
		out[i] = clampf(thud + grit, -1.0, 1.0)
	return _make_wav(out)


func _bake_reload_normal() -> AudioStreamWAV:
	var dur: float = 0.13
	var n: int = int(dur * SFX_SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for i in n:
		var t: float = float(i) / float(SFX_SAMPLE_RATE)
		var c1: float = (rng.randf_range(-1.0, 1.0) * 0.4 + sin(TAU * 520.0 * t) * 0.3) * exp(-t * 95.0)
		var t2: float = maxf(t - 0.055, 0.0)
		var c2_env: float = exp(-t2 * 90.0) if t >= 0.055 else 0.0
		var c2: float = (rng.randf_range(-1.0, 1.0) * 0.35 + sin(TAU * 780.0 * t2) * 0.35) * c2_env
		out[i] = clampf(c1 + c2, -1.0, 1.0)
	return _make_wav(out)


func _bake_kill_chime() -> AudioStreamWAV:
	var dur: float = 0.12
	var n: int = int(dur * SFX_SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t: float = float(i) / float(SFX_SAMPLE_RATE)
		var env: float = exp(-t * 24.0)
		var tone: float = sin(TAU * 680.0 * t) * 0.50 + sin(TAU * 1360.0 * t) * 0.22
		out[i] = clampf(tone * env, -1.0, 1.0)
	return _make_wav(out)


func _bake_special_kill() -> AudioStreamWAV:
	var dur: float = 0.36
	var n: int = int(dur * SFX_SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 505
	var phase: float = 0.0
	for i in n:
		var t: float = float(i) / float(SFX_SAMPLE_RATE)
		var f: float = lerpf(280.0, 68.0, clampf(t / 0.25, 0.0, 1.0))
		phase += TAU * f / float(SFX_SAMPLE_RATE)
		var saw: float = fmod(phase / TAU, 1.0) * 2.0 - 1.0
		var crunch: float = (saw * 0.45 + rng.randf_range(-1.0, 1.0) * 0.28) * exp(-t * 10.5)
		var swell: float = sin(TAU * 520.0 * t) * exp(-t * 7.5) * 0.32
		out[i] = _soft_clip((crunch + swell) * 1.2)
	return _make_wav(out)


func _bake_player_hit() -> AudioStreamWAV:
	var dur: float = 0.30
	var n: int = int(dur * SFX_SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 606
	var lp: float = 0.0
	var phase: float = 0.0
	for i in n:
		var t: float = float(i) / float(SFX_SAMPLE_RATE)
		var f: float = lerpf(135.0, 38.0, clampf(t / 0.18, 0.0, 1.0))
		phase += TAU * f / float(SFX_SAMPLE_RATE)
		var thump: float = sin(phase) * exp(-t * 11.0) * 0.7
		var raw_noise: float = rng.randf_range(-1.0, 1.0)
		lp += (raw_noise - lp) * 0.18
		var crack: float = raw_noise * exp(-t * 65.0) * 0.42
		var muffle: float = lp * exp(-t * 9.0) * 0.5
		out[i] = _soft_clip((thump + crack + muffle) * 1.1)
	return _make_wav(out)


func _bake_shove() -> AudioStreamWAV:
	var dur: float = 0.16
	var n: int = int(dur * SFX_SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 707
	var lp: float = 0.0
	var phase: float = 0.0
	for i in n:
		var t: float = float(i) / float(SFX_SAMPLE_RATE)
		var f: float = lerpf(190.0, 62.0, clampf(t / 0.12, 0.0, 1.0))
		phase += TAU * f / float(SFX_SAMPLE_RATE)
		var punch: float = sin(phase) * exp(-t * 22.0) * 0.55
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.25
		var whoosh: float = lp * exp(-t * 16.0) * 0.65
		out[i] = clampf(punch + whoosh, -1.0, 1.0)
	return _make_wav(out)


func _bake_dash() -> AudioStreamWAV:
	var dur: float = 0.14
	var n: int = int(dur * SFX_SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	var lp: float = 0.0
	for i in n:
		var t: float = float(i) / float(SFX_SAMPLE_RATE)
		var u: float = t / dur
		var env: float = sin(u * PI) * 0.72
		var cutoff: float = lerpf(0.08, 0.55, u)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * cutoff
		var air: float = sin(TAU * lerpf(320.0, 920.0, u) * t) * 0.16 * env
		out[i] = clampf(lp * env + air, -1.0, 1.0)
	return _make_wav(out)


func _bake_bullet_hit() -> AudioStreamWAV:
	var dur: float = 0.045
	var n: int = int(dur * SFX_SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	for i in n:
		var t: float = float(i) / float(SFX_SAMPLE_RATE)
		var env: float = exp(-t * 120.0)
		var tick: float = sin(TAU * 420.0 * t) * 0.5 + rng.randf_range(-1.0, 1.0) * 0.35
		out[i] = clampf(tick * env, -1.0, 1.0)
	return _make_wav(out)


func _bake_explosion() -> AudioStreamWAV:
	var dur: float = 0.46
	var n: int = int(dur * SFX_SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1010
	var lp: float = 0.0
	var phase: float = 0.0
	for i in n:
		var t: float = float(i) / float(SFX_SAMPLE_RATE)
		var f: float = lerpf(125.0, 28.0, clampf(t / 0.30, 0.0, 1.0))
		phase += TAU * f / float(SFX_SAMPLE_RATE)
		var boom: float = sin(phase) * exp(-t * 6.5) * 0.68
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.22
		var debris: float = lp * exp(-t * 5.2) * 0.78
		out[i] = _soft_clip((boom + debris) * 1.15)
	return _make_wav(out)
