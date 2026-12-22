extends Resource
class_name StatEffect
# Что улучшение меняет у игрока: одна характеристика, на сколько и на каких уровнях.
# Эффекты лежат в AbillityUpgrade.stat_effects, игрок пересчитывает по ним свои
# характеристики после каждого выбранного улучшения (Player.apply_stat_effects).
#
# Пример — «Health»: +10% здоровья на 1-м и 4-м уровне, +1 регенерации на 2-м и 5-м,
# +10% сопротивления урону на 3-м и 6-м — это три эффекта с levels [1, 4], [2, 5], [3, 6]

enum Stat { MOVE_SPEED, MAX_STAMINA, STAMINA_REGEN, MAX_HEALTH, HEALTH_REGEN, DAMAGE_RESISTANCE }

@export var stat: Stat
@export var amount := 0.1             # прибавка за каждое срабатывание
@export var is_percent := true        # true — доля базового значения (0.1 = +10%), false — прибавка как есть
@export var levels: Array[int] = []   # на каких уровнях улучшения срабатывает; пусто — на каждом


# Сколько раз эффект сработал к этому уровню улучшения
func get_stacks(level: int) -> int:
	if levels.is_empty():
		return maxi(level, 0)
	var stacks := 0
	for effect_level in levels:
		if effect_level <= level:
			stacks += 1
	return stacks


# Суммарные бонусы всех взятых улучшений: Stat -> {"percent": доля от базы, "flat": прибавка}.
# current_upgrades — словарь UpgradeManager: id -> {"upgrade": AbillityUpgrade, "quantity": уровень}
static func collect(current_upgrades: Dictionary) -> Dictionary:
	var bonuses := {}
	for stat_value in Stat.values():
		bonuses[stat_value] = {"percent": 0.0, "flat": 0.0}
	for id in current_upgrades:
		var upgrade := current_upgrades[id]["upgrade"] as AbillityUpgrade
		var level: int = current_upgrades[id]["quantity"]
		if upgrade == null:
			continue
		for effect in upgrade.stat_effects:
			if effect == null:
				continue
			var total := effect.amount * effect.get_stacks(level)
			bonuses[effect.stat]["percent" if effect.is_percent else "flat"] += total
	return bonuses


# Значение характеристики с бонусом: база × (1 + доля) + прибавка
static func apply(base: float, bonus: Dictionary) -> float:
	return base * (1.0 + bonus["percent"]) + bonus["flat"]
