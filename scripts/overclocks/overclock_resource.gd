class_name OverclockResource
extends Resource
## Transformative weapon overclock contract (Slice 0 #04).
## Modifier hooks are wired in Slice 3 (#15) and concrete mods land in #18.

enum OverclockTier {
	CLEAN,
	BALANCED,
	UNSTABLE,
}

@export_group("Metadata")
@export var id: StringName = &""
@export var display_name: String = ""
@export var tier: OverclockTier = OverclockTier.CLEAN
@export_multiline var description: String = ""
@export var accent_color: Color = Color(0.0, 0.960784, 1.0, 1.0)

@export_group("Passive Modifiers")
@export var fire_rate_multiplier: float = 1.0
@export var bonus_pierce: int = 0
@export var active_reload_sweet_spot_scale: float = 1.0


func on_equipped(_player: Node) -> void:
	pass


func on_parry(_player: Node, _position: Vector2, _direction: Vector2, _target: Node) -> void:
	pass


func on_active_reload(_player: Node, _position: Vector2) -> void:
	pass


func on_kill(_player: Node, _enemy: Node, _position: Vector2, _overdrive_mult: float) -> void:
	pass


func on_dash_through(_player: Node, _enemy: Node) -> void:
	pass
