extends Node
# Главное меню. Фон — настоящее подземелье: генератор строит новую карту,
# а камера медленно плывёт от комнаты к комнате. Заголовок — имя проекта
# из настроек (application/config/name), так что он меняется вместе с ним.
# Анимации в духе экрана конца забега: экран проявляется, заголовок падает сверху,
# кнопки выезжают по очереди. Settings прячет меню и открывает панель настроек
# (ui/settings/settings_panel.tscn); Back или Esc возвращают меню

const LEVEL_SCENE := "res://levels/dungeon/level.tscn"
const TITLE_TEMPLATE := "[center][color=#ffd84a][wave amp=30.0 freq=2.0]%s[/wave][/color][/center]"

@export var camera_speed := 22.0     # скорость полёта над картой, px/с
@export var camera_pause := 1.5      # сколько точка полёта стоит над комнатой, сек
@export var camera_follow := 1.5     # как быстро камера догоняет точку: больше — резче

@onready var map = $MapGenerator
@onready var camera: Camera2D = $Camera2D
@onready var title: RichTextLabel = %Title
@onready var subtitle: Label = %Subtitle
@onready var menu_box: Control = $UI/CenterContainer
@onready var play_button: Button = %PlayButton
@onready var settings_button: Button = %SettingsButton
@onready var quit_button: Button = %QuitButton
@onready var settings_panel: SettingsPanel = %SettingsPanel

var leaving := false
var menu_tween: Tween
# Точка полёта идёт от комнаты к комнате с постоянной скоростью, а камера плавно её догоняет:
# движение начинается сразу, а разгон и торможение у комнат получаются мягкими
var drift_point := Vector2.ZERO


func _ready():
	title.text = TITLE_TEMPLATE % ProjectSettings.get_setting("application/config/name", "TopDownProject")
	for button in [play_button, settings_button, quit_button]:
		UiFx.juicy_button(button)
	settings_panel.closed.connect(_on_settings_panel_closed)
	# Карта уже построена: генератор — дочерний узел, его _ready отработал раньше
	if not map.rooms.is_empty():
		drift_point = room_point(map.rooms[0])
		camera.global_position = drift_point
		drift()
	UiFx.screen_fade(self, 1.0, 0.0, 0.6)
	Music.stop(0.8)   # музыка забега затихает, если пришли из него
	play_in()


func _process(delta):
	camera.global_position = camera.global_position.lerp(drift_point, 1.0 - exp(-camera_follow * delta))


func room_point(room: Rect2i) -> Vector2:
	return map.cell_to_world(room.get_center())


# Точка полёта летит к случайной другой комнате, немного стоит над ней и летит дальше
func drift():
	var candidates: Array[Vector2] = []
	for room in map.rooms:
		var point := room_point(room)
		if point.distance_to(drift_point) > 120.0:
			candidates.append(point)
	if candidates.is_empty():
		return
	var target: Vector2 = candidates.pick_random()
	var tween := create_tween()
	tween.tween_property(self, "drift_point", target, drift_point.distance_to(target) / camera_speed)
	tween.tween_interval(camera_pause)
	tween.tween_callback(drift)


func play_in():
	var buttons: Array[Button] = [play_button, settings_button, quit_button]
	title.modulate.a = 0.0
	subtitle.modulate.a = 0.0
	for button in buttons:
		button.modulate.a = 0.0
	# Ждём, пока контейнеры расставят элементы: их места — конечные точки анимации
	await get_tree().process_frame
	var title_y := title.position.y
	title.position.y = title_y - 60.0

	var tween := create_tween()
	tween.tween_interval(0.25)   # пусть экран сначала немного проявится
	tween.tween_property(title, "modulate:a", 1.0, 0.2)
	tween.parallel().tween_property(title, "position:y", title_y, 0.6)\
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tween.tween_property(subtitle, "modulate:a", 1.0, 0.3)
	for i in buttons.size():
		var button := buttons[i]
		var button_y := button.position.y
		button.position.y = button_y + 14.0
		var delay := 0.1 * i
		tween.parallel().tween_property(button, "position:y", button_y, 0.35).set_delay(delay)\
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(button, "modulate:a", 1.0, 0.2).set_delay(delay)


func _on_play_button_pressed():
	if leaving:
		return
	leaving = true
	UiFx.fade_to_scene(self, LEVEL_SCENE)


func _on_settings_button_pressed():
	if leaving or settings_panel.is_open:
		return
	_fade_menu(false)
	settings_panel.open()


func _on_settings_panel_closed():
	_fade_menu(true)


# Меню и панель настроек стоят на одном месте по центру: пока открыта панель, меню спрятано
func _fade_menu(shown: bool):
	if menu_tween != null and menu_tween.is_valid():
		menu_tween.kill()
	menu_tween = create_tween()
	if shown:
		menu_box.visible = true
		menu_tween.tween_property(menu_box, "modulate:a", 1.0, 0.15)
	else:
		menu_tween.tween_property(menu_box, "modulate:a", 0.0, 0.1)
		menu_tween.tween_callback(menu_box.hide)


func _on_quit_button_pressed():
	if leaving:
		return
	leaving = true
	UiFx.fade_and_quit(self)
