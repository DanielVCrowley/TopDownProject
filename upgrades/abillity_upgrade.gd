extends Resource
class_name AbillityUpgrade
# Карточка улучшения. Всё, что о ней нужно знать игре, лежит в .tres в upgrades/data:
# UpgradeManager сам собирает оттуда пул, так что новое улучшение — это новый файл.
#   weight / required_upgrade_id — как часто и с какого момента карточка выпадает;
#   stat_effects — что она меняет у игрока (скорость, здоровье...);
#   оружие (NewAbillity) добавляет игроку сцену, а уровни оружия (sword_level, axe_level,
#   fireball_level) читает контроллер этого оружия по id


@export var id: String
@export var name: String
@export var max_quantity: int   # сколько раз можно взять; 0 — без ограничения
@export_multiline var description: String
# Для улучшений с уровнями: описание каждого уровня (1-й элемент — уровень 1).
# Если список пуст, карточка показывает обычное description
@export_multiline var level_descriptions: Array[String] = []

@export_group("Пул")
@export var weight := 20                  # шанс выпасть относительно других карточек; 0 — не выпадает
@export var required_upgrade_id := ""     # карточка появляется только после этой (axe_level — после throw_axe)

@export_group("Эффект")
@export var stat_effects: Array[StatEffect] = []


func get_card_name(level := 1) -> String:
	if level_descriptions.is_empty():
		return name
	return "%s  Lv.%d" % [name, level]


func get_card_description(level := 1) -> String:
	if level_descriptions.is_empty():
		return description
	return level_descriptions[clampi(level - 1, 0, level_descriptions.size() - 1)]
