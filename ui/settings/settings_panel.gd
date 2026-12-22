extends CenterContainer
class_name SettingsPanel
# Панель настроек: громкость (общая, музыка, звуки) и полноэкранный режим.
# Её открывают главное меню и меню паузы: open() показывает панель, Back или Esc
# закрывают её и шлют closed. Значения сразу уходят в автозагрузку Settings, она их и сохраняет.
# Когда отпускаешь ползунок общей громкости или звуков, звучит удар меча — слышно, что вышло

signal closed

@onready var panel: PanelContainer = $PanelContainer
@onready var fullscreen_button: Button = %FullscreenButton
@onready var back_button: Button = %BackButton
@onready var preview_sound: AudioStreamPlayer = $PreviewSound

# Шина -> [ползунок 0..100, подпись с процентами]
@onready var rows := {
	&"Master": [%MasterSlider, %MasterValue],
	&"Music": [%MusicSlider, %MusicValue],
	&"SFX": [%SfxSlider, %SfxValue],
}

var is_open := false
var fade_tween: Tween


func _ready():
	visible = false
	UiFx.juicy_button(fullscreen_button)
	UiFx.juicy_button(back_button)
	for bus in rows:
		var slider: HSlider = rows[bus][0]
		slider.value_changed.connect(_on_slider_value_changed.bind(bus))
		if bus != &"Music":   # музыку слышно и так, если она играет
			slider.drag_ended.connect(_on_slider_drag_ended)
	refresh()


func _unhandled_input(event):
	if is_open and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		close()


# Ползунки и кнопка показывают то, что сейчас записано в Settings
func refresh():
	for bus in rows:
		var slider: HSlider = rows[bus][0]
		slider.set_value_no_signal(roundf(Settings.get_volume(bus) * 100.0))
		_update_value_label(bus)
	_update_fullscreen_text()


func open():
	if is_open:
		return
	is_open = true
	refresh()
	visible = true
	_restart_fade()
	modulate.a = 0.0
	fade_tween.tween_property(self, "modulate:a", 1.0, 0.12)
	# Панель «прыгает», когда контейнер уже расставил её по центру
	(func(): UiFx.pop(panel, 0.12)).call_deferred()


func close():
	if not is_open:
		return
	is_open = false
	_restart_fade()
	fade_tween.tween_property(self, "modulate:a", 0.0, 0.1)
	fade_tween.tween_callback(hide)
	closed.emit()


# Спрятать сразу, без анимации и без сигнала: меню паузы открывают заново
func hide_now():
	is_open = false
	if fade_tween != null and fade_tween.is_valid():
		fade_tween.kill()
	visible = false


func _restart_fade():
	if fade_tween != null and fade_tween.is_valid():
		fade_tween.kill()
	fade_tween = create_tween()


func _update_value_label(bus: StringName):
	var slider: HSlider = rows[bus][0]
	var label: Label = rows[bus][1]
	label.text = "%d%%" % int(slider.value)


func _update_fullscreen_text():
	fullscreen_button.text = "Fullscreen: On" if Settings.fullscreen else "Fullscreen: Off"


func _on_slider_value_changed(value: float, bus: StringName):
	Settings.set_volume(bus, value / 100.0)
	_update_value_label(bus)


func _on_slider_drag_ended(_value_changed: bool):
	preview_sound.play()


func _on_fullscreen_button_pressed():
	Settings.set_fullscreen(not Settings.fullscreen)
	_update_fullscreen_text()


func _on_back_button_pressed():
	close()
