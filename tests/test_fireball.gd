extends "res://tests/test_case.gd"
# Уровни огненного шара (BL-18): параметры по уровням, открытие карточкой, залп в разных монстров.
# Вместо уровня — маленькая сцена: «игрок», слой для снарядов и неподвижные мишени

const CONTROLLER_SCENE := "res://abilities/fireball/fireball_abillity_controler.tscn"

var controller: Node
var player: Node2D
var front_layer: Node2D


func before_each():
	player = add_node(Node2D.new())
	player.add_to_group("Player")
	front_layer = add_node(Node2D.new())
	front_layer.add_to_group("FrontLayer")
	controller = add_node(load(CONTROLLER_SCENE).instantiate())


func add_target(offset: Vector2) -> Node2D:
	var target: Node2D = add_node(Node2D.new())
	target.add_to_group("enemy")
	target.global_position = player.global_position + offset
	return target


func fireballs() -> Array:
	return front_layer.get_children().filter(func(child): return child is FireballAbillity)


func upgrade(id: String, level: int):
	var resource: AbillityUpgrade = load("res://upgrades/data/%s.tres" % id)
	tree.root.get_node("Global").abillity_upgrade_added.emit(resource, {id: {"upgrade": resource, "quantity": level}})


func test_parameters_by_level():
	# уровень: [шаров, урон, перезарядка, радиус взрыва]
	var expected := {
		0: [1, 10.0, 4.0, 1.0],
		1: [2, 11.0, 3.8, 1.0],
		2: [2, 12.0, 3.6, 1.25],
		3: [3, 13.0, 3.4, 1.25],
		4: [3, 15.5, 3.2, 1.25],
		5: [4, 16.5, 3.0, 1.25],
		6: [4, 17.5, 2.8, 1.5],
	}
	for level in expected:
		controller.fireball_level = level
		var row: Array = expected[level]
		check_eq(controller.get_fireball_count(), row[0], "шаров на %d-м уровне" % level)
		check_near(controller.get_damage(), row[1], "урон на %d-м уровне" % level)
		check_near(controller.get_cooldown(), row[2], "перезарядка на %d-м уровне" % level)
		check_near(controller.get_explosion_scale(), row[3], "радиус взрыва на %d-м уровне" % level)


func test_card_unlocks_and_levels_up_controller():
	check(controller.timer.is_stopped(), "до карточки шар не стреляет")
	upgrade("fireball_abillity", 1)
	check(controller.is_enabled and not controller.timer.is_stopped(), "карточка включила шар")
	upgrade("fireball_level", 3)
	check_eq(controller.fireball_level, 3, "уровень шара")
	check_near(controller.timer.wait_time, 3.4, "перезарядка 3-го уровня")


func test_volley_hits_different_enemies():
	controller.fireball_level = 3   # три шара
	var targets := [add_target(Vector2(100, 0)), add_target(Vector2(0, 120)), add_target(Vector2(-140, 0)), add_target(Vector2(0, -400))]
	controller._on_timer_timeout()
	check(await wait_until(func(): return fireballs().size() >= 3, 2.0), "вылетели три шара")
	await frames(1)
	var directions := fireballs().map(func(f): return f.direction)
	for i in 3:
		var to_target: Vector2 = (targets[i].global_position - player.global_position).normalized()
		check(directions.any(func(d): return d.distance_to(to_target) < 0.01), "шар летит в %d-го ближайшего монстра" % (i + 1))
	var to_far: Vector2 = (targets[3].global_position - player.global_position).normalized()
	check(not directions.any(func(d): return d.distance_to(to_far) < 0.01), "в дальнего монстра шар не летит")
	check_eq(fireballs().size(), 3, "шаров ровно три")


func test_extra_fireballs_fan_out_around_single_enemy():
	controller.fireball_level = 5   # четыре шара
	add_target(Vector2(200, 0))
	controller._on_timer_timeout()
	check(await wait_until(func(): return fireballs().size() >= 4, 2.0), "вылетели четыре шара")
	await frames(1)
	var angles := fireballs().map(func(f): return snappedf(rad_to_deg(f.direction.angle()), 0.1))
	angles.sort()
	check_eq(str(angles), str([-14.0, 0.0, 14.0, 28.0]), "углы веера, градусы")


func test_explosion_is_bigger_on_high_level():
	controller.fireball_level = 6
	add_target(Vector2(30, 0))
	controller._on_timer_timeout()
	check(await wait_until(func(): return not fireballs().is_empty(), 1.0), "шар вылетел")
	var fireball = fireballs()[0]
	fireball.explode_now()
	check_near(fireball.scale.x, 1.5, "взрыв 6-го уровня в 1.5 раза больше")
