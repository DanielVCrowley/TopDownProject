extends Node

@export var experience_manager:ExpirienceManager
@export var upgrade_screen_scene: PackedScene

var upgrade_pool: UpgradePool = UpgradePool.new()

# Меч прокачивается одним улучшением с уровнями (вместо отдельных урона и скорости)
var upgrade_sword_level = preload("res://upgrades/data/sword_level.tres")
var upgrade_throw_axe = preload("res://upgrades/data/throw_axe.tres")
# Топор, как и меч, прокачивается одним улучшением с уровнями (вместо урона, длительности и количества)
var upgrade_axe_level = preload("res://upgrades/data/axe_level.tres")
var upgrade_move_speed = preload("res://upgrades/data/move_speed.tres")
var upgrade_health = preload("res://upgrades/data/health_regen.tres")
var upgrade_fireball_abillity = preload("res://upgrades/data/fireball_abillity.tres")

var current_upgrades = {}
# Уровни, за которые ещё не выбрано улучшение. Несколько уровней подряд (излишек опыта,
# бутылки в одном кадре) показываются по очереди, а не стопкой экранов
var pending_level_ups := 0
var is_screen_open := false


func _ready():
	upgrade_pool.add_upgrade(upgrade_sword_level, 20)
	upgrade_pool.add_upgrade(upgrade_throw_axe, 30)
	upgrade_pool.add_upgrade(upgrade_move_speed, 20)
	upgrade_pool.add_upgrade(upgrade_health, 20)
	upgrade_pool.add_upgrade(upgrade_fireball_abillity, 5)
	
	experience_manager.level_up.connect(on_lvlup)


func apply_upgrade(upgrade: AbillityUpgrade):
	var has_upgrade = current_upgrades.has(upgrade.id)
	if !has_upgrade:
		current_upgrades[upgrade.id] = {
			"upgrade": upgrade,
			"quantity": 1
		}
	
	else:
		current_upgrades[upgrade.id]["quantity"] += 1
		
	update_upgrade_pool(upgrade)
	Global.abillity_upgrade_added.emit(upgrade,current_upgrades)
	if upgrade.max_quantity > 0:
		var current_quantity = current_upgrades[upgrade.id]["quantity"]
		if current_quantity == upgrade.max_quantity:
			upgrade_pool.remove_upgrade(upgrade)


func update_upgrade_pool(chosen_upgrade: AbillityUpgrade):
	if chosen_upgrade.id == upgrade_throw_axe.id:
		upgrade_pool.add_upgrade(upgrade_axe_level, 20)
	elif chosen_upgrade.id == upgrade_fireball_abillity.id:
		pass
	

func pick_upgrades():
	var chosen_upgrades: Array[AbillityUpgrade]
	for i in 3:
		if upgrade_pool.upgrades.size() == chosen_upgrades.size():
			break
		var chosen_upgrade = upgrade_pool.pick_upgrade(chosen_upgrades)
		# Карточка улучшения с уровнями показывает, какой уровень даст выбор
		var current_level = current_upgrades[chosen_upgrade.id]["quantity"] if current_upgrades.has(chosen_upgrade.id) else 0
		chosen_upgrade.next_level = current_level + 1
		chosen_upgrades.append(chosen_upgrade)
	
	return chosen_upgrades


func on_upgrade_selected(upgrade: AbillityUpgrade):
	apply_upgrade(upgrade)


func on_lvlup(current_lvl):
	pending_level_ups += 1
	if not is_screen_open:
		open_next_screen()


func open_next_screen():
	while pending_level_ups > 0:
		pending_level_ups -= 1
		var chosen_upgrades = pick_upgrades()
		# Всё уже прокачано до максимума — выбирать нечего. Экран не открываем:
		# он ставит игру на паузу, а снять её может только выбор карточки
		if chosen_upgrades.is_empty():
			continue
		var upgrade_screen_instance = upgrade_screen_scene.instantiate() as UpgradeScreen
		add_child(upgrade_screen_instance)
		upgrade_screen_instance.set_abillity_upgrades(chosen_upgrades as Array[AbillityUpgrade])
		upgrade_screen_instance.upgrade_selected.connect(on_upgrade_selected)
		upgrade_screen_instance.closed.connect(on_screen_closed)
		is_screen_open = true
		return


func on_screen_closed():
	is_screen_open = false
	if is_inside_tree() and not is_queued_for_deletion():
		open_next_screen()
