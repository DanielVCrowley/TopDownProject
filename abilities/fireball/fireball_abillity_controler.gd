extends Node
# Огненный шар: раз в несколько секунд летит в ближайшего монстра, прошивает 2–3 врагов
# и взрывается. Контроллер уже стоит в player.tscn и ждёт карточку «fireball_abillity».
# Поэтому сама карточка — обычное AbillityUpgrade, а не NewAbillity: иначе игроку
# добавилась бы ещё одна сцена из new_abillity_scene.
#
# Уровни шара (улучшение «fireball_level», 6 уровней, появляется после открытия шара).
# Каждый уровень: урон +10% (на 4-м +25%), перезарядка −5%, скорость полёта +7%, и дополнительно:
#   1 — два шара, 2 — радиус взрыва +25%, 3 — три шара,
#   4 — урон +25% вместо 10%, 5 — четыре шара, 6 — радиус взрыва ещё +25%
# Шары залпа летят в разных ближайших монстров; если монстров меньше — веером

const UNLOCK_ID := "fireball_abillity"
const LEVEL_ID := "fireball_level"
const SPREAD_ANGLE := deg_to_rad(14.0)   # отклонение «лишних» шаров веером

@export var fireball_abillity: PackedScene
@export var base_damage := 10.0
@export var explosion_bonus := 0.25    # прибавка к радиусу взрыва на 2-м и 6-м уровне
@export var launch_stagger := 0.12     # шары залпа вылетают друг за другом, сек

@onready var timer = $Timer

var is_enabled = false
var fireball_level := 0
var default_cooldown := 4.0
var base_speed := 150.0
# Шары залпа, которые ещё не вылетели: {"time": через сколько, "target": монстр, "angle": отклонение}
var pending_shots: Array[Dictionary] = []


func _ready():
	timer.stop()
	default_cooldown = timer.wait_time
	var sample = fireball_abillity.instantiate() as FireballAbillity
	base_speed = sample.speed
	sample.free()
	Global.abillity_upgrade_added.connect(on_upgrade_added)


func _process(delta):
	for i in range(pending_shots.size() - 1, -1, -1):
		pending_shots[i]["time"] -= delta
		if pending_shots[i]["time"] <= 0.0:
			var shot: Dictionary = pending_shots[i]
			pending_shots.remove_at(i)
			launch(shot)


# ---------------------------------------------------------------- параметры уровня

func get_damage() -> float:
	var multiplier := 1.0 + 0.10 * fireball_level
	if fireball_level >= 4:
		multiplier += 0.15   # 4-й уровень даёт +25% вместо +10%
	return base_damage * multiplier


func get_cooldown() -> float:
	return default_cooldown * (1.0 - 0.05 * fireball_level)


func get_speed() -> float:
	return base_speed * (1.0 + 0.07 * fireball_level)


func get_fireball_count() -> int:
	if fireball_level >= 5:
		return 4
	if fireball_level >= 3:
		return 3
	if fireball_level >= 1:
		return 2
	return 1


func get_explosion_scale() -> float:
	var explosion := 1.0
	if fireball_level >= 2:
		explosion += explosion_bonus
	if fireball_level >= 6:
		explosion += explosion_bonus
	return explosion


# ---------------------------------------------------------------- залп

# count ближайших к точке монстров, от ближнего к дальнему
func get_closest_enemies(from_pos: Vector2, count: int) -> Array[Node2D]:
	var enemies: Array[Node2D] = []
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy is Node2D:
			enemies.append(enemy)
	enemies.sort_custom(func(a: Node2D, b: Node2D):
		return from_pos.distance_squared_to(a.global_position) < from_pos.distance_squared_to(b.global_position))
	return enemies.slice(0, count)


func _on_timer_timeout():
	var player = get_tree().get_first_node_in_group("Player") as Node2D
	if player == null:
		return

	var count := get_fireball_count()
	var targets := get_closest_enemies(player.global_position, count)
	if targets.is_empty():
		return

	for i in count:
		# Монстров меньше, чем шаров: лишние летят в тех же, но веером — по очереди справа и слева
		var round_index := floori(i / float(targets.size()))
		var side := 1.0 if round_index % 2 == 1 else -1.0
		var angle := SPREAD_ANGLE * side * ceili(round_index / 2.0)
		pending_shots.append({"time": i * launch_stagger, "target": targets[i % targets.size()], "angle": angle})


func launch(shot: Dictionary):
	var player = get_tree().get_first_node_in_group("Player") as Node2D
	var front_layer = get_tree().get_first_node_in_group("FrontLayer")
	if player == null or front_layer == null:
		return
	# Цель могла умереть, пока ждала своей очереди — тогда летим в ближайшего
	var target = shot["target"]
	if not is_instance_valid(target) or target.is_queued_for_deletion():
		var closest := get_closest_enemies(player.global_position, 1)
		if closest.is_empty():
			return
		target = closest[0]
	var direction: Vector2 = (target.global_position - player.global_position).normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT

	var fireball_abillity_instance = fireball_abillity.instantiate() as FireballAbillity
	fireball_abillity_instance.speed = get_speed()
	fireball_abillity_instance.explosion_scale = get_explosion_scale()
	front_layer.add_child(fireball_abillity_instance)

	fireball_abillity_instance.global_position = player.global_position
	fireball_abillity_instance.set_direction(direction.rotated(shot["angle"]))
	fireball_abillity_instance.hit_box_component.damage = get_damage()
	fireball_abillity_instance.hit_box_component.source = &"fireball"


func on_upgrade_added(upgrade: AbillityUpgrade, current_upgrades: Dictionary):
	if upgrade.id == UNLOCK_ID and not is_enabled:
		is_enabled = true
		timer.start(get_cooldown())
	elif upgrade.id == LEVEL_ID:
		fireball_level = current_upgrades[LEVEL_ID]["quantity"]
		# Повторяющийся таймер берёт новое время со следующего цикла
		timer.wait_time = get_cooldown()
