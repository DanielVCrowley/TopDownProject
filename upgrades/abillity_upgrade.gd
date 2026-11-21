extends Resource
class_name AbillityUpgrade


@export var id: String
@export var name: String
@export var max_quantity: int
@export_multiline var description: String
# Для улучшений с уровнями: описание каждого уровня (1-й элемент — уровень 1).
# Если список пуст, карточка показывает обычное description
@export_multiline var level_descriptions: Array[String] = []

# Какой уровень даст выбор этой карточки — выставляет UpgradeManager перед показом
var next_level := 1


func get_card_name() -> String:
	if level_descriptions.is_empty():
		return name
	return "%s  Lv.%d" % [name, next_level]


func get_card_description() -> String:
	if level_descriptions.is_empty():
		return description
	return level_descriptions[clampi(next_level - 1, 0, level_descriptions.size() - 1)]
