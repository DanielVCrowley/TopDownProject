extends Node

@export var exp_bottle_scene: PackedScene
@export var health_component: Node
@export_range(0.0, 1.0) var drop_percent := 0.5   # шанс, что бутылка выпадет: 0.8 — в 80% случаев
@export var experience_amount := 1.0   # сколько опыта даёт выпавшая бутылка

func _ready():
	(health_component as HealthComponent).died.connect(on_died)

func on_died():
	if randf() >= drop_percent:
		return
	
	if exp_bottle_scene == null:
		return
	
	if not owner is Node2D:
		return
	
	var spawn_pos = (owner as Node2D).global_position
	var exp_bottle_instance = exp_bottle_scene.instantiate() as Node2D
	if "potion_expirience" in exp_bottle_instance:
		exp_bottle_instance.potion_expirience = experience_amount
	var back_layer = get_tree().get_first_node_in_group("BackLayer")
	back_layer.get_parent().add_child(exp_bottle_instance)
	exp_bottle_instance.global_position = spawn_pos
