extends Node
# Вращающиеся топоры вокруг игрока. Таймер — перезарядка между появлениями.
#
# Уровни топора (улучшение «axe_level», 6 уровней). Каждый уровень:
# урон +10% (на 4-м +25%), перезарядка −5%, размер +3%, радиус вращения +7%, и дополнительно:
#   1 — два топора, 2 — длительность +0.7 сек, 3 — три топора,
#   4 — урон +25% вместо 10%, 5 — четыре топора, 6 — длительность +0.7 сек

const AXE_LEVEL_ID := "axe_level"

@export var axe_abillity_scene: PackedScene
@export var base_damage := 8.0
@export var base_duration := 3.0
@export var duration_bonus := 0.7

@onready var timer = $Timer

# Порядок появления: слева, справа, сверху, снизу
const AXE_ANGLES := [PI, 0.0, -PI / 2.0, PI / 2.0]

var axe_level := 0
var default_cooldown


func _ready():
	Global.abillity_upgrade_added.connect(on_upgrade_added)
	default_cooldown = timer.wait_time
	timer.start()


# ---------------------------------------------------------------- параметры уровня

func get_damage() -> float:
	var multiplier := 1.0 + 0.10 * axe_level
	if axe_level >= 4:
		multiplier += 0.15   # 4-й уровень даёт +25% вместо +10%
	return base_damage * multiplier


func get_cooldown() -> float:
	return default_cooldown * (1.0 - 0.05 * axe_level)


func get_size() -> float:
	return 1.0 + 0.03 * axe_level


func get_radius_multiplier() -> float:
	return 1.0 + 0.07 * axe_level


func get_axe_count() -> int:
	if axe_level >= 5:
		return 4
	if axe_level >= 3:
		return 3
	if axe_level >= 1:
		return 2
	return 1


func get_duration() -> float:
	var duration := base_duration
	if axe_level >= 2:
		duration += duration_bonus
	if axe_level >= 6:
		duration += duration_bonus
	return duration


# ---------------------------------------------------------------- появление

func _on_timer_timeout():
	var player = get_tree().get_first_node_in_group("Player") as Node2D
	if player == null:
		return

	var front_layer = get_tree().get_first_node_in_group("FrontLayer") as Node2D
	if front_layer == null:
		return

	for i in mini(get_axe_count(), AXE_ANGLES.size()):
		var axe = axe_abillity_scene.instantiate() as AxeAbillity
		axe.duration = get_duration()
		axe.start_angle = AXE_ANGLES[i]
		axe.max_axe_radius *= get_radius_multiplier()
		axe.scale = Vector2.ONE * get_size()
		front_layer.add_child(axe)
		axe.global_position = player.global_position
		axe.hit_box_component.damage = get_damage()
		axe.hit_box_component.source = &"axe"


func on_upgrade_added(upgrade: AbillityUpgrade, current_upgrades: Dictionary):
	if upgrade.id == AXE_LEVEL_ID:
		axe_level = current_upgrades[AXE_LEVEL_ID]["quantity"]
		# Повторяющийся таймер берёт новое время со следующего цикла
		timer.wait_time = get_cooldown()
