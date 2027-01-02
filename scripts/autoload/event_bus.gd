extends Node
## Global signal bus decoupling gameplay systems (no hardcoded scene paths).

# --- Player, Weapon & Overdrive ---
signal overdrive_changed(multiplier: float, tier: int)
signal reload_streak_changed(streak: int, previous: int)
signal active_reload_triggered(result: StringName)
signal reload_progress_changed(progress: float, active: bool, sweet_spot_start: float, sweet_spot_end: float)
signal ammo_changed(current: int, max_ammo: int, overcharged: bool)
signal player_damaged(amount: float, current_hp: float, max_hp: float, source_position: Vector2)
signal player_died

# --- Enemies & AI Director ---
signal enemy_spawned(enemy: Node, archetype: StringName)
signal enemy_shot(enemy: Node, shot: Node)
signal enemy_died(enemy: Node, archetype: StringName, position: Vector2, base_points: int)
signal trick_shot(kind: StringName, position: Vector2)
signal horde_routed(position: Vector2)
signal enemy_telegraph_started(enemy: Node, archetype: StringName, duration: float)
signal director_state_changed(new_state: StringName, stress_score: float)

# --- Arena, Objectives & Descent ---
signal arena_generated(arena_data: Resource, floor_index: int)
signal cover_destroyed(position: Vector2)
signal hazard_detonated(position: Vector2, radius: float)
signal objective_activated(objective_type: StringName, position: Vector2)
signal objective_progress_changed(progress: float)
signal objective_completed(objective_type: StringName)
signal overclock_draft_requested(choices: Array[Resource])
signal overclock_selected(overclock: Resource)
signal overclock_installed(overclock: Resource, position: Vector2)
signal overclock_fused(fusion: Dictionary, position: Vector2)
signal descent_portal_opened(position: Vector2)
signal floor_descended(new_floor: int)

# --- Score & Run Lifecycle ---
signal score_changed(total_score: int, delta: int, reason: StringName)
signal run_started(run_seed: int, is_daily: bool)
signal run_ended(summary: Dictionary)
