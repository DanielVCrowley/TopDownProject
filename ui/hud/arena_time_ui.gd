extends CanvasLayer
# Таймер забега вверху экрана.
#   новая минута — таймер подпрыгивает и вспыхивает золотом (на 5:00 это совпадает с появлением босса);
#   последние FINAL_SECONDS секунд — красный отсчёт: прыжок и вспышка каждую секунду

@export var arena_time_manager: Node
@onready var label = %Label

const MINUTE_COLOR := Color("ffd84a")
const FINAL_COLOR := Color("ff5a4a")
const FINAL_SECONDS := 10

var last_minute := 0
var last_second := -1
var color_tween: Tween


func _process(delta):
	if arena_time_manager == null:
		return

	var time_ellapsed = arena_time_manager.get_time_ellapsed()
	label.text = format_timer(time_ellapsed)

	var minute := int(time_ellapsed / 60.0)
	if minute > last_minute:
		last_minute = minute
		UiFx.pop(label, 0.45, Vector2.ONE, 0.4)
		flash_color(MINUTE_COLOR, 0.9)

	var time_left: float = arena_time_manager.timer.time_left
	var second := ceili(time_left)
	if time_left > 0.0 and second <= FINAL_SECONDS and second != last_second:
		last_second = second
		UiFx.pop(label, 0.3, Vector2.ONE, 0.35)
		flash_color(FINAL_COLOR, 0.7)


# Текст вспыхивает цветом и плавно возвращается к белому
func flash_color(color: Color, duration: float):
	if color_tween != null and color_tween.is_valid():
		color_tween.kill()
	label.modulate = color
	color_tween = create_tween()
	color_tween.tween_property(label, "modulate", Color.WHITE, duration).set_ease(Tween.EASE_IN)


func format_timer(seconds: float):
	var minutes = int(seconds/60)
	var remaining_seconds = seconds - (minutes*60)
	return "%d:%02d" % [minutes, remaining_seconds]
