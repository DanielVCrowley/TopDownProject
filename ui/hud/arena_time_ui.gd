extends CanvasLayer
# Таймер забега вверху экрана.
#   новая минута — таймер подпрыгивает и вспыхивает золотом (на 5:00 это совпадает с появлением босса);
#   последние FINAL_SECONDS секунд — красный отсчёт: прыжок и вспышка каждую секунду;
#   новая волна с надписью (SpawnWave.announce) — надпись выпрыгивает ниже полоски босса и гаснет

@export var arena_time_manager: Node
@export var enemy_spawner: Node
@onready var label = %Label
@onready var announce_label: Label = %AnnounceLabel

const MINUTE_COLOR := Color("ffd84a")
const FINAL_COLOR := Color("ff5a4a")
const FINAL_SECONDS := 10
const ANNOUNCE_COLOR := Color("ff8a5a")
const ANNOUNCE_HOLD := 2.5   # сколько надпись волны висит на экране, сек

var last_minute := 0
var last_second := -1
var color_tween: Tween
var announce_tween: Tween


func _ready():
	announce_label.visible = false
	if enemy_spawner != null:
		enemy_spawner.wave_started.connect(on_wave_started)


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


func on_wave_started(wave: SpawnWave):
	if wave.announce.is_empty():
		return
	if announce_tween != null and announce_tween.is_valid():
		announce_tween.kill()
	announce_label.text = wave.announce
	announce_label.visible = true
	announce_label.modulate = Color(ANNOUNCE_COLOR, 1.0)
	UiFx.pop(announce_label, 0.5, Vector2.ONE, 0.45)
	UiFx.flash(announce_label, Color(2.0, 2.0, 2.0), 0.4)
	announce_tween = create_tween()
	announce_tween.tween_interval(ANNOUNCE_HOLD)
	announce_tween.tween_property(announce_label, "modulate:a", 0.0, 0.6)
	announce_tween.tween_callback(announce_label.hide)


func format_timer(seconds: float):
	var minutes = int(seconds/60)
	var remaining_seconds = seconds - (minutes*60)
	return "%d:%02d" % [minutes, remaining_seconds]
