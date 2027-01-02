class_name OverclockResource
extends Resource
## Transformative weapon overclock contract (Slice 0 #04).
## Modifier hooks are wired in Slice 3 (#15) and concrete mods land in #18.

enum OverclockTier {
	CLEAN,
	BALANCED,
	UNSTABLE,
}

const MAX_LEVEL: int = 3
const LEVEL_NUMERALS: Array[String] = ["I", "II", "III"]

@export_group("Metadata")
@export var id: StringName = &""
@export var display_name: String = ""
@export var tier: OverclockTier = OverclockTier.CLEAN
@export_multiline var description: String = ""
## What each upgrade adds: level II, then level III.
@export var upgrade_notes: Array[String] = []
@export var accent_color: Color = Color(0.0, 0.960784, 1.0, 1.0)

@export_group("Passive Modifiers")
@export var fire_rate_multiplier: float = 1.0
@export var bonus_pierce: int = 0
@export var active_reload_sweet_spot_scale: float = 1.0


## Drafting an owned Overclock again raises its level instead of adding a second copy.
var level: int = 1


func set_level(new_level: int) -> void:
	level = clampi(new_level, 1, MAX_LEVEL)
	_on_level_changed()


func get_card_title() -> String:
	return display_name if level == 1 else "%s %s" % [display_name, LEVEL_NUMERALS[level - 1]]


func get_card_text() -> String:
	return description if level == 1 or upgrade_notes.size() < level - 1 else upgrade_notes[level - 2]


## Picks the value for the current level.
func scaled(first: float, second: float, third: float) -> float:
	return [first, second, third][level - 1]


## How close the next big trigger is, from 0 to 1. The ship shows it on the installed part.
func get_charge() -> float:
	return 0.0


func _on_level_changed() -> void:
	pass


func on_equipped(_player: Node) -> void:
	pass


func on_active_reload(_player: Node, _position: Vector2) -> void:
	pass


## A player shot is about to damage this enemy.
func on_hit(_player: Node, _enemy: Node, _shot: Node) -> void:
	pass


func on_kill(_player: Node, _enemy: Node, _position: Vector2, _overdrive_mult: float) -> void:
	pass
