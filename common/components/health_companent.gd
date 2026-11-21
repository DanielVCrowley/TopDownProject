extends Node
class_name HealthComponent

signal died
signal health_changed

@export var max_health:float = 10
@export var max_health_regen: float = 0
@export var damage_text_scene: PackedScene
# Доля поглощаемого урона: 0.3 — входящий урон меньше на 30%
@export_range(0.0, 0.9) var damage_resistance: float = 0.0
var current_health:float

func _ready():
	current_health = max_health

func damage_get(damage):
	damage *= 1.0 - damage_resistance
	var front_layer = get_tree().get_first_node_in_group("FrontLayer") as Node2D
	var damage_text_instance = damage_text_scene.instantiate() as Node2D
	front_layer.add_child(damage_text_instance)
	
	damage_text_instance.global_position = owner.global_position
	damage_text_instance.damage_text(damage, owner.is_in_group("Player"))   # по игроку — красная цифра
	
	current_health = max(current_health - damage, 0)
	health_changed.emit()
	Callable(check_death).call_deferred()

func get_health_value():
	return current_health / max_health

func check_death():
	if current_health == 0:
		died.emit()
