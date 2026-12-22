extends "res://tests/test_case.gd"
# EnemyPool (состав волны) и таблица волн waves.tres (BL-11, BL-20)

const SPAWNER_SCENE := "res://managers/enemy_spawner/enemy_spawner.tscn"
const RUN_LENGTH := 15 * 60.0


func test_single_mob_is_always_picked():
	var pool := EnemyPool.new()
	pool.add_mob("eye", 5)
	for i in 20:
		check_eq(pool.pick_mob(), "eye", "единственный монстр")


func test_weights_are_respected():
	seed(777)
	var pool := EnemyPool.new()
	pool.add_mob("eye", 25)
	pool.add_mob("skeleton", 75)
	var skeletons := 0
	for i in 4000:
		if pool.pick_mob() == "skeleton":
			skeletons += 1
	var share := skeletons / 4000.0
	check(share > 0.71 and share < 0.79, "скелет с весом 75 из 100 выпал в %.1f%% случаев" % (share * 100.0))


func test_empty_pool_returns_null():
	check_eq(EnemyPool.new().pick_mob(), null, "пустой пул")


func test_wave_table_is_valid():
	var spawner = load(SPAWNER_SCENE).instantiate()
	var waves: Array = spawner.wave_table.get_sorted_waves()
	check(waves.size() >= 2, "в таблице больше одной волны")
	if waves.is_empty():
		spawner.free()
		return
	check_eq(waves[0].get_start_time(), 0.0, "первая волна начинается сразу")
	var previous := -1.0
	for wave in waves:
		var label := "волна «%s» (%s)" % [wave.name, wave.get_start_text()]
		check(wave.get_start_time() > previous, "%s: волны идут по возрастанию времени" % label)
		check(wave.get_start_time() < RUN_LENGTH, "%s: начинается до конца забега" % label)
		check(wave.spawn_interval > 0.0, "%s: интервал спавна больше нуля" % label)
		check(wave.max_alive > 0, "%s: лимит живых больше нуля" % label)
		check(wave.max_alive <= spawner.max_enemies, "%s: лимит волны %d не выше общего предела %d" % [label, wave.max_alive, spawner.max_enemies])
		var weights := 0
		for enemy in wave.enemies:
			check(enemy != null and enemy.scene != null, "%s: у каждого монстра есть сцена" % label)
			if enemy != null:
				weights += enemy.weight
		check(weights > 0, "%s: в составе есть монстры с весом" % label)
		previous = wave.get_start_time()
	spawner.free()


# BL-11: новое событие или состав каждые 2–3 минуты — промежутки не длиннее трёх минут
func test_waves_change_at_least_every_three_minutes():
	var spawner = load(SPAWNER_SCENE).instantiate()
	var times: Array[float] = []
	for wave in spawner.wave_table.get_sorted_waves():
		times.append(wave.get_start_time())
	times.append(RUN_LENGTH)
	for i in range(1, times.size()):
		check(times[i] - times[i - 1] <= 180.0, "промежуток %.0f–%.0f с длиннее трёх минут" % [times[i - 1], times[i]])
	spawner.free()
