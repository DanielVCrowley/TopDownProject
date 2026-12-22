extends Node

class_name ExpirienceManager
# Опыт и уровни игрока.
# Сколько опыта нужно, чтобы с уровня L перейти на L + 1, задаётся в инспекторе:
#   base_target + target_step × (L − 1) + target_step_growth × (L − 1)(L − 2) / 2
# По умолчанию (1, 5, 0) это 1, 6, 11, 16… — прямая, как было раньше.
# target_step_growth > 0 делает кривую круче к концу забега: при 0.5 — 1, 6, 11.5, 17.5, 24…
# Излишек опыта переносится на следующий уровень. Если бутылка даёт опыта на несколько
# уровней сразу, level_up приходит для каждого, и экран улучшений показывает их по очереди

signal level_up(current_lvl)
signal expirience_update(current_expirience:float, target_expirience: float)

@export_group("Кривая опыта")
@export var base_target := 1.0          # опыта до 2-го уровня
@export var target_step := 5.0          # на сколько цель растёт с каждым уровнем
@export var target_step_growth := 0.0   # на сколько растёт сам шаг: 0 — прямая, больше 0 — кривая круче
@export var experience_multiplier := 1.0   # множитель опыта со всех бутылок

var current_expirience := 0.0
var target_expirience := 1.0
var current_lvl := 1
var is_stopped := false   # игрок погиб: опыт больше не начисляется, новых уровней нет


func _ready():
	target_expirience = get_target(current_lvl)
	Global.expirience_collected.connect(on_exp_potion_collected)


# Сколько опыта нужно, чтобы с уровня level перейти на следующий (не меньше 1)
func get_target(level: int) -> float:
	var n := level - 1
	return maxf(base_target + target_step * n + target_step_growth * n * (n - 1) / 2.0, 1.0)


func get_progress() -> float:
	return current_expirience / target_expirience


func stop():
	is_stopped = true


func on_exp_potion_collected(expirience):
	if is_stopped:
		return
	current_expirience += expirience * experience_multiplier
	var levels_gained := 0
	while current_expirience >= target_expirience:
		current_expirience -= target_expirience
		current_lvl += 1
		target_expirience = get_target(current_lvl)
		levels_gained += 1

	expirience_update.emit(current_expirience, target_expirience)
	for i in levels_gained:
		level_up.emit(current_lvl - levels_gained + 1 + i)
