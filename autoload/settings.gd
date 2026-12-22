extends Node
# Настройки игрока (автозагрузка Settings): громкость шин Master, Music и SFX
# и полноэкранный режим. Хранятся в user://settings.cfg (на Windows это
# %APPDATA%\Godot\app_userdata\TopDownProject) и применяются при запуске игры.
# Меняет их панель настроек (ui/settings/settings_panel.tscn) в главном меню и в паузе;
# файл сохраняется сам через полсекунды после последнего изменения.
#
# Громкость — доля 0..1, как стоит ползунок. Шине уходит её квадрат: так громкость
# на слух убывает равномерно (половина ползунка — около −12 дБ), а 0 — полная тишина

signal changed   # значения перечитаны из файла

const BUSES: Array[StringName] = [&"Master", &"Music", &"SFX"]
const SAVE_DELAY := 0.5   # сек: ползунок тянут — файл пишется один раз, когда его отпустят

var path := "user://settings.cfg"   # тесты подменяют путь, чтобы не трогать настройки игрока
var volumes := {&"Master": 1.0, &"Music": 1.0, &"SFX": 1.0}
var fullscreen := false

var save_time_left := -1.0   # меньше нуля — сохранять нечего


func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS   # настройки меняют и на паузе
	load_settings()


func _process(delta):
	if save_time_left < 0.0:
		return
	save_time_left -= delta
	if save_time_left < 0.0:
		save_settings()


# Игру закрыли раньше, чем истекла задержка: сохраняем сразу
func _exit_tree():
	if save_time_left >= 0.0:
		save_settings()


func get_volume(bus: StringName) -> float:
	return volumes.get(bus, 1.0)


func set_volume(bus: StringName, value: float):
	if not volumes.has(bus):
		push_warning("Settings: неизвестная шина %s" % bus)
		return
	volumes[bus] = clampf(value, 0.0, 1.0)
	_apply_volume(bus)
	_schedule_save()


func set_fullscreen(value: bool):
	fullscreen = value
	_apply_fullscreen()
	_schedule_save()


# Файла нет или значение испорчено — остаётся значение по умолчанию
func load_settings():
	var config := ConfigFile.new()
	config.load(path)
	for bus in BUSES:
		var raw = config.get_value("audio", _key(bus), 1.0)
		volumes[bus] = clampf(float(raw), 0.0, 1.0) if (raw is float or raw is int) else 1.0
		_apply_volume(bus)
	var raw_fullscreen = config.get_value("video", "fullscreen", false)
	fullscreen = raw_fullscreen if raw_fullscreen is bool else false
	_apply_fullscreen()
	save_time_left = -1.0
	changed.emit()


func save_settings():
	save_time_left = -1.0
	var config := ConfigFile.new()
	for bus in BUSES:
		config.set_value("audio", _key(bus), volumes[bus])
	config.set_value("video", "fullscreen", fullscreen)
	var error := config.save(path)
	if error != OK:
		push_warning("Settings: не удалось сохранить %s: %s" % [path, error_string(error)])


func _schedule_save():
	save_time_left = SAVE_DELAY


func _key(bus: StringName) -> String:
	return String(bus).to_lower()


func _apply_volume(bus: StringName):
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		return
	var value: float = volumes[bus]
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(value * value, 0.0001)))   # не ниже −80 дБ
	AudioServer.set_bus_mute(index, value <= 0.0)


func _apply_fullscreen():
	if DisplayServer.get_name() == "headless":
		return
	var is_fullscreen := DisplayServer.window_get_mode() >= DisplayServer.WINDOW_MODE_FULLSCREEN
	if is_fullscreen != fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
