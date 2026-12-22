class_name UiFx
extends RefCounted
# Общие анимации интерфейса: «прыжок», тряска, вспышка, живые кнопки, искры, затемнение экрана.
# Собраны в одном месте, чтобы весь интерфейс двигался в одном стиле — короткие упругие движения.
# Твины создаются на самом элементе: удалили элемент — анимация остановилась вместе с ним.
# Повторный вызов той же анимации прерывает предыдущую, поэтому частые события не копятся.

const POP_TIME := 0.3
const SHAKE_TIME := 0.25
const FLASH_TIME := 0.25
const BACKGROUND_COLOR := Color(0.07, 0.06, 0.07)   # цвет фона проекта (rendering/environment)


# «Прыжок»: элемент резко увеличивается и пружинисто возвращается к rest_scale
static func pop(item, strength := 0.25, rest_scale := Vector2.ONE, duration := POP_TIME) -> Tween:
	_center_pivot(item)
	var tween := _restart(item, &"_uifx_pop")
	item.scale = rest_scale * (1.0 + strength)
	tween.tween_property(item, "scale", rest_scale, duration)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return tween


# Тряска на месте: элемент дрожит всё слабее и возвращается в исходную точку
static func shake(item, strength := 3.0, duration := SHAKE_TIME) -> Tween:
	# Исходная точка запоминается при первой тряске: новая тряска поверх старой не сдвигает элемент
	var home: Vector2 = item.get_meta(&"_uifx_home", item.position)
	item.set_meta(&"_uifx_home", home)
	var tween := _restart(item, &"_uifx_shake")
	var steps := 6
	for i in steps:
		var power := strength * (1.0 - float(i) / steps)
		var shift := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * power
		tween.tween_property(item, "position", home + shift, duration / (steps + 1))
	tween.tween_property(item, "position", home, duration / (steps + 1))
	tween.tween_callback(item.remove_meta.bind(&"_uifx_home"))
	return tween


# Вспышка: элемент светлеет и возвращается к обычному цвету.
# Меняется self_modulate, поэтому дети элемента и его прозрачность не затрагиваются
static func flash(item, color := Color(1.8, 1.8, 1.8), duration := FLASH_TIME) -> Tween:
	var tween := _restart(item, &"_uifx_flash")
	item.self_modulate = color
	tween.tween_property(item, "self_modulate", Color.WHITE, duration).set_ease(Tween.EASE_OUT)
	return tween


# Живая кнопка: при наведении увеличивается и светлеет, при нажатии сплющивается и пружинит
static func juicy_button(button: BaseButton) -> void:
	button.pivot_offset = button.size / 2.0
	button.resized.connect(func(): button.pivot_offset = button.size / 2.0)
	button.mouse_entered.connect(func(): _hover_button(button, true))
	button.mouse_exited.connect(func(): _hover_button(button, false))
	button.button_down.connect(func():
		var tween := _restart(button, &"_uifx_hover")
		button.scale = Vector2(1.14, 0.86)
		tween.tween_property(button, "scale", Vector2.ONE * 1.08, 0.25)\
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))


static func _hover_button(button: BaseButton, hovered: bool) -> void:
	var tween := _restart(button, &"_uifx_hover").set_parallel()
	tween.tween_property(button, "scale", Vector2.ONE * (1.08 if hovered else 1.0), 0.15)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(button, "self_modulate", Color(1.25, 1.25, 1.25) if hovered else Color.WHITE, 0.15)


# Пиксельные искры от краёв прямоугольника rect (в координатах parent): разлетаются наружу
# во все стороны, вспыхивают белым и тают в цвет color. Узел удаляется сам
static func burst_from_rect(parent: Node, rect: Rect2, color := Color("ffd84a"), amount := 48) -> CPUParticles2D:
	var particles := CPUParticles2D.new()
	particles.texture = _spark_texture()
	particles.one_shot = true
	particles.emitting = false
	particles.amount = amount
	particles.lifetime = 0.7
	particles.explosiveness = 1.0
	particles.z_index = 10   # поверх элемента, из которого вылетают
	# Точки по периметру с нормалями наружу: искра летит от своего края
	var half := rect.size / 2.0
	var points := PackedVector2Array()
	var normals := PackedVector2Array()
	var step := 6.0
	var x := -half.x
	while x <= half.x:
		points.append(Vector2(x, -half.y))
		normals.append(Vector2.UP)
		points.append(Vector2(x, half.y))
		normals.append(Vector2.DOWN)
		x += step
	var y := -half.y
	while y <= half.y:
		points.append(Vector2(-half.x, y))
		normals.append(Vector2.LEFT)
		points.append(Vector2(half.x, y))
		normals.append(Vector2.RIGHT)
		y += step
	particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_DIRECTED_POINTS
	particles.emission_points = points
	particles.emission_normals = normals
	particles.direction = Vector2.RIGHT   # вдоль нормали точки
	particles.spread = 35.0
	particles.initial_velocity_min = 60.0
	particles.initial_velocity_max = 190.0
	particles.damping_min = 60.0
	particles.damping_max = 120.0
	particles.gravity = Vector2(0, 90)
	particles.scale_amount_min = 0.7
	particles.scale_amount_max = 1.3
	# Белая вспышка → цвет искры → тает
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	ramp.colors = PackedColorArray([Color.WHITE, color, Color(color, 0.0)])
	particles.color_ramp = ramp
	particles.position = rect.get_center()
	parent.add_child(particles)
	particles.emitting = true
	particles.finished.connect(particles.queue_free)
	return particles


# Искра — белый квадратик 3×3 пикселя (цвет задаёт color_ramp); создаётся один раз
static var _spark_texture_cache: Texture2D

static func _spark_texture() -> Texture2D:
	if _spark_texture_cache == null:
		var image := Image.create(3, 3, false, Image.FORMAT_RGBA8)
		image.fill(Color.WHITE)
		_spark_texture_cache = ImageTexture.create_from_image(image)
	return _spark_texture_cache


# Затемнение всего экрана цветом фона: from_alpha → to_alpha. Слой поверх всего и работает на паузе.
# Проявление (to_alpha = 0) убирает слой само; затемнение оставляет его, пока экран не сменится
static func screen_fade(host: Node, from_alpha: float, to_alpha: float, duration := 0.4) -> Tween:
	var layer := CanvasLayer.new()
	layer.layer = 100
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var rect := ColorRect.new()
	rect.color = BACKGROUND_COLOR
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Пока экран гаснет, клики не проходят сквозь затемнение
	rect.mouse_filter = Control.MOUSE_FILTER_STOP if to_alpha > from_alpha else Control.MOUSE_FILTER_IGNORE
	rect.modulate.a = from_alpha
	layer.add_child(rect)
	host.add_child(layer)
	var tween := rect.create_tween()
	tween.tween_property(rect, "modulate:a", to_alpha, duration)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if to_alpha <= 0.0:
		tween.tween_callback(layer.queue_free)
	return tween


# Экран гаснет, игра снимается с паузы, открывается другая сцена (уровень, главное меню).
# Новая сцена сама проявляется из того же цвета фона
static func fade_to_scene(host: Node, scene_path: String, duration := 0.35) -> void:
	await screen_fade(host, 0.0, 1.0, duration).finished
	host.get_tree().paused = false
	Engine.time_scale = 1.0   # замедление (смерть игрока) не переходит в новую сцену
	host.get_tree().change_scene_to_file(scene_path)


# Экран гаснет, игра закрывается
static func fade_and_quit(host: Node, duration := 0.35) -> void:
	await screen_fade(host, 0.0, 1.0, duration).finished
	host.get_tree().quit()


static func _center_pivot(item) -> void:
	if item is Control:
		item.pivot_offset = item.size / 2.0


# Новый твин на элементе; предыдущий с тем же ключом останавливается
static func _restart(item: Node, key: StringName) -> Tween:
	# get_meta(key, null) считает null «нет значения по умолчанию» и пишет ошибку — сначала проверяем
	if item.has_meta(key):
		var old = item.get_meta(key)
		if old is Tween and old.is_valid():
			old.kill()
	var tween := item.create_tween()
	item.set_meta(key, tween)
	return tween
