extends Node

@export var fireball_abillity: PackedScene

@onready var timer = $Timer

var is_enabled = false
var fireball_damage = 10
var fireball_damage_multiplier = 1
var base_fireball_attack_speed

func _ready():
	timer.stop()
	base_fireball_attack_speed = timer.wait_time
	Global.abillity_upgrade_added.connect(on_upgrade_added)
	

func get_closest_enemy(from_pos: Vector2) -> Node2D:
	var enemies = get_tree().get_nodes_in_group("enemy")
	var closest: Node2D = null
	var min_dist := INF
	
	for enemy in enemies:
		if not enemy is Node2D:
			continue
	
		var dist = from_pos.distance_squared_to(enemy.global_position)
		if dist < min_dist:
			min_dist = dist
			closest = enemy
	
	return closest
	

func _on_timer_timeout():
	var player = get_tree().get_first_node_in_group("Player") as Node2D
	if player == null:
		return
	
	var target = get_closest_enemy(player.global_position)
	if target == null:
		return
	
	var front_layer = get_tree().get_first_node_in_group("FrontLayer")
	var fireball_abillity_instance = fireball_abillity.instantiate() as FireballAbillity
	front_layer.add_child(fireball_abillity_instance)
	
	fireball_abillity_instance.global_position = player.global_position
	fireball_abillity_instance.set_direction((target.global_position - player.global_position).normalized())
	fireball_abillity_instance.hit_box_component.damage = fireball_damage * fireball_damage_multiplier
	fireball_abillity_instance.hit_box_component.source = &"fireball"
	

# Контроллер уже стоит в player.tscn и только ждёт карточку «fireball_abillity».
# Поэтому сама карточка — обычное AbillityUpgrade, а не NewAbillity: иначе игроку
# добавилась бы ещё одна сцена из new_abillity_scene
func on_upgrade_added(upgrade: AbillityUpgrade, current_upgrades: Dictionary):
	if upgrade.id != "fireball_abillity":
		return

	if not is_enabled:
		is_enabled = true
		timer.start()
	
