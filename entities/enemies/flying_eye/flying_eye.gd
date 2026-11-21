extends CharacterBody2D

enum State { CHASE, WINDUP, DASH }

@onready var health_component = $HealthCompanent
@onready var animated_sprite_2d = $AnimatedSprite2D
@onready var movement_component = $MovementComponent

@export var death_scene: PackedScene
@export var sprite: CompressedTexture2D

@export_group("Сложность")
@export_range(1, 10) var difficulty_level: int = 1  # уровень сложности монстра
@export var base_damage: float = 5.0               # урон монстра 1-го уровня

@export_group("Рывок")
@export var can_dash = false            # включено только у глаза
@export var attack_range = 200.0        # дистанция до игрока, на которой крутится РНГ
@export var roll_interval = 1.0         # как часто бросается РНГ, сек
@export var roll_max = 20               # РНГ от 0 до roll_max включительно
@export var dash_roll_threshold = 17    # выпало >= этого числа — рывок
@export var windup_time = 2.0           # остановка перед рывком
@export var target_lock_time = 0.5      # за сколько секунд до рывка фиксируется цель
@export var dash_speed = 400.0
@export var dash_distance = 120.0       # дальность рывка в пикселях

const ENEMY_LAYER = 3  # физический слой монстров (значение 4)
const GLOW_COLOR = Color(2.2, 0.55, 0.55)  # значения > 1 дают эффект свечения
const BODY_CENTER = Vector2(0, -12)        # центр глаза относительно его позиции

@export_group("Анимация рывка")
@export var trail_color = Color(1.0, 0.15, 0.15)
@export var trail_width = 7.0
@export var trail_fade_time = 0.4    # сколько гаснет луч после рывка
@export var glow_fade_time = 0.3     # сколько глаз возвращается к обычному цвету
@export var alert_offset = Vector2(0, -42)       # позиция «!» над глазом
@export var alert_color = Color(1.0, 0.85, 0.2)

var state = State.CHASE
var base_collision_layer = 0
var base_collision_mask = 0
var state_time_left = 0.0
var dash_direction = Vector2.ZERO
var dash_target = Vector2.ZERO  # куда полетит рывок
var target_locked = false       # цель зафиксирована и больше не следит за игроком
var roll_timer: Timer
var dash_trail: Line2D
var glow_tween: Tween
var alert_mark: Node2D
var alert_tween: Tween


var stat_multiplier := 1.0   # усиление от времени забега, фиксируется при появлении


# Урон растёт пропорционально уровню сложности и времени забега
func get_damage() -> float:
	return base_damage * difficulty_level * stat_multiplier


# Чем позже появился монстр, тем больше у него HP и урона (см. ArenaTimeManager)
func apply_time_scaling():
	var arena = get_tree().get_first_node_in_group("arena_time_manager")
	if arena == null:
		return
	stat_multiplier = arena.get_enemy_stat_multiplier()
	health_component.max_health *= stat_multiplier
	health_component.current_health = health_component.max_health


func _ready():
	apply_time_scaling()
	health_component.died.connect(on_died)
	base_collision_layer = collision_layer
	base_collision_mask = collision_mask
	if can_dash:
		# Свой таймер у каждого глаза
		roll_timer = Timer.new()
		roll_timer.one_shot = true
		roll_timer.timeout.connect(on_roll_timer_timeout)
		add_child(roll_timer)
		create_alert_mark()


func _process(delta):
	match state:
		State.CHASE:
			process_chase()
		State.WINDUP:
			process_windup(delta)
		State.DASH:
			process_dash(delta)


func process_chase():
	var direction = movement_component.get_direction()
	movement_component.move_in_direction(self, direction)

	if direction.x != 0 || direction.y != 0:
		animated_sprite_2d.play("Run")
	face_towards(direction)

	if can_dash:
		update_roll_timer()


# Таймер РНГ тикает, только пока игрок в радиусе атаки
func update_roll_timer():
	if is_player_in_range():
		if roll_timer.is_stopped():
			# Первый бросок со случайной задержкой, чтобы глаза, вошедшие
			# в радиус одновременно, не бросали РНГ синхронно
			roll_timer.start(randf_range(0.1, roll_interval))
	elif !roll_timer.is_stopped():
		roll_timer.stop()


func on_roll_timer_timeout():
	if state != State.CHASE || !is_player_in_range():
		return
	var roll = randi_range(0, roll_max)
	if roll >= dash_roll_threshold:
		start_windup()
	else:
		roll_timer.start(roll_interval)


func start_windup():
	var player = movement_component.get_player()
	if player == null:
		roll_timer.start(roll_interval)
		return
	dash_target = player.global_position
	target_locked = false
	state = State.WINDUP
	state_time_left = windup_time
	if glow_tween != null && glow_tween.is_valid():
		glow_tween.kill()
	show_alert_mark()


func process_windup(delta):
	# Плавно тормозим до полной остановки
	velocity = movement_component.accelerate_to_direction(Vector2.ZERO)
	move_and_slide()

	# Пока цель не зафиксирована, глаз следит за игроком.
	# За target_lock_time до рывка точка замирает — в этот момент можно увернуться
	if !target_locked:
		var player = movement_component.get_player()
		if player != null:
			dash_target = player.global_position
		if state_time_left <= target_lock_time:
			target_locked = true
	face_towards(dash_target - global_position)

	# Свечение нарастает и пульсирует всё быстрее — подсказка игроку
	var progress = clamp(1.0 - state_time_left / windup_time, 0.0, 1.0)
	var pulse = 0.5 + 0.5 * sin(progress * progress * TAU * 6.0)
	var glow = progress * lerp(0.6, 1.0, pulse)
	animated_sprite_2d.modulate = Color.WHITE.lerp(GLOW_COLOR, glow)

	state_time_left -= delta
	if state_time_left <= 0.0:
		start_dash()


func start_dash():
	hide_alert_mark()
	# Летим в точку, где игрок стоял за target_lock_time до рывка
	dash_direction = (dash_target - global_position).normalized()
	if dash_direction == Vector2.ZERO:
		end_dash()
		return
	state = State.DASH
	state_time_left = dash_distance / dash_speed
	animated_sprite_2d.modulate = GLOW_COLOR
	face_towards(dash_direction)
	set_pass_through(true)
	spawn_dash_trail()


func process_dash(delta):
	velocity = dash_direction * dash_speed
	move_and_slide()
	update_dash_trail()

	state_time_left -= delta
	if state_time_left <= 0.0:
		end_dash()


func end_dash():
	state = State.CHASE
	set_pass_through(false)
	fade_dash_trail()

	# Плавно возвращаемся к обычному цвету
	if glow_tween != null && glow_tween.is_valid():
		glow_tween.kill()
	glow_tween = create_tween()
	glow_tween.tween_property(animated_sprite_2d, "modulate", Color.WHITE, glow_fade_time)
	# Передаём скорость рывка компоненту, чтобы глаз плавно затормозил
	movement_component.current_velocity = velocity
	roll_timer.start(roll_interval)


# Восклицательный знак над глазом на время зарядки рывка
func create_alert_mark():
	alert_mark = Node2D.new()
	alert_mark.position = alert_offset
	alert_mark.visible = false
	add_child(alert_mark)

	var label = Label.new()
	label.text = "!"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(20, 24)
	label.position = -label.size / 2  # центрируем относительно alert_mark
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", alert_color)
	label.add_theme_color_override("font_outline_color", Color(0.25, 0.0, 0.0))
	label.add_theme_constant_override("outline_size", 6)
	alert_mark.add_child(label)


func show_alert_mark():
	if alert_mark == null:
		return
	if alert_tween != null && alert_tween.is_valid():
		alert_tween.kill()
	alert_mark.visible = true
	alert_mark.scale = Vector2.ZERO
	# Выскакивает с небольшим «пружинящим» эффектом
	alert_tween = create_tween()
	alert_tween.tween_property(alert_mark, "scale", Vector2.ONE, 0.25) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func hide_alert_mark():
	if alert_mark == null:
		return
	if alert_tween != null && alert_tween.is_valid():
		alert_tween.kill()
	alert_mark.visible = false


# Красный луч от точки старта рывка до текущей позиции глаза
func spawn_dash_trail():
	var back_layer = get_tree().get_first_node_in_group("BackLayer")
	if back_layer == null:
		return
	dash_trail = Line2D.new()
	dash_trail.width = trail_width
	dash_trail.default_color = trail_color
	dash_trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	dash_trail.end_cap_mode = Line2D.LINE_CAP_ROUND

	# Хвост луча прозрачный, у глаза — яркий
	var gradient = Gradient.new()
	gradient.set_color(0, Color(trail_color, 0.0))
	gradient.set_color(1, Color(trail_color, 0.9))
	dash_trail.gradient = gradient

	# Сужается к хвосту
	var width_curve = Curve.new()
	width_curve.add_point(Vector2(0.0, 0.3))
	width_curve.add_point(Vector2(1.0, 1.0))
	dash_trail.width_curve = width_curve

	# У BackLayer Y-сортировка, поэтому порядок детей не важен: луч опускаем по z.
	# Карта нарисована на z -10, так что луч будет над полом, но под всеми объектами
	dash_trail.z_index = -1
	back_layer.add_child(dash_trail)
	var start = global_position + BODY_CENTER
	dash_trail.add_point(start)
	dash_trail.add_point(start)


func update_dash_trail():
	if is_instance_valid(dash_trail):
		dash_trail.set_point_position(1, global_position + BODY_CENTER)


func fade_dash_trail():
	if !is_instance_valid(dash_trail):
		return
	# Твин привязан к самому лучу, чтобы он догорел даже если глаз умрёт
	var tween = dash_trail.create_tween()
	tween.tween_property(dash_trail, "modulate:a", 0.0, trail_fade_time)
	tween.tween_callback(dash_trail.queue_free)
	dash_trail = null


# Во время рывка глаз пролетает сквозь монстров и игрока (стены по-прежнему мешают).
# Урон игроку наносит EnemyHitBox — он не отключается, а другим монстрам урона не наносит.
func set_pass_through(enabled: bool):
	if enabled:
		collision_layer = 0  # другие монстры перестают в него упираться
		collision_mask = base_collision_mask & ~(1 << (ENEMY_LAYER - 1))  # он не упирается в них
	else:
		collision_layer = base_collision_layer
		collision_mask = base_collision_mask


func is_player_in_range() -> bool:
	var player = movement_component.get_player()
	if player == null || global_position.distance_to(player.global_position) > attack_range:
		return false
	return is_path_short(attack_range)


# Не атакуем сквозь стену: путь до игрока по подземелью тоже должен быть коротким
func is_path_short(max_distance: float) -> bool:
	var map = movement_component.get_map()
	if map == null:
		return true
	var cells = map.get_path_distance(global_position)
	return cells >= 0 && cells * 16 <= max_distance * 1.3  # 16 — размер клетки карты


func face_towards(direction: Vector2):
	var face_sign = sign(direction.x)
	if face_sign != 0:
		animated_sprite_2d.scale.x = face_sign


func on_died():
	fade_dash_trail()
	var back_layer = get_tree().get_first_node_in_group("BackLayer")
	var death_instance = death_scene.instantiate() as DeathComp
	back_layer.add_child(death_instance)
	death_instance.gpu_particles_2d.texture = sprite
	death_instance.sprite_offset.position.y = animated_sprite_2d.offset.y
	death_instance.global_position = global_position
	queue_free()
