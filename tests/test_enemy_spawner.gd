extends "res://tests/test_case.gd"
# Лимит врагов и перенос отставших (BL-20). Уровень один на все тесты файла,
# обычный спавн выключен, чтобы число монстров менялось только в самих тестах

var level: Node
var spawner: Node
var player: Node2D
var map: Node2D


func before_all():
	level = await add_level()
	spawner = level.get_node("EnemySpawner")
	player = level.get_node("%Player")
	map = level.get_node("MapGenerator")
	spawner.set_process(false)
	spawner.timer.stop()
	player.health_companent.max_health = 1e9
	player.health_companent.current_health = 1e9


func before_each():
	for enemy in tree.get_nodes_in_group("enemy"):
		enemy.queue_free()
	await frames(1)
	spawner.burst_left = 0
	spawner.max_enemies = 200


func alive() -> int:
	return tree.get_nodes_in_group("enemy").filter(func(e): return not e.is_queued_for_deletion()).size()


func test_global_cap_stops_every_kind_of_spawn():
	spawner.max_enemies = 5
	for i in 10:
		spawner.spawn_enemy()
	check_eq(alive(), 5, "обычный спавн упёрся в предел")
	spawner.spawn_elite()
	spawner.burst_left = 10
	spawner.burst_time_left = 0.0
	spawner._process(1.0)   # пачка пытается выпустить всех сразу
	check_eq(alive(), 5, "сильный скелет и пачка тоже не превышают предел")


func test_wave_limit_is_capped_by_global_limit():
	spawner.max_enemies = 10
	check_eq(spawner.get_alive_limit(), mini(spawner.current_wave.max_alive, 10), "лимит волны не выше общего")
	spawner.max_enemies = 1000
	check_eq(spawner.get_alive_limit(), spawner.current_wave.max_alive, "при большом пределе действует лимит волны")


func test_far_enemy_is_moved_near_player():
	spawner.spawn_enemy()
	spawner.spawn_enemy()
	var enemies := tree.get_nodes_in_group("enemy")
	check_eq(enemies.size(), 2, "появились два монстра")
	if enemies.size() < 2:
		return
	var far: Node2D = enemies[0]
	var near: Node2D = enemies[1]
	far.global_position = player.global_position + Vector2(spawner.relocate_distance + 500.0, 0.0)
	near.global_position = player.global_position + Vector2(150.0, 0.0)
	var near_position := near.global_position
	check_eq(spawner.relocate_far_enemies(), 1, "перенесён один монстр")
	var distance := far.global_position.distance_to(player.global_position)
	check(distance >= 480.0 and distance <= 620.0, "отставший теперь за краем экрана (%.0f px)" % distance)
	check(map.is_inside_map(far.global_position), "и стоит на проходимой клетке")
	check_eq(near.global_position, near_position, "ближний монстр остался на месте")


func test_boss_is_never_moved():
	var boss := CharacterBody2D.new()
	boss.add_to_group("enemy")
	boss.add_to_group("boss")
	level.get_tree().get_first_node_in_group("BackLayer").add_child(boss)
	var far_position := player.global_position + Vector2(spawner.relocate_distance * 2.0, 0.0)
	boss.global_position = far_position
	check_eq(spawner.relocate_far_enemies(), 0, "никого не перенесли")
	check_eq(boss.global_position, far_position, "маг остался на месте")
	boss.free()


func test_relocation_runs_on_its_own():
	spawner.spawn_enemy()
	var enemies := tree.get_nodes_in_group("enemy")
	if not check_eq(enemies.size(), 1, "появился монстр"):
		return
	var enemy: Node2D = enemies[0]
	enemy.global_position = player.global_position + Vector2(0.0, spawner.relocate_distance + 400.0)
	spawner.set_process(true)
	var moved: bool = await wait_until(func(): return enemy.global_position.distance_to(player.global_position) < spawner.relocate_distance, spawner.relocate_interval + 1.0)
	spawner.set_process(false)
	spawner.timer.stop()
	check(moved, "спавнер сам перенёс отставшего за %.1f с" % (spawner.relocate_interval + 1.0))
