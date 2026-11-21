extends Node
# Меч бросается по ЛКМ в сторону курсора. Таймер — перезарядка между бросками.
# Зажатая ЛКМ бросает меч каждый раз, когда перезарядка закончилась.
#
# Уровни меча (улучшение «sword_level», 6 уровней). Каждый уровень:
# урон +10% (на 4-м +25%), перезарядка −5%, размер +3%, дальность +7%, и дополнительно:
#   1 — два меча, 2 — пробивает на одну цель больше, 3 — три меча,
#   4 — урон +25% вместо 10%, 5 — четыре меча, 6 — пробивает на одну цель больше

const SWORD_LEVEL_ID := "sword_level"

@export var attack_abillity: PackedScene   # сцена летящего меча (SwordProjectile)
@export var base_damage := 5.0
@export var base_targets := 2              # пробивает одну цель: поражает двух врагов
@export var target_gap := 10.0             # боковой зазор между мечами в точке клика, px
@export var base_distance := 200.0         # дальность полёта на 0-м уровне, px

# Где появляется каждый меч относительно направления броска: 1-й — спереди, 2-й — справа,
# 3-й — слева, 4-й — сзади. Все летят в точку клика; боковые — с зазором вправо и влево
const SPAWN_ANGLES := [0.0, PI / 2, -PI / 2, PI]
const GAP_SIGNS := [0.0, 1.0, -1.0, 0.0]
@export var launch_stagger := 0.04         # мечи вылетают с небольшой задержкой друг за другом

@onready var timer = $Timer

var sword_level := 0
var default_cooldown
var holding := false   # ЛКМ зажата, и нажатие не было перехвачено интерфейсом


func _ready():
	Global.abillity_upgrade_added.connect(on_upgrade_added)
	default_cooldown = timer.wait_time


# _unhandled_input: клики по интерфейсу (карточки улучшений) не бросают меч
func _unhandled_input(event):
	if event.is_action_pressed("left_click"):
		holding = true
		try_throw()
	elif event.is_action_released("left_click"):
		holding = false


func _process(_delta):
	_update_cooldown_bar()
	if holding and not Input.is_action_pressed("left_click"):
		holding = false
	if holding and timer.is_stopped():
		try_throw()


# ---------------------------------------------------------------- параметры уровня

func get_damage() -> float:
	var multiplier := 1.0 + 0.10 * sword_level
	if sword_level >= 4:
		multiplier += 0.15   # 4-й уровень даёт +25% вместо +10%
	return base_damage * multiplier


func get_cooldown() -> float:
	return default_cooldown * (1.0 - 0.05 * sword_level)


func get_size() -> float:
	return 1.0 + 0.03 * sword_level


func get_distance() -> float:
	return base_distance * (1.0 + 0.07 * sword_level)


func get_sword_count() -> int:
	if sword_level >= 5:
		return 4
	if sword_level >= 3:
		return 3
	if sword_level >= 1:
		return 2
	return 1


func get_max_targets() -> int:
	var targets := base_targets
	if sword_level >= 2:
		targets += 1
	if sword_level >= 6:
		targets += 1
	return targets


# ---------------------------------------------------------------- бросок

# target — точка броска; по умолчанию — позиция мыши в момент нажатия
func try_throw(target := Vector2.INF):
	if not timer.is_stopped():
		return
	var player = get_tree().get_first_node_in_group("Player") as Node2D
	if player == null:
		return
	if not target.is_finite():
		target = player.get_global_mouse_position()

	# Мечи появляются спереди, справа, слева и сзади от персонажа и летят в точку клика
	var count := get_sword_count()
	var front_layer = get_tree().get_first_node_in_group("FrontLayer")
	var throw_state := {}   # общее для мечей этого броска: звук попадания — один раз
	for i in count:
		var gap: float = target_gap * GAP_SIGNS[i]
		var sword = attack_abillity.instantiate() as SwordProjectile
		front_layer.add_child(sword)
		sword.launch(player, target, get_damage(), gap, get_max_targets(), get_size(),
			i * launch_stagger, SPAWN_ANGLES[i], get_distance(), throw_state)
	timer.start(get_cooldown())


# Полоска над игроком заполняется, пока идёт перезарядка, и прячется, когда меч готов
func _update_cooldown_bar():
	var player = get_tree().get_first_node_in_group("Player") as Node2D
	if player == null:
		return
	var bar = player.get_node_or_null("SwordCooldownBar") as ProgressBar
	if bar == null:
		return
	bar.visible = not timer.is_stopped()
	if bar.visible:
		bar.value = 1.0 - timer.time_left / timer.wait_time


func on_upgrade_added(upgrade: AbillityUpgrade, current_upgrades: Dictionary):
	if upgrade.id == SWORD_LEVEL_ID:
		sword_level = current_upgrades[SWORD_LEVEL_ID]["quantity"]
