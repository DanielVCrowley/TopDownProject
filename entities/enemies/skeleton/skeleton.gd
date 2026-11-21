extends CharacterBody2D

enum State { CHASE, WINDUP, ATTACK, COOLDOWN }

@onready var health_component = $HealthCompanent
@onready var animated_sprite_2d = $AnimatedSprite2D
@onready var movement_component = $MovementComponent
@onready var attack_hit_box = $AttackHitBox
@onready var attack_shape = $AttackHitBox/CollisionShape2D

@export var death_scene: PackedScene
@export var corpse_linger := 1.0   # сколько тело лежит после анимации смерти, сек
@export var corpse_fade := 0.5     # за сколько тело растворяется, сек

@export_group("Сложность")
@export_range(1, 10) var difficulty_level: int = 1  # уровень сложности монстра
@export var base_damage: float = 5.0               # урон монстра 1-го уровня

@export_group("Атака")
@export var attack_range = 45.0        # с какого расстояния до игрока скелет начинает атаку
@export var attack_windup = 0.4       # задержка перед ударом: скелет замирает, готовясь бить
@export var attack_cooldown = 0.5      # пауза после удара, прежде чем снова идти/бить
@export var strike_frames: Array[int] = [6, 7]  # кадры анимации Attack, где меч наносит урон

@export_group("Сильный скелет")
# Сильный скелет появляется раз в пару минут (см. EnemySpawner): крупнее, быстрее,
# больнее бьёт, обведён красным и проходит сквозь других монстров
@export var elite := false
@export var elite_scale := 1.5
@export var elite_damage_multiplier := 2.0
@export var elite_health_multiplier := 6.0
@export var elite_speed_multiplier := 1.5       # скорость передвижения
@export var elite_animation_speed := 1.5        # скорость анимаций (и замаха/паузы между ударами)
@export var elite_outline_color := Color(0.92, 0.12, 0.12)

const ELITE_SHADER = preload("res://common/shaders/elite_outline.gdshader")

var state = State.CHASE
var cooldown_left = 0.0
var windup_left = 0.0


var stat_multiplier := 1.0   # усиление от времени забега, фиксируется при появлении


# Урон растёт пропорционально уровню сложности и времени забега
func get_damage() -> float:
	var damage = base_damage * difficulty_level * stat_multiplier
	if elite:
		damage *= elite_damage_multiplier
	return damage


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
	if elite:
		setup_elite()
	health_component.died.connect(on_died)
	animated_sprite_2d.frame_changed.connect(on_frame_changed)
	animated_sprite_2d.animation_finished.connect(on_animation_finished)
	attack_shape.disabled = true


func _process(delta):
	match state:
		State.CHASE:
			if is_player_in_attack_range():
				start_windup()
			else:
				chase()
		State.WINDUP:
			stop_moving()
			windup_left -= delta
			if windup_left <= 0.0:
				start_attack()
		State.ATTACK:
			stop_moving()
		State.COOLDOWN:
			stop_moving()
			cooldown_left -= delta
			if cooldown_left <= 0.0:
				state = State.CHASE


func setup_elite():
	scale = Vector2.ONE * elite_scale   # вместе со спрайтом растут хитбоксы
	attack_range *= elite_scale
	health_component.max_health *= elite_health_multiplier
	health_component.current_health = health_component.max_health
	movement_component.max_speed = roundi(movement_component.max_speed * elite_speed_multiplier)
	movement_component.acceleration *= elite_speed_multiplier
	animated_sprite_2d.speed_scale = elite_animation_speed
	attack_windup /= elite_animation_speed
	attack_cooldown /= elite_animation_speed
	# Красная обводка; материал заменяет материал вспышки — вспышка в нём тоже есть
	var mat = ShaderMaterial.new()
	mat.shader = ELITE_SHADER
	mat.set_shader_parameter("outline_color", elite_outline_color)
	animated_sprite_2d.material = mat
	add_to_group("ignore_crowd")   # не расталкивается с толпой и не расталкивает её


func chase():
	var direction = movement_component.get_direction()
	movement_component.move_in_direction(self, direction)
	if direction != Vector2.ZERO:
		animated_sprite_2d.play("Run")
	face_towards(direction)


# Плавно тормозим на месте
func stop_moving():
	var delta = get_process_delta_time()
	movement_component.accelerate_to_direction(Vector2.ZERO, delta)
	# соседи всё равно расталкивают, даже когда скелет бьёт
	movement_component.move_body(self, movement_component.current_velocity + movement_component.get_separation(self), delta)


# Замах: скелет останавливается, поворачивается к игроку и замирает в первом кадре атаки.
# Направление удара выбирается сейчас — за время замаха от удара можно отойти
func start_windup():
	state = State.WINDUP
	windup_left = attack_windup
	face_towards(movement_component.get_direction())
	animated_sprite_2d.play("Attack")
	animated_sprite_2d.pause()
	animated_sprite_2d.frame = 0


func start_attack():
	state = State.ATTACK
	animated_sprite_2d.play("Attack")


# Хитбокс меча включается только на кадрах удара
func on_frame_changed():
	if animated_sprite_2d.animation != &"Attack":
		return
	attack_shape.set_deferred("disabled", !strike_frames.has(animated_sprite_2d.frame))


func on_animation_finished():
	if animated_sprite_2d.animation != &"Attack":
		return
	attack_shape.set_deferred("disabled", true)
	state = State.COOLDOWN
	cooldown_left = attack_cooldown
	animated_sprite_2d.play("Idle")


func is_player_in_attack_range() -> bool:
	var player = movement_component.get_player()
	if player == null || global_position.distance_to(player.global_position) > attack_range:
		return false
	# Не бьём сквозь стену: путь до игрока по подземелью тоже должен быть коротким
	var map = movement_component.get_map()
	if map == null:
		return true
	var cells = map.get_path_distance(global_position)
	return cells >= 0 && cells <= 4


# Поворачиваем и спрайт, и хитбокс меча
func face_towards(direction: Vector2):
	var face_sign = sign(direction.x)
	if face_sign != 0:
		animated_sprite_2d.scale.x = face_sign
		attack_hit_box.scale.x = face_sign


func on_died():
	var back_layer = get_tree().get_first_node_in_group("BackLayer")
	# Общий компонент смерти нужен только ради звука — его распад на частицы скелету не нужен
	var death_instance = death_scene.instantiate() as DeathComp
	back_layer.add_child(death_instance)
	death_instance.sprite_offset.visible = false
	death_instance.global_position = global_position
	spawn_corpse(back_layer)
	queue_free()


# Тело падает анимацией Death из спрайт-листа, полежит и растворяется.
# Это отдельный спрайт: сам скелет удаляется сразу и больше не бьёт и не мешает
func spawn_corpse(layer: Node):
	var corpse = AnimatedSprite2D.new()
	corpse.sprite_frames = animated_sprite_2d.sprite_frames
	corpse.offset = animated_sprite_2d.offset
	corpse.scale = animated_sprite_2d.scale * scale   # у сильного скелета увеличен весь узел
	if elite:
		var mat = ShaderMaterial.new()
		mat.shader = ELITE_SHADER
		mat.set_shader_parameter("outline_color", elite_outline_color)
		corpse.material = mat
		corpse.speed_scale = elite_animation_speed
	layer.add_child(corpse)
	corpse.global_position = animated_sprite_2d.global_position
	corpse.play("Death")

	# Длительность падения считаем сами, чтобы растворение не зависело от сигналов анимации
	var frames = corpse.sprite_frames
	var fall_time = frames.get_frame_count("Death") / maxf(frames.get_animation_speed("Death"), 0.001)
	var tween = corpse.create_tween()
	tween.tween_interval(fall_time + corpse_linger)
	# Постепенно гаснет и чуть «оседает» в землю
	tween.tween_property(corpse, "modulate:a", 0.0, corpse_fade)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(corpse, "position:y", corpse.position.y + 3.0, corpse_fade)
	tween.tween_callback(corpse.queue_free)
