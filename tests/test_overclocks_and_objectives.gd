extends TestSuite
## Overclock hooks, every mod, objectives and the descent loop (#15, #16, #17, #18).

const SWARMER: String = "res://scenes/enemies/swarmer.tscn"
const BULWARK: String = "res://scenes/enemies/bulwark.tscn"


func _frozen_enemy(scene: String, at: Vector2, hp_scale: float = 10.0) -> EnemyBase:
	var enemy := spawn(scene, at) as EnemyBase
	enemy.set_physics_process(false)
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
	var swarmer := _frozen_enemy(SWARMER, Vector2(200, 0))
	var special := _frozen_enemy(BULWARK, Vector2(300, 0))
	await wait_physics(2)
	_equip([ShrapnelBurst.new()])
	swarmer.take_damage(9999.0, Vector2.RIGHT)
	await wait_physics(1)
	check_eq(get_tree().get_node_count_in_group(Projectile.GROUP_NAME), 0, "a Swarmer does not burst")
	special.take_damage(9999.0, Vector2.RIGHT)
	await wait_physics(1)
	var shards: Array[Node] = get_tree().get_nodes_in_group(Projectile.GROUP_NAME)
	check_eq(shards.size(), 5, "five shards")
	for shard: Projectile in shards:
		check(absf(shard.direction.angle()) <= deg_to_rad(45.1), "shard inside the 90 degree cone")
		check_eq(shard.pierce_remaining, 3, "shard pierces")


func test_overcharged_shots_prime_volatile_shells() -> void:
	spawn_player(Vector2(-400, 0))
	var enemy := _frozen_enemy(SWARMER, Vector2.ZERO)
	await wait_physics(2)
	for overcharged: bool in [false, true]:
		var shot := spawn("res://scenes/combat/projectile.tscn", Vector2(-80, 0)) as Projectile
		shot.initialize(Vector2.RIGHT, Projectile.OwnerFaction.PLAYER, 950.0, 18.0, 0, overcharged)
		await wait_seconds(0.2)
		check_eq(enemy.overcharged_hit_timer > 0.0, overcharged, "only an overcharged hit primes (%s)" % overcharged)


func test_cryo_vent() -> void:
	spawn_player()
	var near := _frozen_enemy(SWARMER, Vector2(100, 0))
	var neighbor := _frozen_enemy(SWARMER, Vector2(150, 0))
	var far := _frozen_enemy(SWARMER, Vector2(300, 0))
	await wait_physics(2)
	_equip([CryoVent.new()])
	EventBus.active_reload_triggered.emit(&"miss")
	check_near(near.freeze_timer, 0.0, "a miss does nothing")
	EventBus.active_reload_triggered.emit(&"hit")
	check(near.freeze_timer > 2.0 and near.stun_timer > 2.0, "near enemy frozen")
	check_near(far.freeze_timer, 0.0, "enemy outside 160px untouched")
	near.take_damage(9999.0)
	check_near(neighbor.current_hp, 250.0, "shatter deals 30 to neighbors")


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


func test_shock_mark() -> void:
	spawn_player()
	var bulwark := _frozen_enemy(BULWARK, Vector2(70, 0), 1.0) as Bulwark
	var far := _frozen_enemy(SWARMER, Vector2(0, 300))
	bulwark.facing = Vector2.LEFT
	await wait_physics(2)
	_equip([ShockMark.new()])
	EventBus.active_reload_triggered.emit(&"hit")
	check(bulwark.shock_mark_timer > 0.0, "a landed reload marks a nearby enemy")
	check_near(far.shock_mark_timer, 0.0, "but not a distant one")
	var shot := spawn("res://scenes/combat/projectile.tscn", Vector2(-60, 0)) as Projectile
	shot.initialize(Vector2.RIGHT, Projectile.OwnerFaction.PLAYER, 950.0, 18.0)
	await wait_seconds(0.3)
	check_near(bulwark.current_hp, 175.0, "marked shot crits through frontal armor")
	check_near(bulwark.shock_mark_timer, 0.0, "mark is spent")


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
	for i: int in 11:
		EventBus.enemy_died.emit(null, &"swarmer", Vector2.ZERO, 10)
	await wait_seconds(0.3)
	check_near(crowd[0].current_hp, 280.0, "nothing before the 12th kill")
	EventBus.enemy_died.emit(null, &"swarmer", Vector2.ZERO, 10)
	await wait_seconds(0.3)
	check_near(crowd[0].current_hp, 220.0, "the 12th strikes the crowd")
	check_near(loner.current_hp, 280.0, "not the loner")


func test_singularity_needs_a_full_streak() -> void:
	spawn_player()
	var left := spawn(SWARMER, Vector2(190, 200)) as EnemyBase
	var right := spawn(SWARMER, Vector2(190, -200)) as EnemyBase
	for enemy: EnemyBase in [left, right]:
		enemy.apply_floor_scaling(10.0)
		enemy.move_speed = 0.0
	await wait_physics(2)
	_equip([Singularity.new()])
	for i: int in 4:
		EventBus.active_reload_triggered.emit(&"hit")
	await wait_seconds(0.2)
	check(absf(left.global_position.y) > 190.0, "nothing at x4")
	EventBus.active_reload_triggered.emit(&"hit")
	await wait_seconds(0.45)
	check(left.global_position.distance_to(right.global_position) < 80.0, "x5 drags them together")
	check(not left.can_deal_damage(), "dragged enemies cannot attack")
	await wait_seconds(0.3)
	check_near(left.current_hp, 220.0, "then it bursts")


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
	check_near(RunState.get_enemy_hp_multiplier(5), 1.64, "enemy HP +16% per floor")
	check_near(RunState.get_threat_budget(5), 188.0, "threat budget +22% per floor")
	check_eq([RunState.get_special_spawn_cap(1), RunState.get_special_spawn_cap(4), RunState.get_special_spawn_cap(20)], [2, 4, 8], "special cap")
	var director := AIDirector.new()
	add_child(director)
	director.configure_for_floor(ArenaGenerator.generate_layout(1, 5), 5, RunState.make_stream_rng(1, 5))
	var enemy := director.request_spawn(&"swarmer", Vector2.ZERO) as EnemyBase
	check_near(enemy.max_hp, 28.0 * 1.64, "spawned enemy uses floor HP")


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
	manager._kills = 25
	await wait_seconds(0.1)
	check(is_instance_valid(manager._objective), "25 kills activate the objective")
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
