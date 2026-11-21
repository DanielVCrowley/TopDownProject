extends CanvasLayer
class_name BossHealthBar
# Полоска здоровья босса вверху экрана, под таймером: имя и запас здоровья.
# Светлый «след» за полоской догоняет её с задержкой — видно, сколько сняли последние удары.
# От ударов полоска вздрагивает (сильнее — от крупных) и вспыхивает, на малом запасе пульсирует.
# Создаётся боссом при появлении; когда босс погибает, полоска пустеет, вспыхивает и гаснет.

const BAR_SIZE := Vector2(200, 8)
const TOP := 26.0                          # отступ сверху: выше стоит таймер
const NAME_COLOR := Color("e6ccff")
const FILL_COLOR := Color("a32ee0")
const FILL_LIGHT := Color("d77bff")        # светлая полоска по верху заливки
const TRAIL_COLOR := Color("fff0d6")
const BACK_COLOR := Color(0.07, 0.04, 0.09, 0.92)
const FRAME_COLOR := Color("1a0d22")
const TRAIL_DELAY := 0.35                  # след стоит на месте, пока сыплются удары
const TRAIL_TIME := 0.3
const LOW_HEALTH := 0.25                   # ниже этой доли полоска пульсирует

var boss_name := "Boss"

var box: VBoxContainer
var bars: Control
var fill_bar: ProgressBar
var trail_bar: ProgressBar
var trail_tween: Tween
var pulse_time := 0.0


func _ready():
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Колонка во всю ширину экрана, содержимое — по центру
	box = VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_TOP_WIDE)
	box.offset_top = TOP
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	root.add_child(box)

	var label := Label.new()
	label.text = boss_name.to_upper()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", NAME_COLOR)
	box.add_child(label)

	# Рамка, под ней след, поверх — сама заливка
	bars = Control.new()
	bars.custom_minimum_size = BAR_SIZE
	bars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(bars)

	var frame := ColorRect.new()
	frame.color = FRAME_COLOR
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.add_child(frame)

	var back := StyleBoxFlat.new()
	back.bg_color = BACK_COLOR
	trail_bar = _make_bar(_flat_style(TRAIL_COLOR, TRAIL_COLOR), back)
	bars.add_child(trail_bar)
	fill_bar = _make_bar(_flat_style(FILL_COLOR, FILL_LIGHT), StyleBoxEmpty.new())
	bars.add_child(fill_bar)

	_play_in()


func _flat_style(color: Color, top_color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_width_top = 1
	style.border_color = top_color
	return style


func _make_bar(fill: StyleBox, background: StyleBox) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Внутри рамки толщиной в пиксель
	bar.offset_left = 1
	bar.offset_top = 1
	bar.offset_right = -1
	bar.offset_bottom = -1
	bar.max_value = 1.0
	bar.step = 0.0
	bar.value = 1.0
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", background)
	return bar


# ratio — доля оставшегося здоровья (0..1)
func set_health(ratio: float):
	if fill_bar == null:
		return
	ratio = clampf(ratio, 0.0, 1.0)
	var lost := fill_bar.value - ratio
	if lost > 0.0005:
		# Чем крупнее удар, тем сильнее полоска вздрагивает
		UiFx.shake(bars, clampf(lost * 80.0, 1.0, 4.0), 0.2)
		UiFx.flash(fill_bar, Color(1.9, 1.9, 1.9), 0.15)
	fill_bar.value = ratio
	if trail_bar.value < ratio:
		trail_bar.value = ratio
	if trail_tween != null and trail_tween.is_valid():
		trail_tween.kill()
	trail_tween = create_tween()
	trail_tween.tween_interval(TRAIL_DELAY)
	trail_tween.tween_property(trail_bar, "value", ratio, TRAIL_TIME)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


# Малый запас: заливка пульсирует
func _process(delta):
	if fill_bar == null:
		return
	if fill_bar.value > 0.0 and fill_bar.value <= LOW_HEALTH:
		pulse_time += delta
		var k := 0.5 + 0.5 * sin(pulse_time * TAU * 2.0)
		fill_bar.modulate = Color.WHITE.lerp(Color(1.7, 1.5, 1.7), k)
	elif pulse_time != 0.0:
		pulse_time = 0.0
		fill_bar.modulate = Color.WHITE


# Босс повержен: полоска пустеет, вся вспыхивает и гаснет
func close():
	set_health(0.0)
	var tween := create_tween()
	tween.tween_interval(TRAIL_DELAY + TRAIL_TIME)
	tween.tween_callback(func(): UiFx.pop(box, 0.12, Vector2.ONE, 0.3))
	tween.tween_property(box, "modulate", Color(2.0, 2.0, 2.0, 1.0), 0.08)
	tween.tween_property(box, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.25)
	tween.tween_interval(0.25)
	tween.tween_property(box, "modulate:a", 0.0, 0.5)
	tween.tween_callback(queue_free)


# Появление: выезжает сверху и проявляется
func _play_in():
	box.modulate.a = 0.0
	box.offset_top = TOP - 14.0
	var tween := create_tween().set_parallel()
	tween.tween_property(box, "modulate:a", 1.0, 0.4)
	tween.tween_property(box, "offset_top", TOP, 0.45)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
