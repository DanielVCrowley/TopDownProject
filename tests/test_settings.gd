extends "res://tests/test_case.gd"
# Настройки (BL-21): громкость шин, файл настроек, панель в главном меню и в меню паузы.
# Тесты пишут во временный файл, а после каждого теста возвращают настройки игрока из его файла

const TEST_PATH := "user://test_settings.cfg"
const PANEL_SCENE := "res://ui/settings/settings_panel.tscn"
const MAIN_MENU_SCENE := "res://ui/main_menu/main_menu.tscn"
const PAUSE_MENU_SCENE := "res://ui/pause_menu/pause_menu.tscn"

var settings: Node
var player_path := ""


func before_each():
	settings = tree.root.get_node("Settings")
	player_path = settings.path
	settings.path = TEST_PATH
	_remove_test_file()
	settings.load_settings()   # каждый тест — со значений по умолчанию, что бы ни стояло у игрока


func after_each():
	_remove_test_file()
	settings.path = player_path
	settings.load_settings()   # громкость игрока обратно, несохранённые изменения теста забыты


func _remove_test_file():
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)


func bus_db(bus: StringName) -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus))


func bus_muted(bus: StringName) -> bool:
	return AudioServer.is_bus_mute(AudioServer.get_bus_index(bus))


func press_pause():
	var event := InputEventAction.new()
	event.action = &"pause"
	event.pressed = true
	tree.root.push_input(event)
	await frames(1)


# ---------------------------------------------------------------- громкость и файл

func test_volume_goes_to_bus_as_square():
	settings.set_volume(&"Music", 0.5)
	check_near(bus_db(&"Music"), linear_to_db(0.25), "половина ползунка — четверть по амплитуде", 0.01)
	check(not bus_muted(&"Music"), "музыка не заглушена")
	settings.set_volume(&"SFX", 0.0)
	check(bus_muted(&"SFX"), "0 — звуки заглушены")
	settings.set_volume(&"SFX", 1.0)
	check_near(bus_db(&"SFX"), 0.0, "100% — 0 дБ, как было до настроек")
	check(not bus_muted(&"SFX"), "звуки снова слышны")
	settings.set_volume(&"Master", 3.0)
	check_eq(settings.get_volume(&"Master"), 1.0, "громкость не выше 100%")


func test_save_and_load_round_trip():
	settings.set_volume(&"Master", 0.8)
	settings.set_volume(&"Music", 0.35)
	settings.set_volume(&"SFX", 0.0)
	settings.fullscreen = true
	settings.save_settings()
	settings.volumes = {&"Master": 1.0, &"Music": 1.0, &"SFX": 1.0}
	settings.fullscreen = false
	settings.load_settings()
	check_near(settings.get_volume(&"Master"), 0.8, "общая громкость из файла")
	check_near(settings.get_volume(&"Music"), 0.35, "музыка из файла")
	check_eq(settings.get_volume(&"SFX"), 0.0, "звуки из файла")
	check(bus_muted(&"SFX"), "после загрузки громкость применена к шине")
	check_eq(settings.fullscreen, true, "полный экран из файла")


func test_missing_or_broken_file_gives_defaults():
	settings.set_volume(&"Music", 0.2)
	settings.load_settings()   # файла нет
	check_eq(settings.get_volume(&"Music"), 1.0, "без файла — 100%")
	check_eq(settings.fullscreen, false, "без файла — в окне")
	var config := ConfigFile.new()
	config.set_value("audio", "master", "loud")
	config.set_value("audio", "music", 2.5)
	config.set_value("audio", "sfx", -1)
	config.set_value("video", "fullscreen", "yes")
	config.save(TEST_PATH)
	settings.load_settings()
	check_eq(settings.get_volume(&"Master"), 1.0, "не число — значение по умолчанию")
	check_eq(settings.get_volume(&"Music"), 1.0, "больше 1 — обрезается до 100%")
	check_eq(settings.get_volume(&"SFX"), 0.0, "меньше 0 — обрезается до 0")
	check_eq(settings.fullscreen, false, "не bool — в окне")


func test_saves_itself_after_change():
	settings.set_volume(&"Music", 0.45)
	check(not FileAccess.file_exists(TEST_PATH), "пока тянут ползунок, файл не пишется")
	check(await wait_until(func(): return FileAccess.file_exists(TEST_PATH), 2.0), "файл записан после задержки")
	var config := ConfigFile.new()
	config.load(TEST_PATH)
	check_near(float(config.get_value("audio", "music", -1.0)), 0.45, "в файле новая громкость музыки")


# ---------------------------------------------------------------- панель

func test_panel_sliders_and_buttons():
	settings.set_volume(&"SFX", 0.6)
	var panel: SettingsPanel = add_node(load(PANEL_SCENE).instantiate())
	await frames(1)
	panel.open()
	check(panel.visible and panel.is_open, "open() показывает панель")
	var sfx_slider: HSlider = panel.get_node("%SfxSlider")
	check_eq(sfx_slider.value, 60.0, "ползунок показывает текущую громкость")
	panel.get_node("%MusicSlider").value = 40.0
	check_near(settings.get_volume(&"Music"), 0.4, "ползунок меняет громкость музыки")
	check_eq(panel.get_node("%MusicValue").text, "40%", "подпись с процентами")
	var fullscreen_button: Button = panel.get_node("%FullscreenButton")
	fullscreen_button.pressed.emit()
	check_eq(settings.fullscreen, true, "кнопка включает полный экран")
	check_eq(fullscreen_button.text, "Fullscreen: On", "текст кнопки")
	fullscreen_button.pressed.emit()
	check_eq(settings.fullscreen, false, "и выключает")
	var closed := [false]
	panel.closed.connect(func(): closed[0] = true)
	panel.get_node("%BackButton").pressed.emit()
	check(closed[0] and not panel.is_open, "Back закрывает панель и шлёт closed")
	check(await wait_until(func(): return not panel.visible, 1.0), "панель прячется")


func test_main_menu_opens_and_closes_settings():
	var menu = add_node(load(MAIN_MENU_SCENE).instantiate())
	await frames(2)
	menu.settings_button.pressed.emit()
	check(menu.settings_panel.is_open, "Settings открывает панель")
	check(await wait_until(func(): return not menu.menu_box.visible, 1.0), "меню прячется под панелью")
	await press_pause()
	check(not menu.settings_panel.is_open, "Esc закрывает панель")
	check(menu.menu_box.visible, "меню снова видно")
	check(await wait_until(func(): return menu.menu_box.modulate.a >= 0.99, 1.0), "меню проявилось")


func test_pause_menu_esc_closes_settings_first():
	var pause = add_node(load(PAUSE_MENU_SCENE).instantiate())
	await frames(1)
	await press_pause()
	check(pause.is_open and tree.paused, "Esc ставит паузу")
	pause.settings_button.pressed.emit()
	check(pause.settings_panel.is_open and not pause.panel.visible, "Settings: вместо паузы — панель настроек")
	await press_pause()
	check(not pause.settings_panel.is_open, "первый Esc закрывает настройки")
	check(pause.is_open and tree.paused and pause.panel.visible, "игра остаётся на паузе, видно меню паузы")
	await press_pause()
	check(not pause.is_open and not tree.paused, "второй Esc снимает паузу")
	await press_pause()
	check(pause.panel.visible and not pause.settings_panel.is_open, "пауза открывается заново со своим меню")
