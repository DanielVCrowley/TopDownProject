extends Node

@export var arena_time_manager: ArenaTimeManager
@export var experience_manager: ExpirienceManager
@export var flying_eye_scene: PackedScene
@export var sceleton_scene: PackedScene
@export var mini_boss_scene: PackedScene   # Злой маг

@export var map_generator: Node2D

@export_group("Начало игры")
@export var start_wave_size := 6          # сколько монстров появляется сразу в начале
@export var start_wave_interval := 0.25   # пауза между монстрами стартовой волны, сек

@export_group("Сильный скелет")
@export var elite_interval := 120.0       # раз в сколько секунд появляется сильный скелет

@export_group("Мини-босс")
@export var mini_boss_time := 300.0           # на какой секунде забега появляется Злой маг (5:00)
@export var mini_boss_min_distance := 120.0   # маг приземляется в поле зрения игрока, но не вплотную
@export var mini_boss_max_distance := 190.0

@onready var timer = $Timer

var base_spawn_time
var min_spawn_time = 0.5
var time_difficulty_multiplier = 0.01   # вклад каждого шага сложности по времени
var level_difficulty_multiplier = 0.02  # вклад каждого уровня игрока
var time_difficulty = 0
var level_difficulty = 0
var enemy_pool = EnemyPool.new()


func _ready():
	enemy_pool.add_mob(flying_eye_scene, 30)
	base_spawn_time = timer.wait_time
	arena_time_manager.difficulty_increased.connect(on_difficulty_increased)
	experience_manager.level_up.connect(on_level_up)
	spawn_start_wave()

	var elite_timer = Timer.new()
	elite_timer.wait_time = elite_interval
	elite_timer.timeout.connect(spawn_elite)
	add_child(elite_timer)
	elite_timer.start()

	if mini_boss_scene != null:
		var mini_boss_timer = Timer.new()
		mini_boss_timer.wait_time = mini_boss_time
		mini_boss_timer.one_shot = true
		mini_boss_timer.timeout.connect(spawn_mini_boss)
		add_child(mini_boss_timer)
		mini_boss_timer.start()


# В начале сразу выпускаем пачку монстров, чтобы не было пустого старта
func spawn_start_wave():
	await get_tree().process_frame   # карта и игрок должны успеть появиться
	for i in start_wave_size:
		spawn_enemy()
		await get_tree().create_timer(start_wave_interval, false).timeout


# Монстры появляются в доступной клетке подземелья за пределами экрана.
# Прямая видимость не нужна: до игрока они дойдут по коридорам
func get_spawn_position(player: Node2D) -> Vector2:
	# Камера отдалена (zoom 0.8): от игрока видно ~400×225 px, поэтому спавн дальше края экрана
	return map_generator.get_random_spawn_position(player.global_position, 480, 620)


func _on_timer_timeout():
	spawn_enemy()


func spawn_elite():
	spawn_enemy(sceleton_scene, true)


# Злой маг обрушивается с неба недалеко от игрока — его появление должно быть видно
func spawn_mini_boss():
	var player = get_tree().get_first_node_in_group("Player") as Node2D
	var back_layer = get_tree().get_first_node_in_group("BackLayer")
	if player == null or back_layer == null:
		return
	var spawn_position = get_mini_boss_position(player)
	if not spawn_position.is_finite():
		# Свободного места не нашлось — пробуем снова через секунду
		get_tree().create_timer(1.0, false).timeout.connect(spawn_mini_boss)
		return
	var boss = mini_boss_scene.instantiate() as Node2D
	back_layer.add_child(boss)
	boss.global_position = spawn_position


# Свободная точка в кольце вокруг игрока, откуда маг дойдёт до него пешком.
# Тело мага — круг радиусом ~13 px на 12 px выше ног (см. evil_wizard.tscn)
func get_mini_boss_position(player: Node2D) -> Vector2:
	for attempt in 40:
		var offset = Vector2.RIGHT.rotated(randf() * TAU) * randf_range(mini_boss_min_distance, mini_boss_max_distance)
		var point = player.global_position + offset
		if map_generator.is_circle_walkable(point + Vector2(0, -12), 14.0) and map_generator.get_path_distance(point) >= 0:
			return point
	# Вокруг игрока тесно — маг появляется подальше, в крайнем случае за экраном
	var fallback = map_generator.get_random_spawn_position(player.global_position, 80, 400)
	if fallback.is_finite():
		return fallback
	return get_spawn_position(player)


func spawn_enemy(scene: PackedScene = null, elite := false):
	var player = get_tree().get_first_node_in_group("Player") as Node2D
	if player == null:
		return

	var spawn_position = get_spawn_position(player)
	if not spawn_position.is_finite():
		return

	var back_layer = get_tree().get_first_node_in_group("BackLayer")
	if back_layer == null:
		return

	var chosen_mob = scene if scene != null else enemy_pool.pick_mob()
	var enemy = chosen_mob.instantiate() as Node2D
	if elite:
		enemy.elite = true   # до add_child: в _ready скелет станет сильным
	back_layer.add_child(enemy)
	enemy.global_position = spawn_position


func update_spawn_time():
	var reduction = time_difficulty * time_difficulty_multiplier + level_difficulty * level_difficulty_multiplier
	timer.wait_time = max(min_spawn_time, base_spawn_time - reduction)


func on_difficulty_increased(difficulty_level: int):
	time_difficulty = difficulty_level
	update_spawn_time()

	if difficulty_level == 1:
		enemy_pool.add_mob(sceleton_scene, 70)


func on_level_up(current_lvl: int):
	level_difficulty = current_lvl
	update_spawn_time()
