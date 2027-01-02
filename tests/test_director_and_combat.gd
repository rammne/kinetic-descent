extends TestSuite
## Combat rules, enemy behavior and Director pacing (#10, #11, #12, #22).

const PROJECTILE: String = "res://scenes/combat/projectile.tscn"
const SWARMER: String = "res://scenes/enemies/swarmer.tscn"
const POUNCER: String = "res://scenes/enemies/pouncer.tscn"
const SPITTER: String = "res://scenes/enemies/spitter.tscn"
const BULWARK: String = "res://scenes/enemies/bulwark.tscn"
const ORB: String = "res://scenes/combat/acid_orb.tscn"


func _fire(from: Vector2, dir: Vector2, damage: float = 18.0) -> Projectile:
	var shot := spawn(PROJECTILE, from) as Projectile
	shot.initialize(dir, Projectile.OwnerFaction.PLAYER, 950.0, damage)
	return shot


func _director() -> AIDirector:
	var director := AIDirector.new()
	add_child(director)
	var data: ArenaData = ArenaGenerator.generate_layout(7, 1)
	director.configure_for_floor(data, 1, RunState.make_stream_rng(AIDirector.DIRECTOR_RNG_SALT, 1))
	return director


# --- Enemies ---

func test_bulwark_armor_and_rear_core() -> void:
	var bulwark := spawn(BULWARK) as Bulwark
	bulwark.set_physics_process(false)
	bulwark.facing = Vector2.RIGHT
	check_near(bulwark.get_hit_multiplier(Vector2.LEFT), 0.0, "front is armored")
	check_near(bulwark.get_hit_multiplier(Vector2.UP), 1.0, "side takes normal damage")
	check_near(bulwark.get_hit_multiplier(Vector2.RIGHT), 2.5, "rear core crits")
	_fire(Vector2(120, 0), Vector2.LEFT)
	await wait_seconds(0.3)
	check_near(bulwark.current_hp, 220.0, "frontal bullet deflected")
	_fire(Vector2(-120, 0), Vector2.RIGHT)
	await wait_seconds(0.3)
	check_near(bulwark.current_hp, 175.0, "rear bullet deals 18 x 2.5")


func test_bulwark_slam_hits_and_can_be_outrun() -> void:
	var player := spawn_player()
	var bulwark := spawn(BULWARK, Vector2(60, 0)) as Bulwark
	await wait_seconds(0.8 + Bulwark.WINDUP_DURATION + Bulwark.SLAM_DURATION + 0.15)
	check_near(player.current_hp, 75.0, "unanswered slam deals 25")
	check(await wait_until(func() -> bool: return bulwark._state == Bulwark.State.WINDUP, 5.0), "the Bulwark winds up again")
	player.set_virtual_move_input(Vector2.LEFT)
	await wait_seconds(1.0)
	check_near(player.current_hp, 75.0, "running out of the ring avoids it")


func test_sidestepping_beats_a_pouncer_lunge() -> void:
	var player := spawn_player()
	var pouncer := spawn(POUNCER, Vector2(370, 0)) as Pouncer
	check(await wait_until(func() -> bool: return pouncer._state == Pouncer.State.LUNGE, 4.0), "the Pouncer lunges")
	player.set_virtual_move_input(Vector2.UP)
	await wait_seconds(0.5)
	check_near(player.current_hp, 100.0, "the lunge misses")
	check(pouncer._state == Pouncer.State.RECOVER, "and leaves it open to shots")


func test_spitter_telegraphs_then_leaves_a_pool() -> void:
	var player := spawn_player()
	var spitter := spawn(SPITTER, Vector2(300, 0)) as Spitter
	var telegraphs: Array[float] = []
	var on_telegraph := func(_enemy: Node, _type: StringName, duration: float) -> void: telegraphs.append(duration)
	EventBus.enemy_telegraph_started.connect(on_telegraph)
	await wait_seconds(0.7)
	check(telegraphs.is_empty(), "no attack during spawn grace")
	await wait_seconds(0.3)
	EventBus.enemy_telegraph_started.disconnect(on_telegraph)
	check(telegraphs.size() == 1 and is_equal_approx(telegraphs[0], 0.6), "0.6s telegraph")
	await wait_seconds(1.3)
	check(player.current_hp < 100.0, "orb hits a stationary player")
	check(get_tree().get_node_count_in_group(AcidPool.GROUP_NAME) >= 1, "orb leaves a pool")
	spitter.queue_free()
	await wait_seconds(4.3)
	check_eq(get_tree().get_node_count_in_group(AcidPool.GROUP_NAME), 0, "pool expires after 4s")


func test_blast_cancels_spitter_charge() -> void:
	var player := spawn_player()
	var spitter := spawn(SPITTER, Vector2(300, 0)) as Spitter
	await wait_seconds(1.0)
	spitter.apply_knockback(Vector2.RIGHT * 100.0)
	await wait_seconds(1.0)
	check_near(player.current_hp, 100.0, "interrupted Spitter never fires")


# --- Overdrive & Active Reload ---

func test_overdrive_gains_penalty_and_clamp() -> void:
	var player := spawn_player()
	await wait_physics()
	EventBus.enemy_died.emit(null, &"swarmer", Vector2.ZERO, 10)
	check_near(player.overdrive_multiplier, 1.05, "swarmer kill +0.05")
	EventBus.enemy_died.emit(null, &"bulwark", Vector2.ZERO, 150)
	check_near(player.overdrive_multiplier, 1.40, "special kill +0.35")
	player.set_overdrive(9.0)
	check_near(player.overdrive_multiplier, 5.0, "clamped at 5.0")
	player.take_damage(10.0)
	check_near(player.overdrive_multiplier, 4.0, "a hit costs one tier")


func test_active_reload_hit_and_miss() -> void:
	var player := spawn_player()
	await wait_physics()
	var results: Array[StringName] = []
	var on_reload := func(result: StringName) -> void: results.append(result)
	EventBus.active_reload_triggered.connect(on_reload)
	player.weapon.try_fire()
	player.weapon.request_reload()
	await wait_seconds(0.52)
	player.weapon.request_reload()
	check_near(player.weapon.get_effective_fire_rate(), 8.5 * 1.35, "sweet spot overcharges fire rate")
	check_eq(player.weapon.get_effective_pierce(), 1, "overcharged rounds pierce")
	await wait_seconds(0.2)
	player.weapon.try_fire()
	player.weapon.request_reload()
	await wait_seconds(0.33)
	player.weapon.request_reload()
	check(player.weapon.is_jammed(), "early press jams")
	EventBus.active_reload_triggered.disconnect(on_reload)
	check_eq(results, [&"hit", &"miss"] as Array[StringName], "reload results")


# --- Director ---

func test_stress_formula() -> void:
	var director := AIDirector.new()
	add_child(director)
	check_near(director.evaluate_stress(1.0, 0.0, 0.0, 1.0), 0.0, "calm")
	check_near(director.evaluate_stress(0.0, 1.0, 1.0, 0.0), 1.0, "overwhelmed")
	check_near(director.evaluate_stress(0.5, 0.0, 0.4, 1.0), 0.275, "weighted mix")


func test_pacing_cycle() -> void:
	spawn_player(Vector2(896, 576)).max_hp = 100.0
	var director := _director()
	director.build_up_duration = 1.0
	director.relax_duration = 0.5
	director.horde_interval = 0.2
	var states: Array[StringName] = []
	var on_state := func(state: StringName, _stress: float) -> void: states.append(state)
	EventBus.director_state_changed.connect(on_state)
	await wait_seconds(1.2)
	check_eq(director.current_state, AIDirector.PacingState.PEAK_HORDE, "build-up leads to a horde")
	await wait_seconds(3.0)
	EventBus.director_state_changed.disconnect(on_state)
	check_eq(states.slice(0, 3), [&"PEAK_HORDE", &"RELAX", &"BUILD_UP"] as Array[StringName], "full cycle order")
	check(get_tree().get_node_count_in_group(EnemyBase.GROUP_NAME) >= 6, "horde actually spawned")


func test_high_stress_blocks_and_ends_hordes() -> void:
	var director := _director()
	director.build_up_duration = 0.1
	director.stress_score = 0.75
	await wait_seconds(0.4)
	check_eq(director.current_state, AIDirector.PacingState.BUILD_UP, "no horde above 0.70 stress")
	director.stress_score = 0.2
	await wait_seconds(0.1)
	check_eq(director.current_state, AIDirector.PacingState.PEAK_HORDE, "horde once stress drops")
	director.stress_score = 0.9
	await wait_physics(3)
	check_eq(director.current_state, AIDirector.PacingState.RELAX, "above 0.85 stress forces a breather")


func test_special_selection_counters_behavior() -> void:
	var director := _director()
	var cases: Dictionary = {
		&"spitter": {"is_camping": true},
		&"bulwark": {"is_camping": true, "holding_chokepoint": true},
		&"pouncer": {"is_kiting_fast": true},
	}
	for expected: StringName in cases:
		director.stress_score = 0.1
		var hits: int = 0
		for _i: int in 300:
			if director.select_special_archetype(cases[expected]) == expected:
				hits += 1
		check(hits > 200, "%s dominates its counter case (%d/300)" % [expected, hits])


func test_telemetry_detects_camping_and_kiting() -> void:
	var camping := PlayerTelemetry.new()
	var kiting := PlayerTelemetry.new()
	for i: int in 14:
		camping.advance(0.5)
		camping.record_position(Vector2(float(i % 2) * 60.0, 0.0))
		kiting.advance(0.5)
		kiting.record_position(Vector2(float(i) * 120.0, 0.0))
	check(camping.build_snapshot(false)["is_camping"], "small movements count as camping")
	check(not camping.build_snapshot(false)["is_kiting_fast"], "camper is not kiting")
	check(kiting.build_snapshot(false)["is_kiting_fast"], "240 px/s counts as kiting")
	check(not kiting.build_snapshot(false)["is_camping"], "kiter is not camping")


func test_special_cap_is_respected() -> void:
	spawn_player(Vector2(896, 576))
	var director := _director()
	director.special_chance = 1.0
	director.threat_budget = 2000.0
	director.horde_interval = 0.05
	director.build_up_duration = 0.0
	var worst: int = 0
	for _i: int in 90:
		await wait_physics()
		worst = maxi(worst, director._count_specials())
	check_eq(worst, 2, "floor 1 allows exactly 2 simultaneous Specials")


# --- Reload on attack ---

func _press(action: StringName) -> void:
	Input.action_press(action)
	await wait_physics(2)
	Input.action_release(action)
	await wait_physics(1)


func test_attack_button_hits_active_reload() -> void:
	var player := spawn_player()
	await wait_physics(2)
	var weapon := player.weapon
	weapon._current_ammo = 5
	weapon.request_reload()
	await wait_seconds(0.1)
	await _press(&"fire")
	check(weapon.is_reloading() and not weapon.is_jammed(), "a leftover tap early in the reload is ignored")
	await wait_until(func() -> bool: return weapon._reload_elapsed >= 0.48, 1.0)
	await _press(&"fire")
	check(weapon.is_overcharged() and not weapon.is_reloading(), "attack in the sweet spot overcharges")
	await wait_seconds(0.2)

	weapon._current_ammo = 5
	weapon.request_reload()
	await wait_until(func() -> bool: return weapon._reload_elapsed >= 0.75, 1.0)
	await _press(&"fire")
	check(weapon.is_jammed(), "a late attack click still jams")


func test_holding_attack_never_jams() -> void:
	var player := spawn_player()
	await wait_physics(2)
	player.weapon._current_ammo = 1
	var results: Array[StringName] = []
	var on_reload := func(result: StringName) -> void: results.append(result)
	EventBus.active_reload_triggered.connect(on_reload)
	Input.action_press(&"fire")
	await wait_seconds(1.5)
	Input.action_release(&"fire")
	EventBus.active_reload_triggered.disconnect(on_reload)
	check_eq(results, [&"normal"] as Array[StringName], "holding fire through a reload is a normal reload")


func test_landed_reload_pushes_nearby_enemies_back() -> void:
	var player := spawn_player()
	var ring: Array[EnemyBase] = []
	for i: int in 6:
		var enemy := spawn(SWARMER, Vector2.from_angle(i * TAU / 6.0) * 40.0) as EnemyBase
		enemy.move_speed = 0.0
		ring.append(enemy)
	var far := spawn(SWARMER, Vector2(200, 0)) as EnemyBase
	far.move_speed = 0.0
	await wait_physics(2)
	EventBus.active_reload_triggered.emit(&"miss")
	check(ring[0].knocked_timer <= 0.0, "a miss pushes nobody")
	EventBus.active_reload_triggered.emit(&"hit")
	check(far.knocked_timer <= 0.0, "an enemy out of reach is not pushed")
	await wait_seconds(0.55)
	for enemy: EnemyBase in ring:
		check_near(enemy.global_position.length(), 170.0, "pushed about 130px outward", 12.0)
	check_near(ring[0].current_hp, ring[0].max_hp, "the push deals no damage")


func test_reload_streak_strengthens_overcharge_and_shockwave() -> void:
	var player := spawn_player()
	var edge := spawn(SWARMER, Vector2(195, 0)) as EnemyBase
	edge.move_speed = 0.0
	await wait_physics(2)
	var weapon := player.weapon
	var damages: Array[float] = []
	for i: int in 6:
		weapon._start_reload()
		weapon._reload_elapsed = 0.5
		if i == 5:
			check(edge.knocked_timer <= 0.0, "a short streak does not reach 195px")
			player._shockwave_cooldown_timer = 0.0
		weapon.request_reload()
		damages.append(snappedf(weapon.get_effective_damage(), 0.01))
	for i: int in damages.size():
		check_near(damages[i], 18.0 * (1.0 + 0.15 * mini(i, 4)), "overcharged damage grows, then caps at five in a row", 0.02)
	check(edge.knocked_timer > 0.0, "a full streak does")
	weapon._overcharge_timer = 0.0
	check_near(weapon.get_effective_damage(), 18.0, "normal rounds never get the bonus")
	weapon._overcharge_timer = 3.0
	EventBus.active_reload_triggered.emit(&"miss")
	check_near(weapon.get_effective_damage(), 18.0, "a miss ends it")


func test_shockwave_cannot_be_spammed() -> void:
	spawn_player()
	var enemy := spawn(SWARMER, Vector2(40, 0)) as EnemyBase
	enemy.move_speed = 0.0
	await wait_physics(2)
	EventBus.active_reload_triggered.emit(&"hit")
	enemy.knocked_timer = 0.0
	enemy.global_position = Vector2(40, 0)
	EventBus.active_reload_triggered.emit(&"hit")
	check(enemy.knocked_timer <= 0.0, "a second one right after does nothing")
	await wait_seconds(Player.SHOCKWAVE_COOLDOWN + 0.05)
	enemy.global_position = Vector2(40, 0)
	EventBus.active_reload_triggered.emit(&"hit")
	check(enemy.knocked_timer > 0.0, "it is ready again by the next magazine")


func test_impact_frames_are_rate_limited_and_optional() -> void:
	JuiceManager._impact_last_usec = -JuiceManager.IMPACT_MIN_INTERVAL_USEC
	JuiceManager.trigger_impact_frame(Vector2.ZERO, 2)
	check(JuiceManager._impact_rect.visible, "first impact frame shows")
	var started: int = JuiceManager._impact_start_usec
	JuiceManager.trigger_impact_frame(Vector2.ZERO, 2)
	check_eq(JuiceManager._impact_start_usec, started, "a second one right after is dropped")
	GameSettings.screen_flashes_enabled = false
	JuiceManager._impact_last_usec = -JuiceManager.IMPACT_MIN_INTERVAL_USEC
	JuiceManager.trigger_impact_frame(Vector2.ZERO, 2)
	check_eq(JuiceManager._impact_start_usec, started, "disabled by the accessibility option")
	GameSettings.screen_flashes_enabled = true


func test_reload_pressed_as_the_mag_runs_dry_does_not_jam() -> void:
	var player := spawn_player()
	await wait_physics(2)
	var weapon := player.weapon
	weapon._current_ammo = 1
	weapon.try_fire()
	check(weapon.is_reloading(), "the empty gun reloads by itself")
	await wait_seconds(0.15)
	await _press(&"reload")
	check(not weapon.is_jammed(), "pressing Reload at the same moment is ignored")
	await wait_until(func() -> bool: return weapon._reload_elapsed >= 0.48, 1.0)
	await _press(&"reload")
	check(weapon.is_overcharged(), "the sweet spot is still available afterwards")
	weapon.try_fire()
	weapon.request_reload()
	check(not weapon.is_reloading(), "a double press does not restart the reload")


func test_sweet_spot_edges_are_forgiving() -> void:
	var player := spawn_player()
	await wait_physics(2)
	var weapon := player.weapon
	for elapsed: float in [0.39, 0.65]:
		weapon._overcharge_timer = 0.0
		weapon._start_reload()
		weapon._reload_elapsed = elapsed
		weapon.request_reload()
		check(weapon.is_overcharged(), "%.2fs counts as a hit" % elapsed)
	for elapsed: float in [0.36, 0.68]:
		weapon._start_reload()
		weapon._reload_elapsed = elapsed
		weapon.request_reload()
		check(weapon.is_jammed(), "%.2fs still jams" % elapsed)


func test_reload_bar_stays_on_screen() -> void:
	var reticle := spawn("res://scenes/ui/reticle.tscn") as Reticle
	spawn_player()
	await wait_physics(3)
	var view: Vector2 = reticle._canvas.get_viewport_rect().size
	for corner: Vector2 in [Vector2.ZERO, Vector2(view.x, 0.0), Vector2(0.0, view.y), view]:
		var bar := Rect2(reticle._place_bar(corner) - Reticle.BAR_SIZE * 0.5, Reticle.BAR_SIZE)
		check(Rect2(Vector2.ZERO, view).encloses(bar), "bar fits with the ship at %s" % corner)


func test_browser_mouse_events_do_not_break_touch() -> void:
	var player := spawn_player()
	var touch := spawn("res://scenes/ui/touch_controls.tscn") as TouchControls
	await wait_physics(2)
	var ammo: int = player.weapon.get_current_ammo()

	# The move thumb lands. Godot also reports it as the left mouse button.
	var down := InputEventScreenTouch.new()
	down.pressed = true
	down.index = 0
	down.position = touch.get_left_stick_rest_center()
	touch._input(down)
	Input.action_press(&"fire")
	await wait_seconds(0.3)
	Input.action_release(&"fire")
	check_eq(player.weapon.get_current_ammo(), ammo, "moving does not fire the gun")

	# Both thumbs work. Browsers also send a mouse move that looks real.
	var attack := InputEventScreenTouch.new()
	attack.pressed = true
	attack.index = 1
	attack.position = touch.get_button_center(&"attack")
	touch._input(attack)
	var mouse := InputEventMouseMotion.new()
	mouse.device = 32
	touch._input(mouse)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = down.position + Vector2(0.0, -touch.get_stick_radius())
	touch._input(drag)
	await wait_seconds(0.3)
	check(touch.is_touch_visible() and touch.is_virtual_firing(), "the controls keep hold of both thumbs")
	check(player.aim_direction.dot(Vector2.UP) > 0.99, "the gun follows the stick, not the finger position")
	check(player.weapon.get_current_ammo() < ammo, "Attack fires")

	# Both thumbs up and a pause: now it really is a mouse.
	for index: int in 2:
		var up := InputEventScreenTouch.new()
		up.index = index
		touch._input(up)
	TouchInput._last_touch_ms -= TouchInput.SETTLE_MS
	touch._input(mouse)
	check(not touch.is_touch_visible() and not TouchInput.active, "a real mouse hides the touch controls")


func test_attack_press_hits_active_reload_and_never_jams() -> void:
	var player := spawn_player()
	var touch := spawn("res://scenes/ui/touch_controls.tscn") as TouchControls
	await wait_physics(2)
	var weapon := player.weapon
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	tap.position = touch.get_button_center(&"attack")
	var lift := InputEventScreenTouch.new()
	for elapsed: float in [0.1, 0.35, 0.5]:
		weapon._overcharge_timer = 0.0
		weapon._start_reload()
		weapon._reload_elapsed = elapsed
		touch._input(tap)
		touch._input(lift)
		check(not weapon.is_jammed(), "a tap at %.2fs never jams" % elapsed)
		check_eq(weapon.is_overcharged(), elapsed == 0.5, "a tap at %.2fs only hits inside the sweet spot" % elapsed)
		check_eq(weapon.can_attempt_active_reload(), elapsed == 0.1, "only a leftover tap at %.2fs keeps the chance" % elapsed)


func test_touch_buttons_are_big_and_do_not_overlap() -> void:
	var touch := spawn("res://scenes/ui/touch_controls.tscn") as TouchControls
	var ids: Array[StringName] = [&"attack", &"reload"]
	for i: int in ids.size():
		for j: int in range(i + 1, ids.size()):
			var gap: float = touch.get_button_center(ids[i]).distance_to(touch.get_button_center(ids[j]))
			gap -= float(touch._button_hit_radii[ids[i]]) + float(touch._button_hit_radii[ids[j]])
			check(gap > 0.0, "%s and %s do not overlap" % [ids[i], ids[j]])


func test_menu_fits_on_screen() -> void:
	var menu := spawn("res://scenes/ui/main_menu.tscn") as MainMenu
	await wait_physics(3)
	var column: Rect2 = (menu.get_node("Center/Column") as Control).get_global_rect()
	check(column.position.y >= 0.0 and column.end.y <= menu.size.y, "title and every button fit (%s in %s)" % [column, menu.size])
	check(not (menu.get_node("Center/Column/Title") as Label).text.contains("\r"), "the title has no stray line break")


func test_attack_drag_shoots_one_way_while_moving_another() -> void:
	var player := spawn_player()
	var touch := spawn("res://scenes/ui/touch_controls.tscn") as TouchControls
	touch.set_touch_visible(true)
	await wait_physics(2)
	var ammo: int = player.weapon.get_current_ammo()
	var thumb := InputEventScreenTouch.new()
	thumb.pressed = true
	thumb.position = touch.get_left_stick_rest_center()
	touch._input(thumb)
	var drag := InputEventScreenDrag.new()
	drag.position = thumb.position + Vector2(-touch.get_stick_radius(), 0.0)
	touch._input(drag)
	await wait_physics(2)
	check(player.aim_direction.dot(Vector2.LEFT) > 0.99, "the ship faces where it moves")
	check_eq(player.weapon.get_current_ammo(), ammo, "moving does not fire")

	var attack := InputEventScreenTouch.new()
	attack.pressed = true
	attack.index = 1
	attack.position = touch.get_button_center(&"attack")
	touch._input(attack)
	await wait_seconds(0.2)
	check(player.weapon.get_current_ammo() < ammo, "a plain press fires")
	check(player.aim_direction.dot(Vector2.LEFT) > 0.99, "and does not turn the ship")

	var slide := InputEventScreenDrag.new()
	slide.index = 1
	slide.position = attack.position + Vector2(40.0, 0.0)
	touch._input(slide)
	touch._input(drag)
	await wait_physics(3)
	check(player.aim_direction.dot(Vector2.RIGHT) > 0.99, "dragging Attack shoots behind")
	check(player.velocity.x < 0.0, "while the ship keeps backing away")

	attack.pressed = false
	touch._input(attack)
	await wait_physics(2)
	check(player.aim_direction.dot(Vector2.LEFT) > 0.99, "after Attack the ship faces its movement again")
	thumb.pressed = false
	touch._input(thumb)
	await wait_physics(2)
	check(player.aim_direction.dot(Vector2.LEFT) > 0.99, "and keeps that facing at rest")


func test_results_screen_receives_taps_after_death() -> void:
	var player := spawn_player()
	var touch := spawn("res://scenes/ui/touch_controls.tscn") as TouchControls
	touch.set_touch_visible(true)
	await wait_physics(2)
	EventBus.player_died.emit()
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	tap.position = touch.get_left_stick_rest_center()
	touch._input(tap)
	check(not touch.is_touch_visible() and touch._move_touch_id == -1, "the sticks ignore taps after death")
	EventBus.run_started.emit(1, false)
	check(touch.is_touch_visible(), "the controls return on retry")
	touch._input(tap)
	check(touch._move_touch_id != -1, "and work again")
	check(player != null, "player alive in scene")


func test_touch_camera_keeps_the_ship_centered_at_the_walls() -> void:
	var main := spawn("res://scenes/main.tscn") as Node2D
	RunState.start_new_run(5, false)
	await wait_physics(3)
	var player := main.get_node("Player") as Player
	var camera := main.get_node("Camera2D") as Camera2D
	for touch: bool in [true, false]:
		TouchInput.active = touch
		player.global_position = Vector2(1700, 1060)
		await wait_physics(3)
		camera.reset_smoothing()
		camera.force_update_scroll()
		var drift: float = camera.get_screen_center_position().distance_to(player.global_position)
		check((drift < 20.0) == touch, "touch=%s: ship is %.0fpx from the center" % [touch, drift])
	TouchInput.reset()


func test_everything_that_breaks_leaves_debris() -> void:
	var scenes: Dictionary = {
		"res://scenes/enemies/swarmer.tscn": 3,
		"res://scenes/enemies/pouncer.tscn": 6,
		"res://scenes/enemies/spitter.tscn": 12,
		"res://scenes/enemies/bulwark.tscn": 16,
		"res://scenes/arena/hazard_node.tscn": 12,
		"res://scenes/arena/destructible_cover.tscn": 8,
	}
	for path: String in scenes:
		JuiceManager._clear_world_fx()
		var target: Node = spawn(path)
		await wait_physics(2)
		target.call(&"take_damage", 9999.0, Vector2.RIGHT)
		await wait_seconds(0.8)
		check_eq(JuiceManager._debris_points.size() / 3, scenes[path], "%s leaves its pieces on the floor" % path.get_file())


# --- Reactions ---

func test_losing_an_armor_segment_throws_enemies_back() -> void:
	var player := spawn_player()
	var near := spawn(SWARMER, Vector2(120, 0)) as EnemyBase
	near.move_speed = 0.0
	await wait_physics(2)
	player.take_damage(20.0, Vector2(50, 0))
	check(near.knocked_timer <= 0.0, "a hit inside a segment does nothing")
	player.take_damage(10.0, Vector2(50, 0))
	check(near.knocked_timer > 0.0, "breaking a segment releases the wave")
	check(not near.can_deal_damage(), "thrown enemies can't bite")
	await wait_seconds(0.8)
	check(near.global_position.x > 240.0, "it is thrown far back (x=%.0f)" % near.global_position.x)
	near.knocked_timer = 0.0
	player.current_hp = 10.0
	player.take_damage(10.0, Vector2.ZERO)
	check(near.knocked_timer <= 0.0, "dying does not release one")


func test_where_a_shot_lands_decides_the_reaction() -> void:
	var results: Dictionary = {}
	for offset: float in [0.0, 9.0, -9.0]:
		var enemy := spawn(SWARMER, Vector2(300, 400)) as EnemyBase
		enemy.max_hp = 500.0
		enemy.current_hp = 500.0
		enemy.move_speed = 0.0
		await wait_physics(2)
		_fire(Vector2(200, 400.0 - offset), Vector2.RIGHT)
		await wait_seconds(0.2)
		results[offset] = [enemy.stun_timer > 0.0, enemy.global_position - Vector2(300, 400)]
		enemy.queue_free()
		await wait_physics(2)
	check(not results[0.0][0] and results[0.0][1].x > 3.0 and absf(results[0.0][1].y) < 1.0, "a square hit drives it straight back: %s" % [results[0.0]])
	check(results[9.0][0] and results[9.0][1].y > 3.0, "clipping its top throws it down: %s" % [results[9.0]])
	check(results[-9.0][0] and results[-9.0][1].y < -3.0, "clipping its bottom throws it up: %s" % [results[-9.0]])


func test_a_shot_body_bowls_over_the_ones_behind() -> void:
	var victim := spawn(SWARMER, Vector2(300, 0)) as EnemyBase
	var behind := spawn(SWARMER, Vector2(340, 4)) as EnemyBase
	var beside := spawn(SWARMER, Vector2(300, 45)) as EnemyBase
	for enemy: EnemyBase in [victim, behind, beside]:
		enemy.move_speed = 0.0
	await wait_physics(2)
	_fire(Vector2(200, 0), Vector2.RIGHT, 99.0)
	await wait_seconds(0.2)
	check(behind.stun_timer > 0.0 and behind.current_hp == behind.max_hp, "the one behind falls over unharmed")
	check(beside.stun_timer <= 0.0, "the one beside keeps its feet")


func test_thrown_into_a_wall_is_stunned() -> void:
	var wall := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	(shape.shape as RectangleShape2D).size = Vector2(40, 200)
	wall.add_child(shape)
	wall.position = Vector2(100, 0)
	add_child(wall)
	var enemy := spawn(SWARMER) as EnemyBase
	enemy.move_speed = 0.0
	await wait_physics(2)
	enemy.apply_knockback(Vector2(600, 0))
	check(await wait_until(func() -> bool: return enemy.stun_timer > 0.5, 0.5), "it lies stunned at the wall")


func test_pouncer_can_be_shot_out_of_its_lunge() -> void:
	var tricks: Array[StringName] = []
	var on_trick := func(kind: StringName, _at: Vector2) -> void: tricks.append(kind)
	EventBus.trick_shot.connect(on_trick)
	var player := spawn_player()
	var pouncer := spawn(POUNCER, Vector2(200, 0)) as Pouncer
	var bystander := spawn(SWARMER, Vector2(120, 0)) as EnemyBase
	bystander.move_speed = 0.0
	pouncer.receive_shot(Vector2.RIGHT, pouncer.global_position)
	pouncer.receive_shot(Vector2.RIGHT, pouncer.global_position)
	check(tricks.is_empty(), "shots before the lunge don't count")
	check(await wait_until(func() -> bool: return pouncer._state == Pouncer.State.LUNGE, 3.0), "it lunges")
	pouncer.receive_shot(Vector2.RIGHT, pouncer.global_position)
	pouncer.receive_shot(Vector2.RIGHT, pouncer.global_position)
	check_eq(tricks, [&"swat"] as Array[StringName], "two shots in the air bring it down")
	await wait_seconds(0.25)
	check(bystander.stun_timer > 0.0, "it mows down a Swarmer in its path")
	check_near(player.current_hp, player.max_hp, "and hurts nobody")
	pouncer._enter_state(Pouncer.State.LUNGE)
	pouncer.take_damage(999.0, Vector2.RIGHT)
	check(tricks.has(&"midair_kill"), "a kill in the air is called out")
	EventBus.trick_shot.disconnect(on_trick)


func test_spitter_bursts_when_killed_while_charging() -> void:
	for charging: bool in [false, true]:
		var spitter := spawn(SPITTER, Vector2(400, 0)) as Spitter
		var neighbor := spawn(SWARMER, Vector2(460, 0)) as EnemyBase
		await wait_physics(2)
		if charging:
			spitter._enter_state(Spitter.State.CHARGE)
		spitter.take_damage(999.0, Vector2.RIGHT)
		check_eq(neighbor.is_dead, charging, "its full sac takes the neighbor along")
		if not charging:
			neighbor.queue_free()
		await wait_physics(2)


func test_bulwark_plate_breaks_and_it_charges() -> void:
	var bulwark := spawn(BULWARK) as Bulwark
	bulwark.facing = Vector2.RIGHT
	await wait_physics(1)
	for i: int in Bulwark.PLATE_HITS - 1:
		bulwark.on_shot_deflected(Vector2.LEFT)
	check_near(bulwark.get_hit_multiplier(Vector2.LEFT), 0.0, "a cracked plate still holds")
	check((bulwark._cracks[2] as CanvasItem).visible, "and shows its cracks")
	bulwark.on_shot_deflected(Vector2.LEFT)
	check_near(bulwark.get_hit_multiplier(Vector2.LEFT), 1.0, "a broken one does not")
	check(bulwark.stun_timer > 1.0, "breaking it staggers the Bulwark")


func test_horde_routs_and_comes_back() -> void:
	spawn_player()
	add_child(HordeMorale.new())
	var special := spawn(SPITTER, Vector2(200, 0)) as EnemyBase
	var swarmer := spawn(SWARMER, Vector2(150, 0)) as Swarmer
	await wait_physics(2)
	special.take_damage(999.0, Vector2.RIGHT)
	check(swarmer.panic_timer > 0.0, "a fallen Special scares the Swarmers")
	await wait_seconds(0.8)
	check(swarmer.global_position.length() > 230.0, "they run away (%.0fpx)" % swarmer.global_position.length())
	await wait_seconds(0.5)
	var farthest: float = swarmer.global_position.length()
	await wait_seconds(0.5)
	check(swarmer.global_position.length() < farthest, "then come back")
