extends "res://tests/test_case.gd"
# UpgradePool: веса, выбор без повторов на одном экране, пустой пул


func make_pool(weights: Dictionary) -> UpgradePool:
	var pool := UpgradePool.new()
	for upgrade in weights:
		pool.add_upgrade(upgrade, weights[upgrade])
	return pool


func test_weight_sum_follows_add_and_remove():
	var pool := make_pool({"a": 10, "b": 30})
	check_eq(pool.weight_sum, 40, "сумма весов после добавления")
	check(pool.has_upgrade("a") and pool.has_upgrade("b"), "обе карточки в пуле")
	pool.remove_upgrade("a")
	check_eq(pool.weight_sum, 30, "сумма весов после удаления")
	check(not pool.has_upgrade("a"), "удалённой карточки нет в пуле")
	check_eq(pool.upgrades.size(), 1, "в пуле осталась одна карточка")


func test_pick_skips_already_chosen():
	var pool := make_pool({"a": 10, "b": 10, "c": 10})
	for i in 50:
		check_eq(pool.pick_upgrade(["a", "b"]), "c", "выбрано всё, кроме c")


func test_pick_returns_null_when_nothing_left():
	var pool := make_pool({"a": 10, "b": 10})
	check_eq(pool.pick_upgrade(["a", "b"]), null, "все карточки уже на экране")
	check_eq(UpgradePool.new().pick_upgrade([]), null, "пустой пул")


func test_weights_are_respected():
	seed(12345)
	var pool := make_pool({"often": 90, "rare": 10})
	var often := 0
	for i in 4000:
		if pool.pick_upgrade([]) == "often":
			often += 1
	var share := often / 4000.0
	check(share > 0.86 and share < 0.94, "карточка с весом 90 из 100 выпала в %.1f%% случаев" % (share * 100.0))
