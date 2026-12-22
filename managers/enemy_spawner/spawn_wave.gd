extends Resource
class_name SpawnWave
# Одна строка таблицы волн (WaveTable). Волна начинается в свою минуту забега
# и действует до начала следующей: задаёт темп, состав и лимит обычного спавна.
# В момент начала может случиться событие: надпись на экране, пачка монстров разом,
# сильные скелеты, мини-босс

@export var name := ""   # для себя, в игре не показывается
@export_range(0, 15) var start_minute := 0
@export_range(0, 59) var start_second := 0

@export_group("Обычный спавн")
@export var spawn_interval := 0.7   # пауза между монстрами, сек
@export var max_alive := 60         # живых монстров больше этого — новые не появляются
@export var enemies: Array[WaveEnemy] = []

@export_group("Событие в начале волны")
@export var announce := ""          # надпись вверху экрана (пусто — без надписи)
@export var burst_count := 0        # сколько монстров из состава появляется сразу, сверх лимита
@export var elite_count := 0        # сколько сильных скелетов появляется сразу
@export var spawn_mini_boss := false

@export_group("Сильные скелеты")
@export var elite_interval := 0.0   # раз в сколько секунд появляется сильный скелет, 0 — никогда


func get_start_time() -> float:
	return start_minute * 60.0 + start_second


func get_start_text() -> String:
	return "%d:%02d" % [start_minute, start_second]
