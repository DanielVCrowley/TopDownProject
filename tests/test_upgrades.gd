extends "res://tests/test_case.gd"
# Улучшения как данные (BL-17): файлы в upgrades/data, эффекты StatEffect, пул UpgradeManager.
# Здесь же случай из BL-02: всё прокачано — экран не открывается и игра не встаёт на вечную паузу

const DATA_DIR := "res://upgrades/data"
const MANAGER_SCENE := "res://upgrades/upgrade_manager.tscn"


func load_all() -> Dictionary:
	var by_id := {}
	for upgrade in preload("res://upgrades/upgrade_manager.gd").load_upgrades(DATA_DIR):
		by_id[upgrade.id] = upgrade
	return by_id


func make_manager() -> Node:
	var manager = load(MANAGER_SCENE).instantiate()
	add_node(manager)
	return manager


func pool_ids(manager) -> Array:
	var ids := []
	for entry in manager.upgrade_pool.upgrades:
		ids.append(entry["upgrade"].id)
	ids.sort()
	return ids


func screens(manager) -> Array:
	return manager.get_children().filter(func(child): return child is UpgradeScreen and not child.is_queued_for_deletion())


# ---------------------------------------------------------------- данные

func test_every_file_is_a_valid_upgrade():
	var files := Array(ResourceLoader.list_directory(DATA_DIR)).filter(func(f): return not f.ends_with("/"))
	var upgrades: Array[AbillityUpgrade] = preload("res://upgrades/upgrade_manager.gd").load_upgrades(DATA_DIR)
	check_eq(upgrades.size(), files.size(), "каждый файл в upgrades/data — улучшение")
	var ids := {}
	for upgrade in upgrades:
		var label := "«%s»" % upgrade.id
		check(upgrade.id != "", "у улучшения есть id")
		check(not ids.has(upgrade.id), "%s: id не повторяется" % label)
		ids[upgrade.id] = upgrade
		check(upgrade.name != "", "%s: есть название" % label)
		check(upgrade.weight > 0, "%s: вес больше нуля" % label)
		if not upgrade.level_descriptions.is_empty():
			check_eq(upgrade.level_descriptions.size(), upgrade.max_quantity, "%s: описаний уровней столько же, сколько уровней" % label)
		for effect in upgrade.stat_effects:
			check(effect != null, "%s: пустой эффект" % label)
	for upgrade in upgrades:
		var required := upgrade.required_upgrade_id
		if required == "":
			continue
		check(ids.has(required), "«%s» ждёт «%s», а такого улучшения нет" % [upgrade.id, required])
		check(ids.has(required) and ids[required].required_upgrade_id != upgrade.id, "«%s» и «%s» ждут друг друга" % [upgrade.id, required])


func test_stat_effect_stacks_on_listed_levels():
	var every := StatEffect.new()
	var listed := StatEffect.new()
	listed.levels = [2, 5]
	var stacks_every := []
	var stacks_listed := []
	for level in range(0, 7):
		stacks_every.append(every.get_stacks(level))
		stacks_listed.append(listed.get_stacks(level))
	check_eq(str(stacks_every), str([0, 1, 2, 3, 4, 5, 6]), "эффект без списка уровней — на каждом")
	check_eq(str(stacks_listed), str([0, 0, 1, 1, 1, 2, 2]), "эффект на 2-м и 5-м уровне")


# Эффекты из health_regen.tres дают то же, что старая формула в player.gd
func test_health_upgrade_matches_old_formula():
	var health: AbillityUpgrade = load_all()["health"]
	for level in range(1, 7):
		var bonuses := StatEffect.collect({"health": {"upgrade": health, "quantity": level}})
		check_near(bonuses[StatEffect.Stat.MAX_HEALTH]["percent"], ceili(level / 3.0) * 0.1, "здоровье на %d-м уровне" % level)
		check_near(bonuses[StatEffect.Stat.HEALTH_REGEN]["flat"], ceili((level - 1) / 3.0), "регенерация на %d-м уровне" % level)
		check_near(bonuses[StatEffect.Stat.DAMAGE_RESISTANCE]["flat"], floori(level / 3.0) * 0.1, "сопротивление на %d-м уровне" % level)


func test_move_speed_upgrade_matches_old_formula():
	var move_speed: AbillityUpgrade = load_all()["move_speed"]
	for level in range(1, 7):
		var bonuses := StatEffect.collect({"move_speed": {"upgrade": move_speed, "quantity": level}})
		for stat in [StatEffect.Stat.MOVE_SPEED, StatEffect.Stat.MAX_STAMINA, StatEffect.Stat.STAMINA_REGEN]:
			check_near(bonuses[stat]["percent"], level * 0.1, "%s на %d-м уровне" % [StatEffect.Stat.keys()[stat], level])
	check_near(StatEffect.apply(100.0, {"percent": 0.6, "flat": 0.0}), 160.0, "база 100 и +60%")
	check_near(StatEffect.apply(1.0, {"percent": 0.0, "flat": 2.0}), 3.0, "база 1 и +2")


func test_card_text_depends_on_level_not_shared_state():
	var sword: AbillityUpgrade = load_all()["sword_level"]
	check_eq(sword.get_card_name(3), "Sword  Lv.3", "название карточки 3-го уровня")
	check_eq(sword.get_card_description(1), sword.level_descriptions[0], "описание 1-го уровня")
	check_eq(sword.get_card_description(6), sword.level_descriptions[5], "описание 6-го уровня")


# ---------------------------------------------------------------- пул менеджера

func test_pool_starts_without_dependent_upgrades():
	var manager = make_manager()
	check_eq(str(pool_ids(manager)), str(["fireball_abillity", "health", "move_speed", "sword_level", "throw_axe"]), "карточки в начале забега")


func test_weapon_levels_unlock_after_weapon():
	var manager = make_manager()
	var all := load_all()
	manager.apply_upgrade(all["throw_axe"])
	check("axe_level" in pool_ids(manager), "после топора появились его уровни")
	check(not "throw_axe" in pool_ids(manager), "топор берётся один раз")
	check(not "fireball_level" in pool_ids(manager), "уровни шара ещё закрыты")
	manager.apply_upgrade(all["fireball_abillity"])
	check("fireball_level" in pool_ids(manager), "после шара появились его уровни")


func test_maxed_upgrade_leaves_pool():
	var manager = make_manager()
	var sword: AbillityUpgrade = load_all()["sword_level"]
	for i in sword.max_quantity:
		manager.apply_upgrade(sword)
	check(not "sword_level" in pool_ids(manager), "меч 6-го уровня больше не выпадает")
	check_eq(manager.get_level(sword), sword.max_quantity, "уровень меча")


func test_pick_gives_three_different_cards():
	var manager = make_manager()
	for i in 30:
		var picked: Array = manager.pick_upgrades()
		check_eq(picked.size(), 3, "на экране три карточки")
		var unique := {}
		for upgrade in picked:
			unique[upgrade] = true
		check_eq(unique.size(), picked.size(), "карточки не повторяются")


# BL-02: когда прокачано всё, повышение уровня не открывает экран и не ставит паузу
func test_no_endless_pause_when_everything_is_maxed():
	var manager = make_manager()
	var guard := 0
	while not manager.upgrade_pool.upgrades.is_empty() and guard < 200:
		manager.apply_upgrade(manager.upgrade_pool.upgrades[0]["upgrade"])
		guard += 1
	check(manager.upgrade_pool.upgrades.is_empty(), "всё прокачано")
	manager.on_lvlup(30)
	manager.on_lvlup(31)
	await frames(2)
	check_eq(screens(manager).size(), 0, "экран улучшений не открылся")
	check(not tree.paused, "игра не на паузе")
	check(not manager.is_screen_open, "менеджер не ждёт выбора")
	check_eq(manager.pending_level_ups, 0, "очередь уровней пуста")


# Несколько уровней подряд — экраны по одному, после последнего пауза снята.
# Карточку «нажимаем» так же, как игрок: когда экран её показал
func test_level_ups_show_one_screen_at_a_time():
	var manager = make_manager()
	for level in [2, 3, 4]:
		manager.on_lvlup(level)
	for round_index in 3:
		var open: Array = screens(manager)
		check_eq(open.size(), 1, "открыт ровно один экран (выбор %d)" % (round_index + 1))
		if open.is_empty():
			return
		check(tree.paused, "пока экран открыт, игра на паузе")
		var screen = open[0]
		var screen_id: int = screen.get_instance_id()
		var cards_shown: bool = await wait_until(func():
			var cards: Array = screen.card_container.get_children()
			return not cards.is_empty() and cards.all(func(card): return not card.disabled), 4.0)
		if not check(cards_shown, "экран показал карточки (выбор %d)" % (round_index + 1)):
			return
		var level_before: int = manager.current_upgrades.values().reduce(func(sum, entry): return sum + entry["quantity"], 0)
		screen.card_container.get_child(0).card_selected.emit()
		check(await wait_until(func(): return not is_instance_id_valid(screen_id) or instance_from_id(screen_id).is_queued_for_deletion()), "экран закрылся после выбора")
		var level_after: int = manager.current_upgrades.values().reduce(func(sum, entry): return sum + entry["quantity"], 0)
		check_eq(level_after, level_before + 1, "выбранное улучшение применено")
		await frames(1)
	check_eq(screens(manager).size(), 0, "все экраны пройдены")
	check(not tree.paused, "после последнего выбора пауза снята")
