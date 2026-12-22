extends PanelContainer
class_name AbillityUpgradeCard
# Карточка улучшения на экране повышения уровня. Анимации:
#   появление — вылетает снизу с лёгким поворотом и пружинисто встаёт на место (карточки по очереди);
#   ожидание  — карточки чуть покачиваются, каждая в своём ритме;
#   наведение — приподнимается, увеличивается, светлеет и выходит на передний план;
#   выбор     — сплющивается, вспыхивает, рассыпает искры и улетает вверх;
#               остальные карточки падают вниз и тают.
# Карточка стоит в HBoxContainer: контейнер задаёт место (home), а анимации двигают её
# относительно этого места через offset_y — так раскладка контейнера не сбивается.

signal card_selected

@onready var name_label = %NameLabel
@onready var description_label = %DescriptionLabel

const HOVER_SCALE := 1.08
const HOVER_LIFT := 8.0          # насколько карточка приподнимается при наведении, px
const HOVER_TINT := Color(1.2, 1.2, 1.2)
const BOB_AMPLITUDE := 2.0       # покачивание в ожидании, px
const BOB_SPEED := 2.4
const INTRO_DROP := 70.0         # откуда вылетает карточка (ниже своего места), px
const SPARK_COLOR := Color("ffd84a")

var disabled := true             # пока карточка не появилась, выбрать её нельзя
var hovered := false
var placed := false              # контейнер уже расставил карточки
var home := Vector2.ZERO
var offset_y := 0.0              # смещение от места: появление, наведение, уход
var bob_time := 0.0
var bob_phase := 0.0
var look_tween: Tween


func _ready():
	# Место карточки задаёт контейнер; после каждой его раскладки запоминаем новое место
	var container := get_parent() as Container
	if container != null:
		container.sort_children.connect(_on_container_sorted)
	resized.connect(func(): pivot_offset = size / 2.0)
	modulate.a = 0.0


func _on_container_sorted():
	home = position
	pivot_offset = size / 2.0
	placed = true


func _process(delta):
	if !placed:
		return
	bob_time += delta
	var bob := 0.0 if hovered and !disabled else sin(bob_time * BOB_SPEED + bob_phase) * BOB_AMPLITUDE
	position = home + Vector2(0.0, offset_y + bob)


func set_abillity_upgrade(upgrade: AbillityUpgrade, level := 1):
	name_label.text = upgrade.get_card_name(level)
	description_label.text = upgrade.get_card_description(level)


func play_in(delay):
	bob_phase = randf() * TAU
	offset_y = INTRO_DROP
	rotation = randf_range(-0.18, 0.18)
	scale = Vector2.ONE * 0.8
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "modulate:a", 1.0, 0.2)
	tween.tween_property(self, "offset_y", 0.0, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "rotation", 0.0, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tween.finished
	disabled = false
	# Курсор мог оказаться над карточкой, пока она летела
	if hovered:
		_animate_look(true)


func _on_gui_input(event):
	if disabled:
		return
	if event.is_action_pressed("left_click"):
		for card in get_tree().get_nodes_in_group("UpgradeCard"):
			card.disabled = true
			if card != self:
				card.play_discard()
		await play_selected()
		card_selected.emit()


func _on_mouse_entered():
	hovered = true
	if !disabled:
		_animate_look(true)


func _on_mouse_exited():
	hovered = false
	if !disabled:
		_animate_look(false)


# Наведение: карточка приподнимается, увеличивается, рамка светлеет; наведённая — поверх соседей
func _animate_look(on: bool):
	if look_tween != null and look_tween.is_valid():
		look_tween.kill()
	z_index = 1 if on else 0
	look_tween = create_tween().set_parallel()
	look_tween.tween_property(self, "scale", Vector2.ONE * (HOVER_SCALE if on else 1.0), 0.18)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	look_tween.tween_property(self, "offset_y", -HOVER_LIFT if on else 0.0, 0.18).set_ease(Tween.EASE_OUT)
	look_tween.tween_property(self, "self_modulate", HOVER_TINT if on else Color.WHITE, 0.18)


# Выбранная карточка: сплющивается как от нажатия, вспыхивает, рассыпает искры и улетает вверх
func play_selected():
	if look_tween != null and look_tween.is_valid():
		look_tween.kill()
	z_index = 2
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector2(1.24, 0.86), 0.07)
	tween.tween_property(self, "scale", Vector2(0.92, 1.16), 0.08)
	tween.tween_callback(func():
		modulate = Color(2.2, 2.2, 2.2, 1.0)
		var layer := get_canvas_layer_node()
		UiFx.burst_from_rect(layer if layer != null else get_parent(), get_global_rect(), SPARK_COLOR, 70))
	tween.tween_property(self, "scale", Vector2.ONE * 1.12, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(self, "modulate", Color.WHITE, 0.3)
	tween.tween_interval(0.05)
	tween.tween_property(self, "offset_y", -80.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(self, "modulate:a", 0.0, 0.3).set_ease(Tween.EASE_IN)
	await tween.finished


# Невыбранная карточка: падает вниз, поворачивается и тает
func play_discard():
	if look_tween != null and look_tween.is_valid():
		look_tween.kill()
	z_index = 0
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "offset_y", 70.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "rotation", randf_range(-0.3, 0.3), 0.35).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "scale", Vector2.ONE * 0.85, 0.35)
	tween.tween_property(self, "modulate:a", 0.0, 0.3).set_ease(Tween.EASE_IN)
