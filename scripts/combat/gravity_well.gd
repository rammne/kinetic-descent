class_name GravityWell
extends Node2D
## Drags enemies together for a moment, then bursts. Dragged enemies cannot attack.

const PULL_DURATION: float = 0.5
const PULL_SPEED: float = 620.0
const SPIKES: int = 9
const STREAKS: int = 22
const INK: Color = Color(0.02, 0.027, 0.043)
const RIM: Color = Color(0.6, 0.3, 1.0)
const SOLAR_RIM: Color = Color(1.0, 0.7, 0.12)

var pull_radius: float = 300.0
var blast_radius: float = 130.0
var blast_damage: float = 60.0

## Set by the Solar Well fusion: the burst lights everyone it hits.
var fire: Wildfire = null

var _age: float = 0.0


func _ready() -> void:
	z_index = 5
	EventBus.run_started.connect(func(_run_seed: int, _is_daily: bool) -> void: queue_free())
	EventBus.floor_descended.connect(func(_floor: int) -> void: queue_free())
	JuiceManager.trigger_well_opened(global_position, pull_radius, _get_rim())


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= PULL_DURATION:
		JuiceManager.trigger_well_burst(global_position, blast_radius, _get_rim(), fire != null)
		if fire != null:
			for enemy: EnemyBase in CombatUtils.get_enemies_in_radius(get_tree(), global_position, blast_radius):
				fire.ignite(enemy)
		CombatUtils.explode(get_tree(), global_position, blast_radius, blast_damage, 320.0)
		set_physics_process(false)
		queue_free()
		return
	for enemy: EnemyBase in CombatUtils.get_enemies_in_radius(get_tree(), global_position, pull_radius):
		enemy.drag_toward(global_position, PULL_SPEED)
	queue_redraw()


func _get_rim() -> Color:
	return RIM if fire == null else SOLAR_RIM


## Solid black core with a hard rim and inward spikes that turn as it shrinks toward the burst.
func _draw() -> void:
	var t: float = clampf(_age / PULL_DURATION, 0.0, 1.0)
	var core: float = lerpf(18.0, 46.0, minf(t * 3.0, 1.0)) * (1.0 if t < 0.85 else 0.6)
	for i: int in SPIKES:
		var dir := Vector2.from_angle(TAU * float(i) / float(SPIKES) + t * 5.0)
		var reach: float = lerpf(blast_radius, core + 14.0, t)
		var side: Vector2 = dir.orthogonal() * 7.0
		draw_colored_polygon(PackedVector2Array([dir * reach, dir * core + side, dir * core - side]), Color.WHITE if i % 3 == 0 else _get_rim())
	# Light bends into the core along long curved streaks.
	for i: int in STREAKS:
		var angle: float = TAU * float(i) / float(STREAKS) - t * 9.0
		var far: float = pull_radius * 0.8 * fposmod(1.0 - t * 1.6 - float(i) * 0.37, 1.0)
		var near: float = far * 0.62
		if near > core:
			draw_line(Vector2.from_angle(angle) * far, Vector2.from_angle(angle - 0.35) * near, Color.WHITE if i % 4 == 0 else _get_rim(), 1.5 + 3.0 * (1.0 - far / pull_radius))
	draw_circle(Vector2.ZERO, core + 5.0, _get_rim())
	draw_circle(Vector2.ZERO, core, INK)
