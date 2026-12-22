extends Node
class_name RunStats
# Статистика забега для экрана конца: время, уровень, убийства и урон каждого оружия.
# Урон и убийства приходят через Global от HealthComponent монстров; урон — с меткой оружия
# (&"sword", &"axe", &"fireball"), без лишнего урона сверх оставшегося здоровья.
# finish() подводит итог: после смерти игрока и на экране конца цифры больше не меняются

@export var arena_time_manager: ArenaTimeManager
@export var experience_manager: ExpirienceManager

var kills := 0
var damage_by_source := {}   # оружие -> урон
var is_finished := false
var final_time := 0.0
var final_level := 1


func _ready():
	add_to_group("run_stats")
	Global.enemy_damaged.connect(on_enemy_damaged)
	Global.enemy_killed.connect(on_enemy_killed)


func on_enemy_damaged(amount: float, source: StringName):
	if is_finished:
		return
	var key := source if source != &"" else &"other"
	damage_by_source[key] = damage_by_source.get(key, 0.0) + amount


func on_enemy_killed(_enemy: Node):
	if not is_finished:
		kills += 1


func finish():
	if is_finished:
		return
	final_time = get_time()
	final_level = get_level()
	is_finished = true


func get_time() -> float:
	if is_finished or arena_time_manager == null:
		return final_time
	return arena_time_manager.get_time_ellapsed()


func get_level() -> int:
	if is_finished or experience_manager == null:
		return final_level
	return experience_manager.current_lvl


func get_damage(source: StringName) -> float:
	return damage_by_source.get(source, 0.0)
