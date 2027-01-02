class_name OverclockController
extends Node
## Owns the player's drafted Overclocks (#15): forwards combat events to every mod and
## folds their passive modifiers into the weapon. Lives as a child of Player.

@onready var _player: Player = get_parent() as Player


func _ready() -> void:
	EventBus.active_reload_triggered.connect(_on_active_reload_triggered)
	EventBus.enemy_died.connect(_on_enemy_died)
	EventBus.enemy_shot.connect(_on_enemy_shot)
	EventBus.overclock_selected.connect(equip)
	EventBus.run_started.connect(_on_run_started)
	refresh_modifiers.call_deferred()


func equip(overclock: Resource) -> void:
	var mod := overclock as OverclockResource
	if mod == null:
		return
	var owned: OverclockResource = _find_owned(mod.id)
	if owned != null:
		owned.set_level(owned.level + 1)
		EventBus.overclock_installed.emit(owned, _player.global_position)
	else:
		var owned_ids: Array = _get_active().map(func(other: OverclockResource) -> StringName: return other.id)
		RunState.active_overclocks.append(mod)
		mod.on_equipped(_player)
		EventBus.overclock_installed.emit(mod, _player.global_position)
		for fusion: Dictionary in OverclockFusion.get_unlocked_by(mod.id, owned_ids):
			EventBus.overclock_fused.emit(fusion, _player.global_position)
	refresh_modifiers()


func _find_owned(id: StringName) -> OverclockResource:
	for mod: OverclockResource in _get_active():
		if mod.id == id:
			return mod
	return null


## Multipliers stack multiplicatively and flat bonuses add, so draft order never matters.
func refresh_modifiers() -> void:
	if _player.weapon == null:
		return
	var fire_rate: float = 1.0
	var pierce: int = 0
	var sweet_spot: float = 1.0
	var levels: int = 0
	var tints: Array[Color] = []
	for mod: OverclockResource in _get_active():
		fire_rate *= mod.fire_rate_multiplier
		pierce += mod.bonus_pierce
		levels += mod.level
		tints.append(mod.accent_color)
		sweet_spot *= mod.active_reload_sweet_spot_scale
	_player.weapon.set_overclock_modifiers(fire_rate, pierce, sweet_spot)
	_player.weapon.set_shot_look(tints, levels)


func _get_active() -> Array[OverclockResource]:
	var mods: Array[OverclockResource] = []
	for resource: Resource in RunState.active_overclocks:
		var mod := resource as OverclockResource
		if mod != null:
			mods.append(mod)
	return mods


func _on_active_reload_triggered(result: StringName) -> void:
	if result != &"hit":
		return
	for mod: OverclockResource in _get_active():
		mod.on_active_reload(_player, _player.global_position)


func _on_enemy_shot(enemy: Node, shot: Node) -> void:
	for mod: OverclockResource in _get_active():
		mod.on_hit(_player, enemy, shot)


func _on_enemy_died(enemy: Node, _archetype: StringName, position: Vector2, _base_points: int) -> void:
	for mod: OverclockResource in _get_active():
		mod.on_kill(_player, enemy, position, RunState.overdrive_multiplier)


func _on_run_started(_run_seed: int, _is_daily: bool) -> void:
	refresh_modifiers()
