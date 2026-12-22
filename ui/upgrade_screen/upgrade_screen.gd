extends CanvasLayer
class_name UpgradeScreen

signal upgrade_selected
signal closed   # экран ушёл и снял паузу: можно показывать следующий

@export var upgrade_card_scene: PackedScene
@onready var card_container = $MarginContainer/CardContainer
@onready var animation_player = $AnimationPlayer
@onready var color_rect = $ColorRect

const LEVEL_UP_BANNER = preload("res://ui/upgrade_screen/level_up_banner.gd")
const CARDS_DIM_ALPHA := 0.78   # затемнение под карточками; во время «LVL UP» — слабее (анимация "in")


func _ready():
	# Слои CanvasLayer с одинаковым layer рисуются по индексу узла у своего родителя:
	# экран — первый ребёнок UpgradeManager, поэтому без этого HUD уровня рисовался поверх карточек
	layer = 2
	get_tree().paused = true



# levels — какой уровень даст каждая карточка (для улучшений с уровнями)
func set_abillity_upgrades(upgrades: Array[AbillityUpgrade], levels: Array[int] = []):
	# Сначала анимация повышения уровня, потом карточки
	var banner = LEVEL_UP_BANNER.new()
	add_child(banner)
	move_child(banner, color_rect.get_index() + 1)
	await banner.finished

	create_tween().tween_property(color_rect, "modulate:a", CARDS_DIM_ALPHA, 0.2)
	var delay = 0
	for i in upgrades.size():
		var upgrade := upgrades[i]
		var upgrade_card_instance = upgrade_card_scene.instantiate() as AbillityUpgradeCard
		card_container.add_child(upgrade_card_instance)
		upgrade_card_instance.set_abillity_upgrade(upgrade, levels[i] if i < levels.size() else 1)
		upgrade_card_instance.play_in(delay)
		upgrade_card_instance.card_selected.connect(on_upgrade_selected.bind(upgrade))
		delay += 0.1
		


func on_upgrade_selected(upgrade:AbillityUpgrade):
	upgrade_selected.emit(upgrade)
	animation_player.play("out")
	await  animation_player.animation_finished
	get_tree().paused = false
	closed.emit()
	queue_free()
