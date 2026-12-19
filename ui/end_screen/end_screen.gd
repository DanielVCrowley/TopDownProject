extends CanvasLayer
class_name EndScreen
# Экран конца забега («Game Over» или «Victory!»). Анимации:
#   фон темнеет, панель падает сверху и отскакивает;
#   заголовок печатается по буквам и дальше живёт: «Victory!» волнуется золотом,
#   «Game Over» дрожит красным (эффекты [wave] и [shake] у RichTextLabel);
#   кнопки выезжают по очереди и откликаются на наведение и нажатие (UiFx.juicy_button);
#   после нажатия любой кнопки экран плавно гаснет

const DEFEAT_TEXT := "[center][color=#ff6a5a][shake rate=10.0 level=5]Game Over[/shake][/color][/center]"
const VICTORY_TEXT := "[center][color=#ffd84a][wave amp=40.0 freq=4.0]Victory![/wave][/color][/center]"
const LEVEL_SCENE := "res://levels/dungeon/level.tscn"
const MAIN_MENU_SCENE := "res://ui/main_menu/main_menu.tscn"

@onready var label: RichTextLabel = %Label
@onready var panel_container = $MarginContainer/PanelContainer
@onready var restart_button: Button = %RestartButton
@onready var main_menu_button: Button = %MainMenuButton
@onready var quit_button: Button = %QuitButton

var leaving := false


func _ready():
	label.text = DEFEAT_TEXT
	get_tree().paused = true
	UiFx.juicy_button(restart_button)
	UiFx.juicy_button(main_menu_button)
	UiFx.juicy_button(quit_button)
	play_in()


func change_to_victory():
	label.text = VICTORY_TEXT


func play_in():
	var buttons: Array[Button] = [restart_button, main_menu_button, quit_button]
	panel_container.modulate.a = 0.0
	label.visible_ratio = 0.0
	for button in buttons:
		button.modulate.a = 0.0
	# Ждём, пока контейнеры расставят панель и кнопки: их места — конечные точки анимации
	await get_tree().process_frame
	var home: Vector2 = panel_container.position
	panel_container.position.y = home.y - 140.0
	panel_container.modulate.a = 1.0

	var tween := create_tween()
	tween.tween_property(panel_container, "position:y", home.y, 0.65)\
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	# Заголовок печатается по буквам...
	tween.tween_property(label, "visible_ratio", 1.0, 0.45)
	# ...а кнопки тем временем выезжают снизу одна за другой
	for i in buttons.size():
		var button := buttons[i]
		var button_y := button.position.y
		button.position.y = button_y + 14.0
		var delay := 0.15 + 0.1 * i
		tween.parallel().tween_property(button, "position:y", button_y, 0.35).set_delay(delay)\
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(button, "modulate:a", 1.0, 0.2).set_delay(delay)


func _on_restart_button_pressed():
	leave_to(LEVEL_SCENE)


func _on_main_menu_button_pressed():
	leave_to(MAIN_MENU_SCENE)


func _on_quit_button_pressed():
	if leaving:
		return
	leaving = true
	UiFx.fade_and_quit(self)


func leave_to(scene_path: String):
	if leaving:
		return
	leaving = true
	UiFx.fade_to_scene(self, scene_path)
