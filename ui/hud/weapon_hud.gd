extends CanvasLayer
class_name WeaponHUD
# Панель оружия в левом нижнем углу: у каждого оружия своя рамка с иконкой
# и 6 звёздами под ней — сколько уровней улучшения оружия уже взято.
# Меч есть с начала, топор и огненный шар появляются, когда их выбирают на повышении уровня.
#
# Анимации:
#   новое оружие — рамка проявляется с «прыжком», иконка падает в неё сверху, по рамке пробегает блик;
#   новый уровень — только что зажжённая звезда подпрыгивает и вспыхивает, рамка мигает, пробегает блик

const CARD_TEXTURE = preload("res://ui/theme/card_texture.png")

# Оружие: какая карточка его открывает (пусто — есть с начала) и какая прокачивает
const WEAPONS := {
	"sword": {
		"icon": preload("res://abilities/sword/sword_normal.png"),
		"unlock_id": "",
		"level_id": "sword_level",
	},
	"axe": {
		"icon": preload("res://abilities/axe/axe.png"),
		"unlock_id": "throw_axe",
		"level_id": "axe_level",
	},
	"fireball": {
		"icon": preload("res://abilities/fireball/fireball_icon.png"),
		"unlock_id": "fireball_abillity",
		"level_id": "",   # у огненного шара пока нет улучшений с уровнями
	},
}
const MAX_LEVEL := 6

const SLOT_SIZE := Vector2(54, 62)
const SLOT_GAP := 4
const SCREEN_MARGIN := Vector2(6, 12)   # снизу место под полоску опыта
const ICON_SIZE := Vector2(32, 32)
const ICON_POSITION := Vector2((SLOT_SIZE.x - ICON_SIZE.x) / 2.0, 7)

# Звезда 5x5: каждый # — пиксель
const STAR := [
	"..#..",
	".###.",
	"#####",
	".###.",
	".#.#.",
]
const STAR_STEP := 6
const STAR_FULL := Color("ffd84a")
const STAR_FULL_SHADE := Color("e8962a")
const STAR_EMPTY := Color("7a5a3c")
const STAR_STRIP := Color(0.16, 0.09, 0.06, 0.75)   # тёмная подложка под звёздами
const STAR_OUTLINE := Color("2c1a12")

const SHINE_WIDTH := 10.0                # ширина полосы блика
const SHINE_SKEW := 16.0                 # наклон полосы
const SHINE_COLOR := Color(1, 1, 1, 0.35)

var row: HBoxContainer
var slots := {}   # имя оружия -> {"panel", "icon", "stars", "shine", "level", "pop_star", "pop_k"}


func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS   # чтобы анимации шли и во время паузы

	row = HBoxContainer.new()
	row.add_theme_constant_override("separation", SLOT_GAP)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Привязка к левому нижнему углу экрана
	row.anchor_left = 0.0
	row.anchor_right = 0.0
	row.anchor_top = 1.0
	row.anchor_bottom = 1.0
	row.offset_left = SCREEN_MARGIN.x
	row.offset_bottom = -SCREEN_MARGIN.y
	row.offset_top = -SCREEN_MARGIN.y - SLOT_SIZE.y
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(row)

	for weapon in WEAPONS:
		if WEAPONS[weapon]["unlock_id"] == "":
			add_slot(weapon)

	Global.abillity_upgrade_added.connect(on_upgrade_added)


func add_slot(weapon: String):
	if slots.has(weapon):
		return
	var panel = NinePatchRect.new()
	panel.texture = CARD_TEXTURE
	panel.patch_margin_left = 12
	panel.patch_margin_right = 12
	panel.patch_margin_top = 12
	panel.patch_margin_bottom = 12
	panel.custom_minimum_size = SLOT_SIZE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.pivot_offset = SLOT_SIZE / 2.0
	panel.clip_contents = true   # иконка падает из-за верхнего края, блик не выходит за рамку

	var icon = TextureRect.new()
	icon.texture = WEAPONS[weapon]["icon"]
	icon.position = ICON_POSITION
	icon.size = ICON_SIZE
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(icon)

	var stars = Control.new()
	stars.size = Vector2(STAR_STEP * MAX_LEVEL + 1, 7)
	stars.position = Vector2(floor((SLOT_SIZE.x - stars.size.x) / 2.0), 42)
	stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(stars)

	var shine = Control.new()
	shine.size = SLOT_SIZE
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shine.set_meta("x", -100.0)
	shine.draw.connect(_draw_shine.bind(shine))
	panel.add_child(shine)

	var slot = {"panel": panel, "icon": icon, "stars": stars, "shine": shine,
		"level": 0, "pop_star": -1, "pop_k": 0.0}
	stars.draw.connect(_draw_stars.bind(slot))
	slots[weapon] = slot
	row.add_child(panel)
	play_slot_in(slot)


# Новое оружие: рамка проявляется с «прыжком», иконка падает в неё сверху и отскакивает,
# после приземления по рамке пробегает блик
func play_slot_in(slot: Dictionary):
	var panel: Control = slot["panel"]
	var icon: Control = slot["icon"]
	panel.modulate.a = 0.0
	panel.create_tween().tween_property(panel, "modulate:a", 1.0, 0.15)
	UiFx.pop(panel, 0.25)
	icon.position.y = -ICON_SIZE.y - 4.0
	var tween := icon.create_tween()
	tween.tween_interval(0.1)
	tween.tween_property(icon, "position:y", ICON_POSITION.y, 0.5)\
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tween.tween_callback(play_shine.bind(slot))


func _draw_stars(slot: Dictionary):
	var canvas: Control = slot["stars"]
	canvas.draw_rect(Rect2(Vector2(-2, -2), canvas.size + Vector2(4, 4)), STAR_STRIP)
	var popped: int = slot["pop_star"] if slot["pop_k"] > 0.0 else -1
	for i in MAX_LEVEL:
		if i != popped:
			_draw_star(canvas, Vector2(1 + i * STAR_STEP, 1), i < slot["level"], 0.0)
	# Только что зажжённая звезда рисуется последней — увеличенная и светлая, поверх соседей
	if popped >= 0:
		_draw_star(canvas, Vector2(1 + popped * STAR_STEP, 1), true, slot["pop_k"])


# pop_k — сила «прыжка» звезды: 1 — максимум, 0 — обычный вид
func _draw_star(canvas: Control, origin: Vector2, filled: bool, pop_k: float):
	if pop_k > 0.0:
		canvas.draw_set_transform(origin + Vector2(2.5, 2.5), 0.0, Vector2.ONE * (1.0 + 0.9 * pop_k))
		origin = Vector2(-2.5, -2.5)
	# сначала обводка вокруг каждого пикселя, потом сама звезда
	for pass_index in 2:
		for y in STAR.size():
			for x in STAR[y].length():
				if STAR[y][x] != "#":
					continue
				var p = origin + Vector2(x, y)
				if pass_index == 0:
					canvas.draw_rect(Rect2(p - Vector2.ONE, Vector2(3, 3)), STAR_OUTLINE)
				else:
					var color = STAR_EMPTY
					if filled:
						color = STAR_FULL_SHADE if y >= 3 else STAR_FULL
					canvas.draw_rect(Rect2(p, Vector2.ONE), color.lerp(Color.WHITE, 0.8 * pop_k))
	if pop_k > 0.0:
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# Наклонная светлая полоса, пробегающая по рамке слева направо
func play_shine(slot: Dictionary):
	var shine: Control = slot["shine"]
	var tween := shine.create_tween()
	tween.tween_method(_set_shine_x.bind(shine), -SHINE_WIDTH - SHINE_SKEW, SLOT_SIZE.x, 0.45)\
		.set_ease(Tween.EASE_IN_OUT)


func _set_shine_x(x: float, shine: Control):
	shine.set_meta("x", x)
	shine.queue_redraw()


func _draw_shine(shine: Control):
	var x: float = shine.get_meta("x", -100.0)
	shine.draw_colored_polygon(PackedVector2Array([
		Vector2(x + SHINE_SKEW, 0), Vector2(x + SHINE_SKEW + SHINE_WIDTH, 0),
		Vector2(x + SHINE_WIDTH, SLOT_SIZE.y), Vector2(x, SLOT_SIZE.y)]), SHINE_COLOR)


func set_level(weapon: String, level: int):
	if !slots.has(weapon):
		return
	var slot = slots[weapon]
	if slot["level"] == level:
		return
	slot["level"] = clampi(level, 0, MAX_LEVEL)
	slot["pop_star"] = slot["level"] - 1   # только что зажжённая звезда
	var stars: Control = slot["stars"]
	stars.create_tween().tween_method(_set_star_pop.bind(slot), 1.0, 0.0, 0.55)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	UiFx.pop(slot["panel"], 0.2)
	UiFx.flash(slot["panel"], Color(1.5, 1.5, 1.5), 0.35)
	play_shine(slot)


func _set_star_pop(k: float, slot: Dictionary):
	slot["pop_k"] = k
	slot["stars"].queue_redraw()


func on_upgrade_added(upgrade: AbillityUpgrade, current_upgrades: Dictionary):
	for weapon in WEAPONS:
		var info = WEAPONS[weapon]
		if upgrade.id == info["unlock_id"]:
			add_slot(weapon)
		elif info["level_id"] != "" and upgrade.id == info["level_id"]:
			set_level(weapon, current_upgrades[upgrade.id]["quantity"])
