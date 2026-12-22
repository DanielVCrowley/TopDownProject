extends CanvasLayer
# Полоска опыта внизу экрана и уровень игрока справа над ней.
#   бутылка опыта — полоска плавно доезжает до нового значения и вспыхивает;
#   новый уровень — полоска заливается до конца, ярко вспыхивает и сливается до излишка опыта,
#                   значок «LV» подпрыгивает с новым номером.
# Работает и на паузе: повышение уровня сразу ставит игру на паузу (экран улучшений),
# и анимация доигрывает за затемнением.

@export var expirience_manager: ExpirienceManager
@onready var progress_bar = $MarginContainer/ProgressBar

const FILL_TIME := 0.2
const LEVEL_COLOR := Color("ffd84a")

var level_label: Label
var fill_tween: Tween


func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	progress_bar.step = 0.0   # без округления до сотых — заливка едет плавно
	progress_bar.value = 0
	create_level_label()
	expirience_manager.expirience_update.connect(on_experience_updated)
	expirience_manager.level_up.connect(on_level_up)


# «LV 1» в правом нижнем углу, над полоской опыта
func create_level_label():
	level_label = Label.new()
	level_label.text = "LV %d" % expirience_manager.current_lvl
	level_label.add_theme_color_override("font_color", LEVEL_COLOR)
	level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level_label.anchor_left = 1.0
	level_label.anchor_right = 1.0
	level_label.anchor_top = 1.0
	level_label.anchor_bottom = 1.0
	level_label.offset_right = -6.0
	level_label.offset_bottom = -8.0
	level_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	level_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(level_label)


func on_experience_updated(current_experience: float, target_experience: float):
	var ratio := current_experience / target_experience
	# Опыт обнулился — это новый уровень, его покажет on_level_up
	if ratio < progress_bar.value - 0.0001:
		return
	animate_fill(ratio)
	UiFx.flash(progress_bar, Color(1.5, 1.5, 1.5), 0.2)


func animate_fill(ratio: float):
	if fill_tween != null and fill_tween.is_valid():
		fill_tween.kill()
	fill_tween = create_tween()
	fill_tween.tween_property(progress_bar, "value", ratio, FILL_TIME).set_ease(Tween.EASE_OUT)


func on_level_up(current_lvl: int):
	if fill_tween != null and fill_tween.is_valid():
		fill_tween.kill()
	fill_tween = create_tween()
	# Доливаем до конца...
	fill_tween.tween_property(progress_bar, "value", 1.0, FILL_TIME * (1.0 - progress_bar.value))\
		.set_ease(Tween.EASE_OUT)
	# ...вспышка и новый номер уровня...
	fill_tween.tween_callback(func():
		UiFx.flash(progress_bar, Color(2.4, 2.4, 2.4), 0.5)
		level_label.text = "LV %d" % current_lvl
		UiFx.pop(level_label, 0.7, Vector2.ONE, 0.5)
		UiFx.flash(level_label, Color(2.0, 2.0, 2.0), 0.5)
		UiFx.burst_from_rect(self, level_label.get_global_rect(), LEVEL_COLOR, 24))
	# ...и полоска сливается до излишка опыта, перенесённого на новый уровень
	fill_tween.tween_interval(0.3)
	fill_tween.tween_property(progress_bar, "value", expirience_manager.get_progress(), 0.35)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
