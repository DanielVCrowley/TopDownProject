extends "res://tests/test_case.gd"
# ExpirienceManager: кривая опыта, перенос излишка, несколько уровней за раз (BL-12)


func make_manager(base := 1.0, step := 5.0, growth := 0.0) -> ExpirienceManager:
	var manager := ExpirienceManager.new()
	manager.base_target = base
	manager.target_step = step
	manager.target_step_growth = growth
	add_node(manager)
	return manager


func test_default_curve_is_linear():
	var manager := make_manager()
	var targets := []
	for level in range(1, 5):
		targets.append(manager.get_target(level))
	check_eq(str(targets), str([1.0, 6.0, 11.0, 16.0]), "цели уровней 1–4")


func test_growth_makes_curve_steeper():
	var manager := make_manager(1.0, 5.0, 0.5)
	var targets := []
	for level in range(1, 6):
		targets.append(manager.get_target(level))
	check_eq(str(targets), str([1.0, 6.0, 11.5, 17.5, 24.0]), "цели уровней 1–5 с ростом шага 0.5")


func test_target_is_never_below_one():
	var manager := make_manager(0.0, -5.0)
	check_near(manager.get_target(3), 1.0, "цель не меньше 1")


func test_excess_carries_over_across_several_levels():
	var manager := make_manager()
	var levels := []
	manager.level_up.connect(func(level): levels.append(level))
	manager.on_exp_potion_collected(20.0)   # 1 + 6 + 11 = 18 → 4-й уровень и 2 опыта сверху
	check_eq(manager.current_lvl, 4, "уровень после 20 опыта")
	check_near(manager.current_expirience, 2.0, "излишек перенесён")
	check_near(manager.target_expirience, 16.0, "цель 4-го уровня")
	check_eq(str(levels), str([2, 3, 4]), "level_up пришёл для каждого уровня")
	check_near(manager.get_progress(), 2.0 / 16.0, "заполненность полоски")


func test_multiplier_scales_every_bottle():
	var manager := make_manager()
	manager.experience_multiplier = 2.0
	manager.on_exp_potion_collected(0.5)
	check_eq(manager.current_lvl, 2, "0.5 опыта ×2 — ровно цель 1-го уровня")
	check_near(manager.current_expirience, 0.0, "без излишка")


func test_bottle_can_give_more_than_one():
	var manager := make_manager()
	manager.on_exp_potion_collected(3.0)
	check_eq(manager.current_lvl, 2, "бутылка на 3 опыта")
	check_near(manager.current_expirience, 2.0, "излишек после 1-го уровня")


func test_stopped_manager_ignores_experience():
	var manager := make_manager()
	manager.stop()
	manager.on_exp_potion_collected(100.0)
	check_eq(manager.current_lvl, 1, "после смерти игрока уровень не растёт")
	check_near(manager.current_expirience, 0.0, "и опыт не копится")


func test_experience_arrives_through_global_signal():
	var manager := make_manager()
	tree.root.get_node("Global").expirience_collected.emit(1.0)
	check_eq(manager.current_lvl, 2, "бутылка через Global.expirience_collected")
