extends Node
# Улучшения на повышении уровня. Пул собирается из всех .tres в upgrades_dir:
# вес и условие появления — в самих ресурсах (AbillityUpgrade.weight, required_upgrade_id),
# поэтому новое улучшение добавляется одним файлом, без правок этого скрипта

@export var experience_manager:ExpirienceManager
@export var upgrade_screen_scene: PackedScene
@export_dir var upgrades_dir := "res://upgrades/data"

var upgrade_pool: UpgradePool = UpgradePool.new()
var all_upgrades: Array[AbillityUpgrade] = []

var current_upgrades = {}
# Уровни, за которые ещё не выбрано улучшение. Несколько уровней подряд (излишек опыта,
# бутылки в одном кадре) показываются по очереди, а не стопкой экранов
var pending_level_ups := 0
var is_screen_open := false


func _ready():
	all_upgrades = load_upgrades(upgrades_dir)
	for upgrade in all_upgrades:
		if upgrade.required_upgrade_id == "":
			add_to_pool(upgrade)

	if experience_manager != null:
		experience_manager.level_up.connect(on_lvlup)


# Все улучшения из папки, по имени файла — чтобы порядок не зависел от файловой системы.
# ResourceLoader.list_directory видит ресурсы и в экспортированной игре, где .tres хранятся иначе
static func load_upgrades(dir: String) -> Array[AbillityUpgrade]:
	var result: Array[AbillityUpgrade] = []
	var files := Array(ResourceLoader.list_directory(dir))
	files.sort()
	for file: String in files:
		if file.ends_with("/"):
			continue
		var resource = load(dir.path_join(file))
		if resource is AbillityUpgrade:
			result.append(resource)
		else:
			push_warning("upgrades: %s — не AbillityUpgrade, пропускаю" % file)
	return result


func add_to_pool(upgrade: AbillityUpgrade):
	if upgrade.weight <= 0 or upgrade_pool.has_upgrade(upgrade):
		return
	if upgrade.max_quantity > 0 and get_level(upgrade) >= upgrade.max_quantity:
		return
	upgrade_pool.add_upgrade(upgrade, upgrade.weight)


func get_level(upgrade: AbillityUpgrade) -> int:
	return current_upgrades[upgrade.id]["quantity"] if current_upgrades.has(upgrade.id) else 0


func apply_upgrade(upgrade: AbillityUpgrade):
	var has_upgrade = current_upgrades.has(upgrade.id)
	if !has_upgrade:
		current_upgrades[upgrade.id] = {
			"upgrade": upgrade,
			"quantity": 1
		}

	else:
		current_upgrades[upgrade.id]["quantity"] += 1

	if !has_upgrade:
		unlock_dependent_upgrades(upgrade)
	Global.abillity_upgrade_added.emit(upgrade,current_upgrades)
	if upgrade.max_quantity > 0:
		var current_quantity = current_upgrades[upgrade.id]["quantity"]
		if current_quantity >= upgrade.max_quantity:
			upgrade_pool.remove_upgrade(upgrade)


# Карточки, которые ждали это улучшение (уровни топора ждут сам топор), попадают в пул
func unlock_dependent_upgrades(taken: AbillityUpgrade):
	for upgrade in all_upgrades:
		if upgrade.required_upgrade_id == taken.id:
			add_to_pool(upgrade)


func pick_upgrades() -> Array[AbillityUpgrade]:
	var chosen_upgrades: Array[AbillityUpgrade] = []
	for i in 3:
		if upgrade_pool.upgrades.size() == chosen_upgrades.size():
			break
		var chosen_upgrade = upgrade_pool.pick_upgrade(chosen_upgrades)
		if chosen_upgrade == null:
			break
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
		# Карточка улучшения с уровнями показывает, какой уровень даст выбор
		var levels: Array[int] = []
		for upgrade in chosen_upgrades:
			levels.append(get_level(upgrade) + 1)
		var upgrade_screen_instance = upgrade_screen_scene.instantiate() as UpgradeScreen
		add_child(upgrade_screen_instance)
		upgrade_screen_instance.set_abillity_upgrades(chosen_upgrades, levels)
		upgrade_screen_instance.upgrade_selected.connect(on_upgrade_selected)
		upgrade_screen_instance.closed.connect(on_screen_closed)
		is_screen_open = true
		return


func on_screen_closed():
	is_screen_open = false
	if is_inside_tree() and not is_queued_for_deletion():
		open_next_screen()
