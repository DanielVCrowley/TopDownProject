extends CanvasLayer
# Меню паузы: открывается и закрывается по Esc (действие «pause»).
# Пока оно открыто, стоит всё дерево сцены, в том числе таймер забега.
# Если игру уже поставил на паузу другой экран (выбор улучшения, конец забега),
# Esc ничего не делает: снять ту паузу может только сам этот экран

const LEVEL_SCENE := "res://levels/dungeon/level.tscn"
const MAIN_MENU_SCENE := "res://ui/main_menu/main_menu.tscn"
const DIM_ALPHA := 0.78   # затемнение игры под меню, как у экрана конца забега

@onready var color_rect: ColorRect = $ColorRect
@onready var panel: Control = $MarginContainer/PanelContainer
@onready var resume_button: Button = %ResumeButton
@onready var restart_button: Button = %RestartButton
@onready var main_menu_button: Button = %MainMenuButton

var is_open := false
var leaving := false
var fade_tween: Tween


func _ready():
	visible = false
	for button in [resume_button, restart_button, main_menu_button]:
		UiFx.juicy_button(button)


func _unhandled_input(event):
	if leaving or not event.is_action_pressed("pause"):
		return
	if is_open:
		close()
	elif not get_tree().paused:
		open()
	else:
		return
	get_viewport().set_input_as_handled()


func open():
	is_open = true
	get_tree().paused = true
	visible = true
	_restart_fade()
	color_rect.modulate.a = 0.0
	panel.modulate.a = 1.0
	fade_tween.tween_property(color_rect, "modulate:a", DIM_ALPHA, 0.15)
	# Панель «прыгает», когда контейнер уже расставил её по центру
	(func(): UiFx.pop(panel, 0.15)).call_deferred()


func close():
	is_open = false
	get_tree().paused = false
	_restart_fade()
	fade_tween.set_parallel()
	fade_tween.tween_property(color_rect, "modulate:a", 0.0, 0.12)
	fade_tween.tween_property(panel, "modulate:a", 0.0, 0.12)
	fade_tween.chain().tween_callback(hide)


func _restart_fade():
	if fade_tween != null and fade_tween.is_valid():
		fade_tween.kill()
	fade_tween = create_tween()


func _on_resume_button_pressed():
	if is_open and not leaving:
		close()


func _on_restart_button_pressed():
	leave_to(LEVEL_SCENE)


func _on_main_menu_button_pressed():
	leave_to(MAIN_MENU_SCENE)


func leave_to(scene_path: String):
	if leaving:
		return
	leaving = true
	UiFx.fade_to_scene(self, scene_path)
