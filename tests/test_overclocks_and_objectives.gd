extends TestSuite
## Overclock hooks, every mod, objectives and the descent loop (#15, #16, #17, #18).

const SWARMER: String = "res://scenes/enemies/swarmer.tscn"
const BULWARK: String = "res://scenes/enemies/bulwark.tscn"


## Swarmers here keep a round 28 HP, so retuning the horde never breaks an Overclock's own test.
func _frozen_enemy(scene: String, at: Vector2, hp_scale: float = 10.0) -> EnemyBase:
	var enemy := spawn(scene, at) as EnemyBase
	enemy.set_physics_process(false)
	if scene == SWARMER:
		enemy.base_hp = 28.0
	enemy.apply_floor_scaling(hp_scale)
	return enemy


func _equip(mods: Array) -> void:
	for mod: OverclockResource in mods:
		EventBus.overclock_selected.emit(mod)


func test_passive_modifiers_stack() -> void:
	var player := spawn_player()
	await wait_physics(2)
	var extra := OverclockResource.new()
	extra.id = &"test_mod"
	extra.fire_rate_multiplier = 1.5
	extra.bonus_pierce = 2
	extra.active_reload_sweet_spot_scale = 0.5
	_equip([KineticOverclock.new(), extra])
	check_near(player.weapon.get_effective_fire_rate(), 8.5 * 1.6 * 1.5, "fire rate multiplies")
	check_eq(player.weapon.get_effective_pierce(), 3, "pierce adds")
	var window: Vector2 = player.weapon.get_effective_sweet_spot()
	check_near(window.y - window.x, 0.2 * 0.65 * 0.5, "sweet spot narrows")
	check_near((window.x + window.y) * 0.5, 0.52, "sweet spot stays centered")


func test_new_run_clears_overclocks() -> void:
	var player := spawn_player()
	await wait_physics(2)
	_equip([KineticOverclock.new()])
	RunState.start_new_run(5)
	check_near(player.weapon.get_effective_fire_rate(), 8.5, "modifiers reset")


func test_shrapnel_burst() -> void:
	spawn_player()
	var victim := _frozen_enemy(SWARMER, Vector2(200, 0))
	var behind := _frozen_enemy(SWARMER, Vector2(280, 0))
	var in_front := _frozen_enemy(SWARMER, Vector2(120, 0))
	await wait_physics(2)
	_equip([ShrapnelBurst.new()])
	victim.take_damage(9999.0, Vector2.RIGHT)
	await wait_seconds(0.15)
	check_near(behind.current_hp, 268.0, "pieces hit the enemy behind")
	check_near(in_front.current_hp, 280.0, "but not the one in front")


func test_shrapnel_topples_a_line() -> void:
	spawn_player()
	for i: int in 5:
		_frozen_enemy(SWARMER, Vector2(150 + i * 80, 0)).current_hp = 12.0
	await wait_physics(2)
	_equip([ShrapnelBurst.new()])
	(get_tree().get_first_node_in_group(EnemyBase.GROUP_NAME) as EnemyBase).take_damage(9999.0, Vector2.RIGHT)
	await wait_seconds(0.6)
	check_eq(get_tree().get_node_count_in_group(EnemyBase.GROUP_NAME), 0, "each kill throws pieces into the next")


func test_overcharged_shots_prime_volatile_shells() -> void:
	spawn_player(Vector2(-400, 0))
	var enemy := _frozen_enemy(SWARMER, Vector2.ZERO)
	await wait_physics(2)
	for overcharged: bool in [false, true]:
		var shot := spawn("res://scenes/combat/projectile.tscn", Vector2(-80, 0)) as Projectile
		shot.initialize(Vector2.RIGHT, Projectile.OwnerFaction.PLAYER, 950.0, 18.0, 0, overcharged)
		await wait_seconds(0.2)
		check_eq(enemy.overcharged_hit_timer > 0.0, overcharged, "only an overcharged hit primes (%s)" % overcharged)


func test_starburst() -> void:
	spawn_player()
	var ring: Array[EnemyBase] = []
	for i: int in 4:
		ring.append(_frozen_enemy(SWARMER, Vector2.from_angle(TAU * float(i) / 4.0) * 200.0))
	var behind := _frozen_enemy(SWARMER, Vector2(300, 0))
	await wait_physics(2)
	_equip([Starburst.new()])
	EventBus.active_reload_triggered.emit(&"miss")
	await wait_physics(2)
	check_eq(get_tree().get_node_count_in_group(Projectile.GROUP_NAME), 0, "a miss does nothing")
	EventBus.active_reload_triggered.emit(&"hit")
	await wait_physics(2)
	check_eq(get_tree().get_node_count_in_group(Projectile.GROUP_NAME), 16, "a landed reload fires 16 shots")
	await wait_seconds(0.5)
	for enemy: EnemyBase in ring:
		check_near(enemy.current_hp, 257.5, "every direction is covered")
	check_near(behind.current_hp, 257.5, "and shots pierce to the one behind")


func test_wrecking_ball_plows_and_bounces() -> void:
	spawn_player(Vector2(250, 0))
	var wall := StaticBody2D.new()
	wall.collision_layer = 1
	var box := CollisionShape2D.new()
	box.shape = RectangleShape2D.new()
	(box.shape as RectangleShape2D).size = Vector2(40, 2000)
	wall.add_child(box)
	wall.position = Vector2(520, 0)
	add_child(wall)
	var row: Array[EnemyBase] = []
	for i: int in 4:
		row.append(_frozen_enemy(SWARMER, Vector2(100 + i * 90, 0)))
	await wait_physics(2)
	_equip([WreckingBall.new()])
	for i: int in 19:
		EventBus.enemy_died.emit(null, &"swarmer", Vector2.ZERO, 5)
	await wait_physics(2)
	check_eq(get_tree().get_node_count_in_group(SpikedBall.GROUP_NAME), 0, "nothing before the 20th kill")
	EventBus.enemy_died.emit(null, &"swarmer", Vector2.ZERO, 5)
	await wait_physics(2)
	var ball := get_tree().get_first_node_in_group(SpikedBall.GROUP_NAME) as SpikedBall
	check(ball != null, "the 20th launches a ball")
	if ball == null:
		return
	var farthest: float = 0.0
	var elapsed: float = 0.0
	while is_instance_valid(ball) and elapsed < SpikedBall.LIFETIME + 0.5:
		farthest = maxf(farthest, ball.global_position.x)
		await wait_physics()
		elapsed += get_physics_process_delta_time()
	for enemy: EnemyBase in row:
		check(enemy.current_hp <= 230.0, "it plows through the whole row")
	check(farthest < 520.0, "and never leaves through the wall (got %.0f)" % farthest)
	check(not is_instance_valid(ball), "then it breaks apart")


func test_ball_kills_do_not_launch_more_balls() -> void:
	spawn_player(Vector2(-100, 0))
	_equip([WreckingBall.new()])
	var mod: WreckingBall = RunState.active_overclocks[0]
	_frozen_enemy(SWARMER, Vector2(60, 0), 1.0)
	await wait_physics(2)
	mod._launch(get_tree().get_first_node_in_group(&"player") as Player, Vector2.ZERO)
	await wait_seconds(0.5)
	check_eq(get_tree().get_node_count_in_group(EnemyBase.GROUP_NAME), 0, "the ball kills")
	check_eq(mod._kills, 0, "but its own kills do not charge the next one")


func test_chain_arc() -> void:
	var player := spawn_player(Vector2(-400, 0))
	var victim := _frozen_enemy(SWARMER, Vector2.ZERO)
	var others: Array[EnemyBase] = []
	for x: int in [40, 80, 120]:
		others.append(_frozen_enemy(SWARMER, Vector2(x, 0)))
	var second_victim := _frozen_enemy(SWARMER, Vector2(0, 60))
	await wait_physics(2)
	_equip([ChainArc.new()])
	second_victim.take_damage(9999.0)
	await wait_seconds(0.1)
	check_near(others[0].current_hp, 280.0, "no arc below 2.0x")
	player.set_overdrive(3.5)
	victim.take_damage(9999.0)
	await wait_seconds(0.1)
	check_near(others[0].current_hp, 280.0 - 10.8, "nearest takes 60% weapon damage")
	check_near(others[1].current_hp, 280.0 - 10.8, "second nearest too")
	check_near(others[2].current_hp, 280.0, "third is spared")


func test_volatile_shells_chain() -> void:
	spawn_player(Vector2(-400, 0))
	var pack: Array[EnemyBase] = []
	for i: int in 4:
		var enemy := _frozen_enemy(SWARMER, Vector2(i * 70, 0), 1.0)
		enemy.overcharged_hit_timer = 1.5
		pack.append(enemy)
	var unprimed := _frozen_enemy(SWARMER, Vector2(0, 80))
	await wait_physics(2)
	_equip([VolatileShells.new()])
	pack[0].take_damage(9999.0)
	await wait_seconds(0.5)
	var alive: int = 0
	for enemy: Variant in pack:
		if is_instance_valid(enemy):
			alive += 1
	check_eq(alive, 0, "one kill detonates the whole primed pack")
	check(unprimed.current_hp < 280.0 and not unprimed.is_dead, "bystander only takes blast damage")


func test_live_wire() -> void:
	spawn_player()
	var wired: Array[EnemyBase] = []
	for x: int in [60, 110, 160]:
		wired.append(_frozen_enemy(SWARMER, Vector2(x, 0)))
	var bulwark := _frozen_enemy(BULWARK, Vector2(0, 150), 1.0) as Bulwark
	bulwark.facing = Vector2.UP
	var unwired := _frozen_enemy(SWARMER, Vector2(260, 0))
	await wait_physics(2)
	_equip([LiveWire.new()])
	EventBus.active_reload_triggered.emit(&"hit")
	check(wired[0].wired_timer > 0.0 and is_zero_approx(unwired.wired_timer), "a landed reload wires nearby enemies")
	var shot := spawn("res://scenes/combat/projectile.tscn", Vector2(20, 0)) as Projectile
	shot.initialize(Vector2.RIGHT, Projectile.OwnerFaction.PLAYER, 950.0, 18.0)
	await wait_seconds(0.4)
	check_near(wired[0].current_hp, 262.0, "the shot itself")
	check_near(wired[1].current_hp, 271.0, "current reaches the next")
	check_near(wired[2].current_hp, 271.0, "and runs on")
	check_near(bulwark.max_hp - bulwark.current_hp, 9.0, "through a Bulwark's armor too")
	check_near(unwired.current_hp, 280.0, "unwired enemies are spared")


func test_fusion_forms_once_both_parts_are_owned() -> void:
	spawn_player()
	var formed: Array = []
	var listen := func(fusion: Dictionary, _at: Vector2) -> void: formed.append(fusion["id"])
	EventBus.overclock_fused.connect(listen)
	_equip([ChainArc.new()])
	check(not OverclockFusion.is_active(&"firestorm") and formed.is_empty(), "one part is not enough")
	_equip([Wildfire.new(), Wildfire.new()])
	check(OverclockFusion.is_active(&"firestorm"), "both parts fuse")
	check_eq(formed, [&"firestorm"], "announced once, not again on upgrades")
	EventBus.overclock_fused.disconnect(listen)
	var covered: Dictionary = {}
	for fusion: Dictionary in OverclockFusion.ALL:
		for part: StringName in fusion["parts"]:
			covered[part] = true
	for mod: OverclockResource in OverclockDB.create_all():
		check(covered.erase(mod.id), "%s belongs to a fusion" % mod.display_name)
	check(covered.is_empty(), "fusions only name real Overclocks")


func test_chain_arc_fusions() -> void:
	var player := spawn_player(Vector2(-400, 0))
	var victim := _frozen_enemy(SWARMER, Vector2.ZERO)
	var target := _frozen_enemy(SWARMER, Vector2(60, 0))
	await wait_physics(2)
	_equip([ChainArc.new(), Wildfire.new(), LiveWire.new()])
	player.set_overdrive(3.0)
	victim.take_damage(9999.0)
	await wait_seconds(0.1)
	check(target.burn_timer > 0.0, "Firestorm: the arc ignites")
	check(target.wired_timer > 0.0, "Power Grid: the arc wires")


func test_sunburst_and_storm_ball() -> void:
	var player := spawn_player()
	var near := _frozen_enemy(SWARMER, Vector2(150, 0))
	await wait_physics(2)
	_equip([Starburst.new()])
	EventBus.active_reload_triggered.emit(&"hit")
	await wait_seconds(0.3)
	check_near(near.burn_timer, 0.0, "Starburst alone does not burn")
	_equip([Wildfire.new()])
	EventBus.active_reload_triggered.emit(&"hit")
	await wait_seconds(0.3)
	check(near.burn_timer > 0.0, "Sunburst: its shots ignite")
	RunState.active_overclocks.clear()
	_equip([WreckingBall.new(), Thunderclap.new()])
	var bystander := _frozen_enemy(SWARMER, Vector2(600, 120))
	(RunState.active_overclocks[0] as WreckingBall)._launch(player, Vector2(600, 0))
	await wait_physics(3)
	check_near(bystander.current_hp, 280.0 - 10.8, "Storm Ball: it zaps enemies it has not touched")


func test_buzzsaw_and_cluster_rounds() -> void:
	spawn_player(Vector2(-400, 0))
	var victim := _frozen_enemy(SWARMER, Vector2.ZERO)
	var distant := _frozen_enemy(SWARMER, Vector2(200, 0))
	await wait_physics(2)
	_equip([ShrapnelBurst.new(), KineticOverclock.new()])
	victim.take_damage(9999.0, Vector2.RIGHT)
	await wait_seconds(0.15)
	check_near(distant.current_hp, 262.0, "Buzzsaw: further and harder")
	RunState.active_overclocks.clear()
	_equip([SplitterRounds.new(), VolatileShells.new()])
	var hunted := _frozen_enemy(SWARMER, Vector2(0, 400))
	hunted.current_hp = 5.0
	var bystander := _frozen_enemy(SWARMER, Vector2(50, 400))
	await wait_physics(2)
	var split := spawn("res://scenes/combat/projectile.tscn", Vector2(-60, 400)) as Projectile
	split.initialize(Vector2.RIGHT, Projectile.OwnerFaction.PLAYER, 950.0, 18.0)
	split.split_generation = 1
	await wait_seconds(0.25)
	check(not is_instance_valid(hunted), "split shot kills")
	check_near(bystander.current_hp, 245.0, "Cluster Rounds: a split kill explodes")


func test_every_overclock_changes_the_ship_and_its_shots() -> void:
	var player := spawn_player()
	var installed: Array = []
	var listen := func(mod: Resource, _at: Vector2) -> void: installed.append([(mod as OverclockResource).id, (mod as OverclockResource).level])
	EventBus.overclock_installed.connect(listen)
	player.weapon.try_fire()
	var plain: Projectile = get_tree().get_first_node_in_group(Projectile.GROUP_NAME)
	check_eq(plain._get_bolt_color(), Projectile.COLOR_PLAYER_NORMAL, "shots start out plain")
	check_near(plain._visual.scale.x, 1.0, "at their normal size")
	plain.free()
	_equip([ChainArc.new(), ChainArc.new(), Wildfire.new()])
	check_eq(installed, [[&"chain_arc", 1], [&"chain_arc", 2], [&"wildfire", 1]], "announced on every pick and upgrade")
	var colors: Array[Color] = []
	for i: int in 2:
		player.weapon._fire_cooldown = 0.0
		player.weapon.try_fire()
		var shot: Projectile = get_tree().get_first_node_in_group(Projectile.GROUP_NAME)
		colors.append(shot._get_trail_color())
		check_near(shot._visual.scale.x, 1.18, "bigger with three levels drafted")
		check_near(shot.damage, 18.0, "a new look never changes the damage")
		shot.free()
	check(colors[0] != colors[1], "shots take turns wearing each Overclock's color")
	EventBus.overclock_installed.disconnect(listen)


func test_chain_counter_ignores_the_gun() -> void:
	spawn_player(Vector2(-400, 0))
	var display := PowerDisplay.new()
	add_child(display)
	_equip([ChainArc.new()])
	var shot_victim := _frozen_enemy(SWARMER, Vector2.ZERO, 1.0)
	await wait_physics(2)
	shot_victim.current_hp = 5.0
	var shot := spawn("res://scenes/combat/projectile.tscn", Vector2(-60, 0)) as Projectile
	shot.initialize(Vector2.RIGHT, Projectile.OwnerFaction.PLAYER, 950.0, 18.0)
	var victim_id: int = shot_victim.get_instance_id()
	check(await wait_until(func() -> bool: return not is_instance_id_valid(victim_id), 1.0), "the shot kills")
	check_eq(display.chain, 0, "a plain shot is not a chain")
	var victims: Array[EnemyBase] = []
	for i: int in 20:
		victims.append(_frozen_enemy(SWARMER, Vector2(i * 300, 900)))
	await wait_physics(1)
	for victim: EnemyBase in victims:
		victim.take_damage(9999.0)
	check_eq(display.chain, 20, "every Overclock kill counts")
	check_eq(PowerDisplay.get_chain_tier(19), 0, "no tier yet at 19")
	check_eq(PowerDisplay.get_chain_tier(20), 1, "20 is the first tier")
	check_eq(PowerDisplay.get_chain_tier(100), 3, "100 is the last")
	await wait_seconds(PowerDisplay.CHAIN_WINDOW + 0.1)
	check_eq(display.chain, 0, "the chain ends when the kills stop")


func test_big_moments_are_paced_and_restore_the_sound() -> void:
	JuiceManager._clear_world_fx()
	JuiceManager._dim_last_usec = -JuiceManager.DIM_MIN_INTERVAL_USEC
	JuiceManager.trigger_dim(0.5, 0.1)
	check_near(JuiceManager._dim_strength, 0.5, "the arena darkens")
	JuiceManager.trigger_dim(0.9, 0.1)
	check_near(JuiceManager._dim_strength, 0.5, "a second one right after is dropped, so it cannot flicker")
	JuiceManager.trigger_dim(0.9, 0.1, true)
	check_near(JuiceManager._dim_strength, 0.9, "rare moments still go through")
	JuiceManager._clear_world_fx()
	JuiceManager._duck(-12.0)
	JuiceManager._update_duck(0.016)
	check(AudioServer.get_bus_volume_db(JuiceManager._sfx_bus_idx) < -8.0, "big hits turn the rest down")
	for i: int in 60:
		JuiceManager._update_duck(0.016)
	check_near(AudioServer.get_bus_volume_db(JuiceManager._sfx_bus_idx), 0.0, "and the sound comes back")
	for id: StringName in JuiceManager.SFX_MANIFEST:
		check_eq((JuiceManager._sfx_bank.get(id, []) as Array).size(), (JuiceManager.SFX_MANIFEST[id] as Array).size(), "every %s sound loads" % id)


func test_drafting_an_owned_overclock_upgrades_it() -> void:
	var player := spawn_player()
	await wait_physics(2)
	_equip([KineticOverclock.new(), KineticOverclock.new()])
	check_eq(RunState.active_overclocks.size(), 1, "no second copy")
	check_near(player.weapon.get_effective_fire_rate(), 8.5 * 1.8, "level II fire rate applies")
	_equip([KineticOverclock.new(), KineticOverclock.new()])
	check_near(player.weapon.get_effective_fire_rate(), 8.5 * 2.0, "levels stop at III")
	for mod: OverclockResource in OverclockDB.create_all():
		check_eq(mod.upgrade_notes.size(), 2, "%s describes both upgrades" % mod.display_name)


func test_chain_arc_level_three_jumps_onward() -> void:
	var player := spawn_player(Vector2(-900, 0))
	var victim := _frozen_enemy(SWARMER, Vector2.ZERO)
	for i: int in 3:
		_frozen_enemy(SWARMER, Vector2(60 + i * 20, 0))
	var out_of_reach := _frozen_enemy(SWARMER, Vector2(270, 0))
	await wait_physics(2)
	_equip([ChainArc.new(), ChainArc.new(), ChainArc.new()])
	player.set_overdrive(3.0)
	victim.take_damage(9999.0)
	await wait_seconds(0.1)
	check(out_of_reach.current_hp < 280.0, "an arc reaches past the first ring of enemies")


func test_splitter_rounds() -> void:
	spawn_player(Vector2(-400, 0))
	var victim := _frozen_enemy(SWARMER, Vector2.ZERO, 1.0)
	var others: Array[EnemyBase] = [_frozen_enemy(SWARMER, Vector2(60, 130)), _frozen_enemy(SWARMER, Vector2(60, -130))]
	await wait_physics(2)
	_equip([SplitterRounds.new()])
	others[0].take_damage(1.0)
	victim.current_hp = 5.0
	var shot := spawn("res://scenes/combat/projectile.tscn", Vector2(-60, 0)) as Projectile
	shot.initialize(Vector2.RIGHT, Projectile.OwnerFaction.PLAYER, 950.0, 18.0)
	await wait_seconds(0.7)
	check_near(others[0].current_hp, 279.0 - 12.6, "one split shot hunts the first enemy", 0.01)
	check_near(others[1].current_hp, 280.0 - 12.6, "the other hunts the second", 0.01)
	var blast_victim := _frozen_enemy(SWARMER, Vector2(0, 400), 1.0)
	_frozen_enemy(SWARMER, Vector2(40, 400))
	blast_victim.take_damage(9999.0)
	await wait_physics(2)
	check_eq(get_tree().get_node_count_in_group(Projectile.GROUP_NAME), 0, "only bullet kills split")


func test_wildfire_burns_and_jumps() -> void:
	spawn_player(Vector2(-600, 0))
	var row: Array[EnemyBase] = []
	for i: int in 3:
		var enemy := spawn(SWARMER, Vector2(i * 110, 0)) as EnemyBase
		enemy.move_speed = 0.0
		row.append(enemy)
	await wait_physics(2)
	_equip([Wildfire.new()])
	for overcharged: bool in [false, true]:
		var shot := spawn("res://scenes/combat/projectile.tscn", Vector2(-80, 0)) as Projectile
		shot.initialize(Vector2.RIGHT, Projectile.OwnerFaction.PLAYER, 950.0, 1.0, 0, overcharged)
		await wait_seconds(0.2)
		check_eq(row[0].burn_timer > 0.0, overcharged, "only an overcharged hit ignites (%s)" % overcharged)
	row[0].take_damage(9999.0)
	check(row[1].burn_timer > 0.0 and row[2].burn_timer <= 0.0, "fire jumps to enemies in reach")
	await wait_seconds(5.6)
	check_eq(get_tree().get_node_count_in_group(EnemyBase.GROUP_NAME), 0, "and burns down the whole row by itself")


func test_thunderclap_strikes_the_crowd() -> void:
	spawn_player()
	var crowd: Array[EnemyBase] = []
	for i: int in 4:
		crowd.append(_frozen_enemy(SWARMER, Vector2(300 + i * 15, 0)))
	var loner := _frozen_enemy(SWARMER, Vector2(-300, 0))
	await wait_physics(2)
	_equip([Thunderclap.new()])
	for i: int in 19:
		EventBus.enemy_died.emit(null, &"swarmer", Vector2.ZERO, 10)
	await wait_seconds(0.3)
	check_near(crowd[0].current_hp, 280.0, "nothing before the 20th kill")
	EventBus.enemy_died.emit(null, &"swarmer", Vector2.ZERO, 10)
	await wait_seconds(0.3)
	check_near(crowd[0].current_hp, 220.0, "the 20th strikes the crowd")
	check_near(loner.current_hp, 280.0, "not the loner")


func test_all_overclocks_together() -> void:
	var player := spawn_player()
	for i: int in 30:
		var enemy := _frozen_enemy(SWARMER, Vector2.from_angle(i * 0.7) * (40.0 + i * 4.0), 1.0)
		enemy.overcharged_hit_timer = 1.5
	await wait_physics(2)
	_equip(OverclockDB.create_all())
	player.set_overdrive(5.0)
	EventBus.active_reload_triggered.emit(&"hit")
	(get_tree().get_nodes_in_group(EnemyBase.GROUP_NAME)[0] as EnemyBase).take_damage(9999.0)
	await wait_seconds(0.6)
	check_eq(RunState.active_overclocks.size(), 10, "all ten equipped")
	check_eq(get_tree().get_node_count_in_group(EnemyBase.GROUP_NAME), 0, "combined chain clears the pack")


func test_charge_beacon_pauses_outside() -> void:
	var player := spawn_player()
	var beacon := spawn("res://scenes/objectives/charge_beacon.tscn") as ChargeBeacon
	await wait_seconds(4.0)
	check_near(beacon.progress, 0.5, "half charged after 4s", 0.02)
	player.global_position = Vector2(400, 0)
	await wait_seconds(1.0)
	check_near(beacon.progress, 0.5, "leaving pauses the charge", 0.02)
	player.global_position = Vector2.ZERO
	await wait_seconds(4.1)
	check(beacon.is_complete, "completes after 8s inside")


func test_shatter_nodes() -> void:
	spawn_player(Vector2(-500, -500))
	var data: ArenaData = ArenaGenerator.generate_layout(3, 1)
	var nodes := (load("res://scenes/objectives/shatter_nodes.tscn") as PackedScene).instantiate() as ShatterNodes
	nodes.configure(data)
	nodes.position = data.objective_points[0]
	add_child(nodes)
	await wait_physics(2)
	var crystals: Array[Node] = get_tree().get_nodes_in_group(ResonanceCrystal.GROUP_NAME)
	check_eq(crystals.size(), 3, "three crystals")
	check((crystals[1] as Node2D).global_position.is_equal_approx(data.objective_points[1]), "crystals sit on objective points")
	var swarmer := _frozen_enemy(SWARMER, data.objective_points[0] + Vector2(60, 0))
	for crystal: ResonanceCrystal in crystals:
		check(not nodes.is_complete, "needs every crystal")
		crystal.take_damage(200.0)
	check(nodes.is_complete, "complete after three")
	check(swarmer.stun_timer > 1.0, "shockwave stuns Swarmers")


func test_crystal_can_be_shot() -> void:
	var crystal := spawn("res://scenes/objectives/resonance_crystal.tscn", Vector2(200, 0)) as ResonanceCrystal
	var shot := spawn("res://scenes/combat/projectile.tscn") as Projectile
	shot.initialize(Vector2.RIGHT)
	await wait_seconds(0.4)
	check_near(crystal.current_hp, 72.0, "bullet damages the crystal")


func test_floor_scaling() -> void:
	check_near(RunState.get_enemy_hp_multiplier(5), 2.84, "enemy HP climbs faster every floor")
	check_near(RunState.get_threat_budget(5), 244.0, "threat budget +36% per floor")
	check_eq([RunState.get_special_spawn_cap(1), RunState.get_special_spawn_cap(4), RunState.get_special_spawn_cap(20)], [2, 4, 8], "special cap")
	var director := AIDirector.new()
	add_child(director)
	director.configure_for_floor(ArenaGenerator.generate_layout(1, 5), 5, RunState.make_stream_rng(1, 5))
	var enemy := director.request_spawn(&"swarmer", Vector2.ZERO) as EnemyBase
	check_near(enemy.max_hp, 16.0 * 2.84, "spawned enemy uses floor HP")
	check_near(enemy.damage_multiplier, 1.64, "and hits 16% harder per floor")
	check_near(RunState.get_enemy_hp_multiplier(1) * RunState.get_enemy_damage_multiplier(1), 1.0, "floor 1 is unscaled")


func test_hordes_are_big_and_grow_with_depth() -> void:
	spawn_player(Vector2(896, 576))
	var sizes: Array[int] = []
	for floor_index: int in [1, 10]:
		var director := AIDirector.new()
		add_child(director)
		director.configure_for_floor(ArenaGenerator.generate_layout(4, floor_index), floor_index, RunState.make_stream_rng(4, floor_index))
		director.special_spawn_cap = 0
		director.set_state(AIDirector.PacingState.PEAK_HORDE)
		var total: int = 0
		for i: int in 5:
			director._spawn_queue.clear()
			director._budget_remaining = 9999.0
			director._spend_horde_budget()
			total += director._spawn_queue.size()
		sizes.append(total)
		director.stop()
	check(sizes[0] >= 60 and sizes[0] <= 100, "floor 1 waves bring 12 to 20 each (got %d in 5)" % sizes[0])
	check(sizes[1] > sizes[0] * 1.6, "floor 10 waves are far larger (got %d in 5)" % sizes[1])


func test_crowd_spreads_out() -> void:
	# Straddles a map cell border, where a neighbor lookup would go wrong first.
	var pair: Array[EnemyBase] = [spawn(SWARMER, Vector2(62, 0)) as EnemyBase, spawn(SWARMER, Vector2(66, 0)) as EnemyBase]
	await wait_seconds(0.5)
	var gap: float = pair[0].global_position.distance_to(pair[1].global_position)
	check(gap > 18.0, "overlapping enemies push apart (got %.1f)" % gap)


func test_crescendo_follows_objective() -> void:
	spawn_player(Vector2(896, 576))
	var director := AIDirector.new()
	add_child(director)
	director.configure_for_floor(ArenaGenerator.generate_layout(1, 1), 1, RunState.make_stream_rng(1, 1))
	EventBus.objective_activated.emit(&"charge_beacon", Vector2.ZERO)
	check_eq(director.current_state, AIDirector.PacingState.CRESCENDO, "objective starts the surge")
	director.stress_score = 1.0
	await wait_seconds(2.5)
	check_eq(director.current_state, AIDirector.PacingState.CRESCENDO, "stress does not end a crescendo")
	check(get_tree().get_node_count_in_group(EnemyBase.GROUP_NAME) >= 12, "two waves arrive quickly")
	EventBus.objective_completed.emit(&"charge_beacon")
	check_eq(director.current_state, AIDirector.PacingState.RELAX, "clearing it gives a breather")


func test_full_floor_loop_in_main_scene() -> void:
	var main: Node = spawn("res://scenes/main.tscn")
	var player := main.get_node("Player") as Player
	var manager := main.get_node("ObjectiveManager") as ObjectiveManager
	var draft := main.get_node("OverclockDraft") as OverclockDraft
	await wait_seconds(0.3)
	(main.get_node("AIDirector") as AIDirector).stop()
	player.set_overdrive(3.0)
	manager._kills = 50
	await wait_seconds(0.1)
	check(is_instance_valid(manager._objective), "50 kills activate the objective")
	manager._objective._complete()
	var opened: bool = false
	for _i: int in 30:
		await get_tree().process_frame
		opened = opened or draft.visible
	check(opened and get_tree().paused, "draft opens and pauses the game")
	check_eq(draft._cards.get_child_count(), 3, "three cards")
	draft._lock_timer = 0.0
	draft.choose(1)
	check(not get_tree().paused, "picking a card resumes play")
	check_eq(RunState.active_overclocks.size(), 1, "picked Overclock is equipped")
	player.global_position = Vector2(896, 576)
	check(await wait_until(func() -> bool: return RunState.floor_index == 2, 3.0), "portal descends to floor 2")
	check(player.overdrive_multiplier > 2.5, "Overdrive carries over")
	await wait_seconds(0.3)
	check_eq(get_tree().get_node_count_in_group(MicroObjective.FLOOR_OBJECT_GROUP), 0, "old portal is gone")
	check(manager._waiting, "next floor's objective is armed")
