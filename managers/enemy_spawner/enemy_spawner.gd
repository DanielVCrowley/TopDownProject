extends Node
# Спавн монстров по таблице волн (wave_table, по умолчанию waves.tres рядом со сценой).
# Волна начинается в свою минуту забега и до следующей задаёт темп, состав и лимит живых
# монстров. В момент начала волны может случиться событие: надпись вверху экрана,
# пачка монстров разом, сильные скелеты, мини-босс (см. SpawnWave).
# Уровень игрока немного ускоряет спавн: интервал короче на level_interval_bonus
# за каждый уровень после первого, но не больше чем на level_interval_cap.
#
# Производительность: живых монстров не больше max_enemies — этот предел не обходят
# ни пачки, ни сильные скелеты (только маг). Монстры, отставшие от игрока дальше
# relocate_distance, переносятся к нему за край экрана: толпа не копится по углам карты,
# и давление на игрока не пропадает, если он убежал

signal wave_started(wave: SpawnWave)

@export var arena_time_manager: ArenaTimeManager
@export var experience_manager: ExpirienceManager
@export var wave_table: WaveTable
@export var elite_scene: PackedScene       # сильный скелет
@export var mini_boss_scene: PackedScene   # Злой маг

@export var map_generator: Node2D

@export_group("Ускорение от уровня игрока")
@export var level_interval_bonus := 0.01   # −1% к интервалу за уровень
@export var level_interval_cap := 0.25     # но не больше −25%

@export_group("Пачки")
@export var burst_spawn_interval := 0.15   # пауза между монстрами одной пачки, сек

@export_group("Лимит и отставшие монстры")
@export var max_enemies := 200                # предел живых монстров на карте
@export var relocate_distance := 900.0        # дальше этого от игрока монстр переносится к нему, px
@export var relocate_interval := 0.5          # как часто проверять отставших, сек

@export_group("Мини-босс")
@export var mini_boss_min_distance := 120.0   # маг приземляется в поле зрения игрока, но не вплотную
@export var mini_boss_max_distance := 190.0

@onready var timer: Timer = $Timer

var waves: Array[SpawnWave] = []
var wave_index := -1
var current_wave: SpawnWave
var enemy_pool := EnemyPool.new()
var player_level := 1
var elite_time_left := 0.0
var burst_left := 0          # сколько монстров пачки ещё не появилось
var burst_time_left := 0.0
var relocate_time_left := 0.0
var is_started := false


func _ready():
	if wave_table != null:
		waves = wave_table.get_sorted_waves()
	experience_manager.level_up.connect(on_level_up)
	# Первая волна — в первом кадре: карта и игрок должны успеть появиться
	await get_tree().process_frame
	is_started = true


func _process(delta):
	if not is_started:
		return
	update_wave()
	if current_wave == null:
		return

	if burst_left > 0:
		burst_time_left -= delta
		while burst_left > 0 and burst_time_left <= 0.0:
			burst_left -= 1
			burst_time_left += burst_spawn_interval
			spawn_enemy()

	if current_wave.elite_interval > 0.0:
		elite_time_left -= delta
		if elite_time_left <= 0.0:
			elite_time_left += current_wave.elite_interval
			spawn_elite()

	relocate_time_left -= delta
	if relocate_time_left <= 0.0:
		relocate_time_left = relocate_interval
		relocate_far_enemies()


# Начинаем все волны, чьё время уже пришло (обычно одну)
func update_wave():
	var time: float = arena_time_manager.get_time_ellapsed()
	while wave_index + 1 < waves.size() and waves[wave_index + 1].get_start_time() <= time:
		start_wave(wave_index + 1)


func start_wave(index: int):
	wave_index = index
	current_wave = waves[index]
	enemy_pool = EnemyPool.new()
	for wave_enemy in current_wave.enemies:
		if wave_enemy != null and wave_enemy.scene != null and wave_enemy.weight > 0:
			enemy_pool.add_mob(wave_enemy.scene, wave_enemy.weight)
	update_spawn_time()
	if timer.is_stopped():
		timer.start()

	elite_time_left = current_wave.elite_interval
	burst_left += current_wave.burst_count
	for i in current_wave.elite_count:
		spawn_elite()
	if current_wave.spawn_mini_boss and mini_boss_scene != null:
		spawn_mini_boss()
	wave_started.emit(current_wave)


func update_spawn_time():
	if current_wave == null:
		return
	var bonus := minf(level_interval_bonus * (player_level - 1), level_interval_cap)
	timer.wait_time = maxf(current_wave.spawn_interval * (1.0 - bonus), 0.05)


func get_alive_count() -> int:
	return get_tree().get_nodes_in_group("enemy").size()


# Обычный спавн ограничен лимитом волны, но не больше общего предела
func get_alive_limit() -> int:
	if current_wave == null:
		return max_enemies
	return mini(current_wave.max_alive, max_enemies)


# Отставшие монстры переносятся в свободную точку за краем экрана. Маг не переносится:
# он появляется рядом с игроком и сам за ним идёт. Возвращает, сколько монстров перенесено
func relocate_far_enemies() -> int:
	var player = get_tree().get_first_node_in_group("Player") as Node2D
	if player == null or map_generator == null:
		return 0
	var moved := 0
	var limit := relocate_distance * relocate_distance
	for enemy in get_tree().get_nodes_in_group("enemy"):
		var body := enemy as Node2D
		if body == null or body.is_queued_for_deletion() or body.is_in_group("boss"):
			continue
		if body.global_position.distance_squared_to(player.global_position) <= limit:
			continue
		var point := get_spawn_position(player)
		if point.is_finite():
			body.global_position = point
			if body is CharacterBody2D:
				body.velocity = Vector2.ZERO
			moved += 1
	return moved


# Монстры появляются в доступной клетке подземелья за пределами экрана.
# Прямая видимость не нужна: до игрока они дойдут по коридорам
func get_spawn_position(player: Node2D) -> Vector2:
	# Камера отдалена (zoom 0.8): от игрока видно ~400×225 px, поэтому спавн дальше края экрана
	return map_generator.get_random_spawn_position(player.global_position, 480, 620)


# Обычный спавн держит лимит живых монстров волны. Пачки и сильные скелеты — события, им лимит
# волны не указ, но общий предел max_enemies действует и на них. Маг появляется всегда
func _on_timer_timeout():
	if current_wave == null or get_alive_count() >= get_alive_limit():
		return
	spawn_enemy()


func spawn_elite():
	if elite_scene != null:
		spawn_enemy(elite_scene, true)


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

	if get_alive_count() >= max_enemies:
		return

	var chosen_mob = scene if scene != null else enemy_pool.pick_mob()
	if chosen_mob == null:
		return

	var spawn_position = get_spawn_position(player)
	if not spawn_position.is_finite():
		return

	var back_layer = get_tree().get_first_node_in_group("BackLayer")
	if back_layer == null:
		return

	var enemy = chosen_mob.instantiate() as Node2D
	if elite:
		enemy.elite = true   # до add_child: в _ready скелет станет сильным
	back_layer.add_child(enemy)
	enemy.global_position = spawn_position


func on_level_up(current_lvl: int):
	player_level = current_lvl
	update_spawn_time()
