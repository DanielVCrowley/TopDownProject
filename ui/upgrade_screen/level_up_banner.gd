extends Control
class_name LevelUpBanner
# Анимация повышения уровня: пиксельная надпись «LVL UP» поверх пиксельной стрелки вверх.
# Создаётся экраном улучшений перед показом карточек; по окончании шлёт finished и удаляется.

signal finished

# Стрелка рисуется по этой «картинке»: каждый # — один крупный пиксель
const ARROW := [
	"......#......",
	".....###.....",
	"....#####....",
	"...#######...",
	"..#########..",
	".###########.",
	"#############",
	"....#####....",
	"....#####....",
	"....#####....",
	"....#####....",
	"....#####....",
]
const PIXEL := 7                          # размер пикселя стрелки, px
const OUTLINE := 2                        # толщина тёмной обводки стрелки, px
const ARROW_LIGHT := Color("ffd84a")      # левая половина стрелки
const ARROW_DARK := Color("f09a24")       # правая половина — даёт объём
const OUTLINE_COLOR := Color("2a1a10")
const TEXT_COLOR := Color("ffffff")

const FONT_SIZE := 32
const HOLD_TIME := 0.6                    # сколько надпись висит на экране

var arrow: Control
var label: Label


func _ready():
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var center := get_viewport_rect().size / 2.0 + Vector2(0, -20)

	# Стрелка — за надписью
	arrow = Control.new()
	arrow.mouse_filter = MOUSE_FILTER_IGNORE
	arrow.size = Vector2(ARROW[0].length(), ARROW.size()) * PIXEL
	arrow.position = (center - arrow.size / 2.0).round()
	arrow.draw.connect(_draw_arrow.bind(arrow))
	add_child(arrow)

	label = Label.new()
	label.text = "LVL UP"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", TEXT_COLOR)
	label.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	label.add_theme_constant_override("outline_size", 8)
	label.add_theme_color_override("font_shadow_color", OUTLINE_COLOR)
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 3)
	label.size = Vector2(260, 48)
	label.position = (center - label.size / 2.0 + Vector2(0, 6)).round()
	label.pivot_offset = label.size / 2.0
	add_child(label)

	_play()


func _draw_arrow(target: Control):
	# Сначала обводка (каждый пиксель чуть шире), потом заливка — так обводка идёт только по краю
	for pass_index in 2:
		for y in ARROW.size():
			var row: String = ARROW[y]
			for x in row.length():
				if row[x] != "#":
					continue
				var rect := Rect2(Vector2(x, y) * PIXEL, Vector2.ONE * PIXEL)
				if pass_index == 0:
					target.draw_rect(rect.grow(OUTLINE), OUTLINE_COLOR)
				else:
					var color := ARROW_LIGHT if x * 2 < row.length() - 1 else ARROW_DARK
					target.draw_rect(rect, color)


func _play():
	var arrow_rest := arrow.position
	arrow.position.y += 40
	arrow.modulate.a = 0.0
	label.scale = Vector2.ZERO

	var tween := create_tween()
	# Стрелка выезжает снизу
	tween.tween_property(arrow, "position:y", arrow_rest.y, 0.25)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(arrow, "modulate:a", 1.0, 0.15)
	# Надпись «выпрыгивает» с небольшим перелётом
	tween.parallel().tween_property(label, "scale", Vector2.ONE * 1.25, 0.15).set_delay(0.1)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2.ONE, 0.1)
	# Стрелка слегка подпрыгивает, пока надпись висит
	tween.tween_property(arrow, "position:y", arrow_rest.y - 6, HOLD_TIME / 2.0)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(arrow, "position:y", arrow_rest.y, HOLD_TIME / 2.0)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	# Уход: всё улетает вверх и гаснет
	tween.tween_property(self, "position:y", -30.0, 0.2)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(self, "modulate:a", 0.0, 0.2)
	tween.tween_callback(func():
		finished.emit()
		queue_free())
