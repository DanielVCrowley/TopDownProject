extends Node
class_name ArenaTimeManager
# Время забега: 15 минут до победы и усиление монстров со временем.
# Что и когда появляется, решает таблица волн EnemySpawner (waves.tres)

@export var end_screen_scene: PackedScene

@onready var timer = $Timer

@export_group("Сила монстров")
@export var enemy_bonus_per_minute := 0.07   # +7% HP и урона за каждую минуту
@export var enemy_milestone_minutes: Array[int] = [5, 10]
@export var enemy_milestone_bonus := 0.15    # +15% на каждой из этих минут


func _ready():
	add_to_group("arena_time_manager")

func get_time_ellapsed():
	return timer.wait_time - timer.time_left


# Забег закончился раньше времени (игрок погиб): время замирает, победы не будет
func stop():
	timer.paused = true


# Во сколько раз монстр, появившийся сейчас, сильнее базового (HP и урон).
# Прибавки складываются: на 5-й минуте 1 + 5×5% + 10% = 1.35
func get_enemy_stat_multiplier() -> float:
	var minutes = int(get_time_ellapsed() / 60.0)
	var bonus = minutes * enemy_bonus_per_minute
	for milestone in enemy_milestone_minutes:
		if minutes >= milestone:
			bonus += enemy_milestone_bonus
	return 1.0 + bonus


func _on_timer_timeout():
	var end_screen_instance = end_screen_scene.instantiate() as EndScreen
	get_parent().add_child(end_screen_instance)
	end_screen_instance.change_to_victory()
