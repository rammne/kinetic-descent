extends TestSuite
## Aim assist, fairness, difficulty ramp, scoring, leaderboard and restart (#20, #21, #23).

const SCENES: Dictionary = {
	&"swarmer": "res://scenes/enemies/swarmer.tscn",
	&"pouncer": "res://scenes/enemies/pouncer.tscn",
	&"spitter": "res://scenes/enemies/spitter.tscn",
	&"bulwark": "res://scenes/enemies/bulwark.tscn",
}


func _use_scratch_leaderboard() -> void:
	LeaderboardService.save_path = "user://test_leaderboard_%d.json" % OS.get_process_id()
	for suffix: String in ["", ".bak"]:
		if FileAccess.file_exists(LeaderboardService.save_path + suffix):
			DirAccess.remove_absolute(LeaderboardService.save_path + suffix)


func _fetch(mode: StringName, limit: int = 10) -> Array[Dictionary]:
	LeaderboardService.fetch_top_scores(mode, limit)
	var result: Array = await LeaderboardService.scores_fetched
	return result[1]


# --- #20 ---

func test_aim_assist_is_touch_only_and_narrow() -> void:
	var player := spawn_player()
	var enemy := spawn(SCENES[&"swarmer"], Vector2(400, 0).rotated(deg_to_rad(5.0))) as EnemyBase
	enemy.set_physics_process(false)
	await wait_physics(3)
	check_near(rad_to_deg(player.aim_direction.angle()), 5.0, "snaps to an enemy 5 degrees off", 0.05)
	enemy.position = Vector2(400, 0).rotated(deg_to_rad(8.0))
	await wait_physics(2)
	check_near(player.aim_direction.angle(), 0.0, "ignores an enemy 8 degrees off")
	enemy.position = Vector2(400, 0).rotated(deg_to_rad(5.0))
	GameSettings.aim_assist_enabled = false
	await wait_physics(2)
	check_near(player.aim_direction.angle(), 0.0, "off when disabled")
	GameSettings.aim_assist_enabled = true
	# The headless cursor rests at the origin, so aim at it from the right with an enemy 5 degrees off.
	player.global_position = Vector2(500, 0)
	enemy.position = player.global_position + Vector2(-400, 0).rotated(deg_to_rad(5.0))
	player.set_virtual_aim_direction(Vector2.ZERO)
	await wait_physics(2)
	var to_mouse: Vector2 = player.global_position.direction_to(player.get_global_mouse_position())
	check(player.aim_direction.is_equal_approx(to_mouse), "mouse aim is never adjusted")


# --- #21 ---

func test_no_damage_within_spawn_grace() -> void:
	for archetype: StringName in SCENES:
		var player := spawn_player()
		spawn(SCENES[archetype], Vector2(40, 0))
		await wait_seconds(0.78)
		check_near(player.current_hp, 100.0, "%s is harmless for 0.8s" % archetype)
		await cleanup()


func test_spitter_waits_until_visible() -> void:
	spawn_player()
	var spitter := spawn(SCENES[&"spitter"], Vector2(0, 380)) as Spitter
	check(not spitter.is_in_player_view(Vector2.ZERO), "starts below the screen")
	var fired_hidden: Array[bool] = []
	var on_telegraph := func(enemy: Node, _type: StringName, _duration: float) -> void:
		fired_hidden.append(not (enemy as EnemyBase).is_in_player_view(Vector2.ZERO))
	EventBus.enemy_telegraph_started.connect(on_telegraph)
	await wait_seconds(3.0)
	EventBus.enemy_telegraph_started.disconnect(on_telegraph)
	check_eq(fired_hidden, [false] as Array[bool], "closes in, then attacks on-screen")


func test_floor_ramp_is_monotonic() -> void:
	var threat: Array[float] = []
	var floors: Array[int] = [1, 2, 3, 4, 5, 7, 10]
	for floor_index: int in floors:
		var total: Array[float] = [0.0]
		var on_spawn := func(enemy: Node, archetype: StringName) -> void:
			total[0] += AIDirector.THREAT_COSTS[archetype] * RunState.get_enemy_hp_multiplier(floor_index)
			enemy.queue_free()
		EventBus.enemy_spawned.connect(on_spawn)
		var director := AIDirector.new()
		add_child(director)
		director.configure_for_floor(ArenaGenerator.generate_layout(9, floor_index), floor_index, RunState.make_stream_rng(9, floor_index))
		await wait_seconds(40.0)
		EventBus.enemy_spawned.disconnect(on_spawn)
		threat.append(total[0])
		await cleanup()
	print("          threat per 40s on floors 1/2/3/4/5/7/10: ", threat)
	for i: int in range(1, threat.size()):
		check(threat[i] > threat[i - 1] * 1.15, "each step is clearly harder")
		var per_floor: float = pow(threat[i] / threat[i - 1], 1.0 / float(floors[i] - floors[i - 1]))
		check(per_floor < 2.0, "no floor is a wall (x%.2f at floor %d)" % [per_floor, floors[i]])


# --- #23 ---

func test_score_formula() -> void:
	var score := ScoreSystem.new()
	add_child(score)
	check_eq(ScoreSystem.kill_points(75, 3.0, 1.5), 338, "base x overdrive x floor")
	RunState.overdrive_multiplier = 2.0
	RunState.floor_index = 3
	EventBus.enemy_died.emit(null, &"swarmer", Vector2.ZERO, 10)
	check_eq(RunState.score, 30, "swarmer 10 x 2.0 x 1.5")
	EventBus.active_reload_triggered.emit(&"hit")
	EventBus.active_reload_triggered.emit(&"normal")
	check_eq(RunState.score, 80, "only a sweet-spot reload gives +50")
	EventBus.objective_completed.emit(&"charge_beacon")
	check_eq(RunState.score, 830, "objective +500 x 1.5")


func test_reload_streak_counts_hits_in_a_row() -> void:
	var score := ScoreSystem.new()
	add_child(score)
	for result: StringName in [&"hit", &"hit", &"normal", &"hit"]:
		EventBus.active_reload_triggered.emit(result)
	check_eq(RunState.reload_streak, 1, "a normal reload ends the streak")
	check_eq(score.build_summary()["best_reload_streak"], 2, "the best streak is kept")


func test_leaderboard_sorts_persists_and_ranks() -> void:
	_use_scratch_leaderboard()
	for points: int in [100, 300, 200]:
		LeaderboardService.submit_score(&"endless", {"score": points, "floor": 1, "kills": 2, "best_reload_streak": 0, "seed": 9})
	await wait_physics(2)
	LeaderboardService.submit_score(&"endless", {"score": 250, "floor": 2, "kills": 5, "best_reload_streak": 1, "seed": 9})
	var submitted: Array = await LeaderboardService.score_submitted
	check_eq(submitted[1]["rank"], 2, "rank reported")
	var entries: Array[Dictionary] = await _fetch(&"endless")
	check_eq(entries.map(func(e: Dictionary) -> Variant: return e["score"]), [300, 250, 200, 100], "sorted, integers survive JSON")
	check_eq((await _fetch(&"endless", 2)).size(), 2, "limit respected")
	check_eq((await _fetch(&"daily")).size(), 0, "modes are separate")


func test_daily_board_only_shows_today() -> void:
	_use_scratch_leaderboard()
	LeaderboardService.submit_score(&"daily", {"score": 900, "floor": 1, "kills": 0, "best_reload_streak": 0, "seed": 20200101})
	await LeaderboardService.score_submitted
	LeaderboardService.submit_score(&"daily", {"score": 50, "floor": 1, "kills": 0, "best_reload_streak": 0, "seed": RunState.get_daily_seed_from_utc()})
	var submitted: Array = await LeaderboardService.score_submitted
	check_eq(submitted[1]["rank"], 1, "old days do not push today's rank down")
	check_eq((await _fetch(&"daily")).size(), 1, "only today's seed is listed")


func test_corrupt_leaderboard_is_backed_up() -> void:
	_use_scratch_leaderboard()
	var file := FileAccess.open(LeaderboardService.save_path, FileAccess.WRITE)
	file.store_string("{not json")
	file.close()
	check_eq((await _fetch(&"endless")).size(), 0, "starts empty")
	check(FileAccess.file_exists(LeaderboardService.save_path + ".bak"), "bad file is kept as .bak")


func test_death_and_instant_restart() -> void:
	_use_scratch_leaderboard()
	var main: Node = spawn("res://scenes/main.tscn")
	var player := main.get_node("Player") as Player
	var game_over := main.get_node("GameOver") as GameOver
	await wait_seconds(0.3)
	EventBus.overclock_selected.emit(KineticOverclock.new())
	EventBus.enemy_died.emit(null, &"swarmer", Vector2.ZERO, 10)
	player.take_damage(999.0)
	check(player.is_dead, "player died")
	check(await wait_until(func() -> bool: return game_over.visible, 2.0), "game over appears")
	check_eq((await _fetch(&"endless")).size(), 1, "score saved")
	game_over._retry()
	await wait_seconds(0.3)
	check(not game_over.visible and not player.is_dead, "retry returns to play")
	check_near(player.current_hp, 100.0, "full HP")
	check_eq([RunState.score, RunState.floor_index, RunState.active_overclocks.size()], [0, 1, 0], "run state reset")
	check_near(player.weapon.get_effective_fire_rate(), 8.5, "Overclocks removed")
	check_eq(player.weapon.get_current_ammo(), 24, "full magazine")
	check((main.get_node("AIDirector") as AIDirector)._active, "Director running again")


func test_menu_screens_load() -> void:
	_use_scratch_leaderboard()
	var menu := spawn("res://scenes/ui/main_menu.tscn") as MainMenu
	check(menu._buttons.get_child_count() >= 4, "menu buttons built")
	menu._leaderboard.open()
	await wait_physics(3)
	check(menu._leaderboard.visible and menu._leaderboard._grid.get_child_count() > 0, "leaderboard opens from the menu")
