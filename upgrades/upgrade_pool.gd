class_name UpgradePool
# Карточки с весами: чем больше вес, тем чаще карточка выпадает

var upgrades: Array[Dictionary] = []
var weight_sum = 0

func add_upgrade(upgrade,weight: int):
	upgrades.append({"upgrade": upgrade, "weight": weight})
	weight_sum += weight



func has_upgrade(upgrade) -> bool:
	return upgrades.any(func(entry): return entry["upgrade"] == upgrade)


func remove_upgrade(applied_upgrade):
	upgrades = upgrades.filter(func(upgrade): return upgrade["upgrade"] != applied_upgrade)
	weight_sum = 0
	for upgrade in upgrades:
		weight_sum += upgrade["weight"]


# Случайная карточка, кроме уже выбранных для этого экрана. null — выбирать не из чего
func pick_upgrade(chosen_upgrades: Array):
	var updated_upgrades: Array[Dictionary] = upgrades
	var updated_weight_sum = weight_sum

	if chosen_upgrades.size() > 0:
		updated_upgrades = []
		updated_weight_sum = 0
		for upgrade in upgrades:
			if upgrade["upgrade"] in chosen_upgrades:
				continue
			updated_upgrades.append(upgrade)
			updated_weight_sum += upgrade["weight"]

	if updated_weight_sum <= 0:
		return null
	var random_weight = randi_range(1, updated_weight_sum)
	for upgrade in updated_upgrades:
		random_weight-= upgrade["weight"]
		if random_weight <= 0:
			return upgrade["upgrade"]
	return null
