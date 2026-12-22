extends CanvasLayer
class_name EndScreen
# Экран конца забега («Game Over» или «Victory!»). Анимации:
#   фон темнеет, панель падает сверху и отскакивает;
#   заголовок печатается по буквам и дальше живёт: «Victory!» волнуется золотом,
#   «Game Over» дрожит красным (эффекты [wave] и [shake] у RichTextLabel);
#   под заголовком проявляется статистика забега (RunStats): время, уровень, убийства
#   и урон каждого оружия; числа отсчитываются от нуля;
#   кнопки выезжают по очереди и откликаются на наведение и нажатие (UiFx.juicy_button);
#   после нажатия любой кнопки экран плавно гаснет

const DEFEAT_TEXT := "[center][color=#ff6a5a][shake rate=10.0 level=5]Game Over[/shake][/color][/center]"
const VICTORY_TEXT := "[center][color=#ffd84a][wave amp=40.0 freq=4.0]Victory![/wave][/color][/center]"
const LEVEL_SCENE := "res://levels/dungeon/level.tscn"
const MAIN_MENU_SCENE := "res://ui/main_menu/main_menu.tscn"

# Оружие в статистике урона: метка урона (HitBoxComponent.source) -> подпись; иконки — из WeaponHUD
const WEAPON_NAMES := {&"sword": "Sword", &"axe": "Axes", &"fireball": "Fireball"}
const HEADER_COLOR := Color("ffd84a")
const NAME_COLOR := Color("c8b48c")
const COUNT_UP_TIME := 0.7   # за сколько числа статистики доходят до итога, сек

@onready var label: RichTextLabel = %Label
@onready var panel_container = $MarginContainer/PanelContainer
@onready var restart_button: Button = %RestartButton
@onready var main_menu_button: Button = %MainMenuButton
@onready var quit_button: Button = %QuitButton
@onready var stats_box: HBoxContainer = %Stats

var leaving := false
var counters: Array[Dictionary] = []   # {"label", "value", "format"} — числа для отсчёта


func _ready():
	label.text = DEFEAT_TEXT
	get_tree().paused = true
	UiFx.juicy_button(restart_button)
	UiFx.juicy_button(main_menu_button)
	UiFx.juicy_button(quit_button)
	fill_stats()
	play_in()


func change_to_victory():
	label.text = VICTORY_TEXT


# ---------------------------------------------------------------- статистика

func fill_stats():
	var stats := get_tree().get_first_node_in_group("run_stats") as RunStats
	if stats == null:
		stats_box.visible = false
		return
	stats.finish()

	var run_grid := add_column("Run", 2)
	add_stat(run_grid, null, "Time", stats.get_time(), format_time)
	add_stat(run_grid, null, "Level", stats.get_level(), format_int)
	add_stat(run_grid, null, "Kills", stats.kills, format_int)

	# Урон — по убыванию; оружие, которое так и не ударило, не показываем
	var damage_grid := add_column("Damage", 3)
	var sources: Array = WEAPON_NAMES.keys().filter(func(source): return stats.get_damage(source) > 0.0)
	sources.sort_custom(func(a, b): return stats.get_damage(a) > stats.get_damage(b))
	for source in sources:
		add_stat(damage_grid, WeaponHUD.WEAPONS[source]["icon"], WEAPON_NAMES[source], stats.get_damage(source), format_int)
	if sources.is_empty():
		add_stat(damage_grid, null, "None", 0, format_int)


# Колонка: заголовок и таблица строк (иконка, подпись, число)
func add_column(title: String, columns: int) -> GridContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	stats_box.add_child(column)
	var header := Label.new()
	header.text = title
	header.add_theme_color_override("font_color", HEADER_COLOR)
	column.add_child(header)
	var grid := GridContainer.new()
	grid.columns = columns
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 0)
	column.add_child(grid)
	return grid


func add_stat(grid: GridContainer, icon: Texture2D, title: String, value: float, format: Callable):
	if grid.columns == 3:
		var icon_rect := TextureRect.new()
		icon_rect.texture = icon
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.custom_minimum_size = Vector2(14, 14)
		grid.add_child(icon_rect)
	var name_label := Label.new()
	name_label.text = title
	name_label.add_theme_color_override("font_color", NAME_COLOR)
	grid.add_child(name_label)
	var value_label := Label.new()
	value_label.text = format.call(value)   # итоговая ширина сразу: панель не прыгает при отсчёте
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(value_label)
	counters.append({"label": value_label, "value": value, "format": format})


func format_time(seconds: float) -> String:
	var total := int(seconds)
	return "%d:%02d" % [floori(total / 60.0), total % 60]


# 12345 -> «12,345»
func format_int(value: float) -> String:
	var digits := str(int(round(value)))
	var result := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			result += ","
		result += digits[i]
	return result


# ---------------------------------------------------------------- появление

func play_in():
	var buttons: Array[Button] = [restart_button, main_menu_button, quit_button]
	panel_container.modulate.a = 0.0
	label.visible_ratio = 0.0
	stats_box.modulate.a = 0.0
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
	# ...статистика проявляется, и её числа бегут от нуля до итога...
	tween.parallel().tween_property(stats_box, "modulate:a", 1.0, 0.25).set_delay(0.3)
	for counter in counters:
		var value_label: Label = counter["label"]
		var format: Callable = counter["format"]
		tween.parallel().tween_method(func(v): value_label.text = format.call(v), 0.0, float(counter["value"]), COUNT_UP_TIME)\
			.set_delay(0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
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
