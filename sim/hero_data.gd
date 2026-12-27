class_name HeroData
extends Resource
## A playable class: its basic numbers and its abilities, in action bar order.

@export var display_name := "Hero"
@export var max_health := 1500
@export var max_grit := 100
@export var run_speed := 7.0

@export_group("Auto attack")
@export var swing_damage := 42
@export var swing_seconds := 1.8
@export var swing_grit := 14

@export_group("Abilities")
@export var abilities: Array[AbilityData] = []
