extends CharacterBody2D
# Злой маг — мини-босс. Появляется один раз, на 5-й минуте забега (см. EnemySpawner):
# обрушивается с неба недалеко от игрока, вверху экрана появляется полоска его здоровья.
#
# Атаки (перед каждой на полу подсвечивается зона удара — кого она задевает, тот получит урон):
#   «Дух» (Attack1)          — выпад посохом, из пламени вылетает призрак: зона вперёд и вверх
#   «Тёмный взмах» (Attack2) — замах над головой и удар тьмой: зона шире, урон больше, замах дольше
#   «Прыжок» (Jump → Fall)   — если игрок далеко, маг взлетает и обрушивается туда, где игрок
#                              окажется к приземлению (с упреждением); удар по кругу
# Удары игрока атаки не прерывают. TakeHit — оглушение: маг вздрагивает и отшатывается,
# когда с прошлого оглушения потерял заметную долю здоровья (не чаще stagger_cooldown).
# В воздухе (прыжок, появление) маг неуязвим.

enum State { ENTRANCE, CHASE, ATTACK, LEAP_WINDUP, LEAP, RECOVER, HURT }
enum Attack { SPIRIT, SWEEP }
# Какой хитбокс сейчас наносит урон. Включён всегда только один: игрок спрашивает урон
# у владельца хитбокса (get_damage), поэтому урон зависит от того, какой удар активен
enum Hit { NONE, CONTACT, SPIRIT, SWEEP, SLAM }

const DANGER_ZONE = preload("res://entities/enemies/evil_wizard/danger_zone.gd")
const BOSS_HEALTH_BAR = preload("res://ui/hud/boss_health_bar.gd")
const PLAYER_BODY_OFFSET := Vector2(0, -14)       # центр тела игрока относительно ног
const PLAYER_HURT_BOX := Rect2(-8, -28, 16, 28)   # хитбокс игрока относительно ног (примерно)

@onready var health_component: HealthComponent = $HealthCompanent
@onready var movement_component = $MovementComponent
@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D
@onready var hurt_box: Area2D = $HurtBoxComponent
@onready var contact_shape: CollisionShape2D = $ContactHitBox/CollisionShape2D
@onready var spirit_shape: CollisionShape2D = $SpiritHitBox/CollisionShape2D
@onready var sweep_shape: CollisionShape2D = $SweepHitBox/CollisionShape2D
@onready var slam_shape: CollisionShape2D = $SlamHitBox/CollisionShape2D

@export var boss_name := "Evil Wizard"      # подпись над полоской здоровья
@export var exp_bottle_scene: PackedScene
@export var exp_reward := 30                # сколько бутылок опыта выпадает с мага
@export var death_sound: AudioStream

@export_group("Сложность")
@export_range(1, 10) var difficulty_level: int = 3   # уровень сложности монстра
@export var base_damage: float = 5.0                 # урон монстра 1-го уровня
@export var contact_damage_ratio := 0.5              # урон от касания мага — доля базового

@export_group("Погоня")
@export var engage_distance := 190.0   # ближе этого маг не просто идёт к игроку, а встаёт так, чтобы достать ударом
@export var arrive_distance := 6.0     # насколько близко подойти к точке для удара

@export_group("Дух (Attack1)")
@export var spirit_damage_ratio := 1.0
@export var spirit_hold_frame := 2         # кадр, на котором маг замирает с заряженным посохом
@export var spirit_hold_time := 0.4        # сколько длится эта пауза, сек (зона в это время дозаполняется)
@export var spirit_strike_frames: Array[int] = [3, 4, 5]   # кадры, на которых дух наносит урон

@export_group("Тёмный взмах (Attack2)")
@export var sweep_damage_ratio := 1.5
@export var sweep_hold_frame := 3          # посох занесён над головой
@export var sweep_hold_time := 0.5
@export var sweep_strike_frames: Array[int] = [4, 5, 6]

@export_group("Между атаками")
@export var attack_cooldown := 1.1     # от конца удара до начала следующего, сек
@export var recover_time := 0.45       # сколько маг стоит на месте после удара

@export_group("Прыжок (Jump + Fall)")
@export var leap_damage_ratio := 1.25
@export var leap_min_distance := 130.0   # прыгает, если игрок дальше этого
@export var leap_max_distance := 320.0   # дальше этого за один прыжок не улетает
@export var leap_cooldown := 5.5
@export var first_leap_delay := 3.0      # первый прыжок — не раньше, чем через столько секунд после появления
@export var leap_windup := 0.45          # маг приседает, отметка приземления следует за игроком
@export var leap_air_time := 0.85        # полёт; отметка уже не двигается
@export var leap_height := 70.0          # высота прыжка, px
@export var leap_lead := 0.5             # упреждение: какую долю пути за время полёта игрок «пройдёт» в расчёте мага
@export var slam_active_time := 0.12     # сколько длится удар при приземлении, сек
@export var slam_shake := 4.0            # тряска камеры при приземлении, px (0 — без тряски)

@export_group("Появление")
@export var entrance_time := 1.5         # сколько видна отметка до удара о землю
@export var entrance_fall_time := 0.5    # последние полсекунды маг падает с неба
@export var entrance_height := 260.0     # с какой высоты падает, px
@export var entrance_pause := 0.8        # после приземления маг стоит, прежде чем напасть

@export_group("Оглушение (TakeHit)")
@export var stagger_damage_ratio := 0.12   # оглушается, потеряв столько здоровья (доля от максимума)
@export var stagger_cooldown := 4.0
@export var stagger_knockback := 70.0      # скорость, с которой маг отшатывается, px/с

@export_group("Тело после смерти")
@export var corpse_linger := 2.5   # сколько тело лежит после анимации смерти, сек
@export var corpse_fade := 0.8     # за сколько тело растворяется, сек

var state := State.ENTRANCE
var state_time := 0.0                # сколько секунд маг в текущем состоянии
var face := 1.0                      # 1 — смотрит вправо, -1 — влево
var sprite_scale := Vector2.ONE      # исходный масштаб спрайта
var stat_multiplier := 1.0           # усиление от времени забега, фиксируется при появлении
var active_hit := Hit.NONE
var is_dead := false
var base_collision_layer := 0
var air_height := 0.0                # насколько спрайт поднят над землёй

var attack_cooldown_left := 0.0
var leap_cooldown_left := 0.0
var stagger_cooldown_left := 0.0
var stagger_damage := 0.0            # урон, накопленный с прошлого оглушения
var last_health := 0.0
var recover_duration := 0.0

# Текущий удар
var last_attacks: Array[int] = []    # два последних удара — один и тот же не идёт трижды подряд
var attack_animation := &"Attack1"
var attack_shape: CollisionShape2D
var attack_hit := Hit.SPIRIT
var attack_hold_frame := 0
var attack_hold_time := 0.0
var attack_strike_frames: Array[int] = []
var attack_windup := 0.0             # время от начала удара до первого кадра урона
var hold_left := 0.0
var held := false

var leap_from := Vector2.ZERO
var leap_to := Vector2.ZERO

var zone: DANGER_ZONE                # подсветка текущего удара
var health_bar: BOSS_HEALTH_BAR
var hit_box_x := {}                  # исходные x хитбоксов ударов: при повороте они зеркалятся


# Урон растёт с уровнем сложности и временем забега; у каждого удара — своя доля
func get_damage() -> float:
	var ratio := contact_damage_ratio
	match active_hit:
		Hit.SPIRIT:
			ratio = spirit_damage_ratio
		Hit.SWEEP:
			ratio = sweep_damage_ratio
		Hit.SLAM:
			ratio = leap_damage_ratio
	return base_damage * difficulty_level * stat_multiplier * ratio


# Чем позже появился монстр, тем больше у него HP и урона (см. ArenaTimeManager)
func apply_time_scaling():
	var arena = get_tree().get_first_node_in_group("arena_time_manager")
	if arena == null:
		return
	stat_multiplier = arena.get_enemy_stat_multiplier()
	health_component.max_health *= stat_multiplier
	health_component.current_health = health_component.max_health


func _ready():
	add_to_group("ignore_crowd")   # толпа не расталкивает мага, и сам он идёт сквозь неё
	add_to_group("boss")           # спавнер не переносит его, даже если игрок убежал далеко
	apply_time_scaling()
	last_health = health_component.current_health
	base_collision_layer = collision_layer
	sprite_scale = animated_sprite_2d.scale.abs()
	for shape in [spirit_shape, sweep_shape]:
		hit_box_x[shape] = absf(shape.position.x)
	health_component.died.connect(on_died)
	health_component.health_changed.connect(on_health_changed)
	animated_sprite_2d.frame_changed.connect(on_frame_changed)
	animated_sprite_2d.animation_finished.connect(on_animation_finished)
	# Маг появляется в небе: пока не видно, неуязвим и никого не задевает
	set_airborne(true)
	animated_sprite_2d.visible = false
	set_air_height(entrance_height)
	# Спавнер ставит мага на место уже после add_child — отметку на полу рисуем в конце кадра
	start_entrance.call_deferred()
	Global.boss_fight_started.emit(self)   # уровень включает музыку босса


func _process(delta):
	if is_dead:
		return
	attack_cooldown_left = maxf(attack_cooldown_left - delta, 0.0)
	leap_cooldown_left = maxf(leap_cooldown_left - delta, 0.0)
	stagger_cooldown_left = maxf(stagger_cooldown_left - delta, 0.0)
	state_time += delta
	match state:
		State.ENTRANCE:
			process_entrance()
		State.CHASE:
			process_chase()
		State.ATTACK:
			process_attack(delta)
		State.LEAP_WINDUP:
			process_leap_windup()
		State.LEAP:
			process_leap()
		State.RECOVER:
			stop_moving()
			if active_hit == Hit.SLAM and state_time >= slam_active_time:
				set_active_hit(Hit.CONTACT)
			if state_time >= recover_duration:
				set_state(State.CHASE)
		State.HURT:
			stop_moving()   # гасим скорость отскока


func set_state(new_state: State):
	state = new_state
	state_time = 0.0


# ---------------------------------------------------------------- появление

# Маг падает с неба: сначала на полу видна отметка и растёт тень, потом удар о землю
func start_entrance():
	set_state(State.ENTRANCE)
	animated_sprite_2d.play("Fall")
	zone = spawn_slam_zone(global_position)
	create_health_bar()
	leap_cooldown_left = first_leap_delay


func process_entrance():
	if is_instance_valid(zone):
		zone.progress = state_time / entrance_time
	var fall_start := entrance_time - entrance_fall_time
	if state_time >= fall_start:
		animated_sprite_2d.visible = true
		var k := clampf((state_time - fall_start) / entrance_fall_time, 0.0, 1.0)
		set_air_height(entrance_height * (1.0 - k * k))   # падает с ускорением
	if state_time >= entrance_time:
		land()
		recover(entrance_pause)


func create_health_bar():
	var back_layer = get_tree().get_first_node_in_group("BackLayer")
	var parent: Node = back_layer.get_parent() if back_layer != null else get_parent()
	health_bar = BOSS_HEALTH_BAR.new()
	health_bar.boss_name = boss_name
	parent.add_child(health_bar)
	health_bar.set_health(health_component.get_health_value())


# ---------------------------------------------------------------- погоня

func process_chase():
	if active_hit != Hit.CONTACT:
		set_active_hit(Hit.CONTACT)
	var player := movement_component.get_player() as Node2D
	if player == null:
		stop_moving()
		animated_sprite_2d.play("Idle")
		return
	var to_player := player.global_position - global_position
	var distance := to_player.length()

	# Игрок далеко — прыжок
	if leap_cooldown_left <= 0.0 and distance >= leap_min_distance and is_path_short(distance):
		if start_leap_windup():
			return

	# Игрок в зоне одного из ударов — бьём
	if attack_cooldown_left <= 0.0:
		var attack := pick_attack(player)
		if attack >= 0:
			start_attack(attack, player)
			return

	var direction := get_chase_direction(player, distance)
	if direction == Vector2.ZERO:
		stop_moving()
		animated_sprite_2d.play("Idle")
		face_towards(to_player.x)
	else:
		movement_component.move_in_direction(self, direction)
		animated_sprite_2d.play("Run")
		face_towards(direction.x)


# Издалека маг идёт по полю путей в обход стен. Вблизи встаёт сбоку от игрока
# и чуть ниже: дух и взмах летят вперёд и вверх — так игрок окажется посреди зоны удара
func get_chase_direction(player: Node2D, distance: float) -> Vector2:
	if distance > engage_distance or !is_path_short(distance):
		return movement_component.get_direction()
	var spot := get_attack_spot(player)
	if !spot.is_finite():
		return movement_component.get_direction()
	var to_spot := spot - global_position
	if to_spot.length() <= arrive_distance:
		return Vector2.ZERO
	return to_spot.normalized()


# Точка, стоя в которой маг достанет игрока «Духом». Лучшая — когда центр зоны удара
# приходится на тело игрока: сбоку и ниже него. Если там стена, маг встаёт ближе
# по горизонтали (узкий коридор), выше (игрок у нижней стены) или с другой стороны —
# игрок при этом всё равно остаётся в зоне удара
func get_attack_spot(player: Node2D) -> Vector2:
	var side := signf(global_position.x - player.global_position.x)
	if side == 0.0:
		side = -face
	var zone_center := get_shape_rect(spirit_shape, 1.0).get_center()
	# Смещение мага от ног игрока, при котором центр зоны — на теле игрока
	var ideal := Vector2(zone_center.x, PLAYER_BODY_OFFSET.y - zone_center.y)
	for height in [1.0, 0.45, 0.0]:
		for closeness in [1.0, 0.7, 0.5]:
			for s in [side, -side]:
				# Стоя со стороны s, маг смотрит на игрока, то есть в сторону -s
				var spot: Vector2 = player.global_position + Vector2(ideal.x * closeness * s, ideal.y * height)
				if fits(spot):
					return spot
	return Vector2.INF


# Не бьём и не прыгаем сквозь стену: путь до игрока по подземелью ненамного длиннее прямой
func is_path_short(distance: float) -> bool:
	var map = movement_component.get_map()
	if map == null:
		return true
	var cells: int = map.get_path_distance(global_position)
	return cells >= 0 and cells * 16.0 <= distance * 1.4 + 48.0   # 16 — размер клетки карты


# Помещается ли маг, если его ноги стоят в точке feet
func fits(feet: Vector2) -> bool:
	var map = movement_component.get_map()
	if map == null:
		return true
	return map.is_circle_walkable(feet + movement_component.body_offset, movement_component.body_radius)


# Плавно тормозим на месте (стены по-прежнему мешают, например при отскоке)
func stop_moving():
	var delta := get_process_delta_time()
	movement_component.accelerate_to_direction(Vector2.ZERO, delta)
	movement_component.move_body(self, movement_component.current_velocity, delta)


# Поворачиваем спрайт и хитбоксы ударов
func face_towards(dx: float):
	var dir := signf(dx)
	if dir == 0.0 or dir == face:
		return
	face = dir
	animated_sprite_2d.scale.x = sprite_scale.x * face
	for shape in hit_box_x:
		shape.position.x = hit_box_x[shape] * face


# ---------------------------------------------------------------- удары

# Какой удар достанет игрока прямо сейчас (-1 — никакой). Если достают оба — случайный,
# но один и тот же удар не идёт трижды подряд
func pick_attack(player: Node2D) -> int:
	if !is_path_short(global_position.distance_to(player.global_position)):
		return -1
	var dir := signf(player.global_position.x - global_position.x)
	if dir == 0.0:
		dir = face
	var player_box := PLAYER_HURT_BOX
	player_box.position += player.global_position - global_position   # в координатах мага
	var options: Array[int] = []
	# Запас внутрь: на самом краю зоны маг не бьёт, а подходит ближе
	if get_shape_rect(spirit_shape, dir).grow(-10.0).intersects(player_box):
		options.append(Attack.SPIRIT)
	if get_shape_rect(sweep_shape, dir).grow(-10.0).intersects(player_box):
		options.append(Attack.SWEEP)
	if options.size() > 1 and last_attacks.size() >= 2 and last_attacks[0] == last_attacks[1]:
		options.erase(last_attacks[0])
	if options.is_empty():
		return -1
	return options.pick_random()


# Прямоугольник хитбокса удара в координатах мага, если маг смотрит в сторону dir (1 или -1)
func get_shape_rect(shape_node: CollisionShape2D, dir: float) -> Rect2:
	var size: Vector2 = (shape_node.shape as RectangleShape2D).size
	var center := Vector2(hit_box_x[shape_node] * dir, shape_node.position.y)
	return Rect2(center - size / 2.0, size)


# Удар: маг поворачивается к игроку и замахивается. Направление выбирается сейчас —
# за время замаха из зоны можно уйти
func start_attack(attack: int, player: Node2D):
	set_state(State.ATTACK)
	last_attacks.push_front(attack)
	last_attacks.resize(mini(last_attacks.size(), 2))
	if attack == Attack.SPIRIT:
		attack_animation = &"Attack1"
		attack_shape = spirit_shape
		attack_hit = Hit.SPIRIT
		attack_hold_frame = spirit_hold_frame
		attack_hold_time = spirit_hold_time
		attack_strike_frames = spirit_strike_frames
	else:
		attack_animation = &"Attack2"
		attack_shape = sweep_shape
		attack_hit = Hit.SWEEP
		attack_hold_frame = sweep_hold_frame
		attack_hold_time = sweep_hold_time
		attack_strike_frames = sweep_strike_frames
	face_towards(player.global_position.x - global_position.x)
	held = false
	hold_left = 0.0
	animated_sprite_2d.play(attack_animation)
	animated_sprite_2d.set_frame_and_progress(0, 0.0)
	attack_windup = get_time_to_frame(attack_animation, attack_strike_frames.min()) + attack_hold_time

	# Подсветка зоны удара: заполняется как раз к первому кадру урона
	zone = DANGER_ZONE.new()
	zone.rect = get_shape_rect(attack_shape, face)
	add_child(zone)


func process_attack(delta: float):
	stop_moving()
	if held and hold_left > 0.0:
		hold_left -= delta
		if hold_left <= 0.0:
			animated_sprite_2d.play()   # отпускаем заряженный удар
	if is_instance_valid(zone):
		zone.progress = state_time / maxf(attack_windup, 0.001)


# Хитбокс удара включается только на кадрах удара
func on_frame_changed():
	if is_dead or state != State.ATTACK:
		return
	var frame := animated_sprite_2d.frame
	# Пауза в заряженной позе — замах, чтобы игрок успел уйти из зоны
	if !held and frame == attack_hold_frame and attack_hold_time > 0.0:
		held = true
		hold_left = attack_hold_time
		animated_sprite_2d.pause()
	if attack_strike_frames.has(frame):
		if active_hit != attack_hit:
			set_active_hit(attack_hit)
			if is_instance_valid(zone):
				zone.strike()
			zone = null
	elif active_hit != Hit.CONTACT:
		set_active_hit(Hit.CONTACT)


func on_animation_finished():
	if is_dead:
		return
	match state:
		State.ATTACK:
			finish_attack()
		State.HURT:
			set_state(State.CHASE)


func finish_attack():
	set_active_hit(Hit.CONTACT)
	cancel_zone()
	attack_cooldown_left = attack_cooldown
	recover(recover_time)


# Маг стоит на месте duration секунд
func recover(duration: float):
	set_state(State.RECOVER)
	recover_duration = duration
	animated_sprite_2d.play("Idle")


# Сколько секунд анимация идёт от начала до кадра target_frame (с учётом длительностей кадров)
func get_time_to_frame(animation_name: StringName, target_frame: int) -> float:
	var frames := animated_sprite_2d.sprite_frames
	var total := 0.0
	for i in mini(target_frame, frames.get_frame_count(animation_name)):
		total += frames.get_frame_duration(animation_name, i)
	var fps := frames.get_animation_speed(animation_name) * absf(animated_sprite_2d.speed_scale)
	return total / maxf(fps, 0.001)


# Одновременно включён только один хитбокс (см. Hit)
func set_active_hit(hit: Hit):
	active_hit = hit
	contact_shape.set_deferred("disabled", hit != Hit.CONTACT)
	spirit_shape.set_deferred("disabled", hit != Hit.SPIRIT)
	sweep_shape.set_deferred("disabled", hit != Hit.SWEEP)
	slam_shape.set_deferred("disabled", hit != Hit.SLAM)


func cancel_zone():
	if is_instance_valid(zone):
		zone.cancel()
	zone = null


# ---------------------------------------------------------------- прыжок

# Маг приседает, отметка приземления следует за игроком. false — приземлиться некуда
func start_leap_windup() -> bool:
	var target := get_leap_target()
	if !target.is_finite():
		leap_cooldown_left = 1.0   # попробуем чуть позже
		return false
	set_state(State.LEAP_WINDUP)
	leap_to = target
	face_towards(leap_to.x - global_position.x)
	animated_sprite_2d.play("Jump")
	animated_sprite_2d.pause()   # первый кадр прыжка — присед
	animated_sprite_2d.set_frame_and_progress(0, 0.0)
	zone = spawn_slam_zone(leap_to)
	return true


func process_leap_windup():
	stop_moving()
	# Перед прыжком маг сжимается
	var k := clampf(state_time / leap_windup, 0.0, 1.0)
	animated_sprite_2d.scale.y = sprite_scale.y * lerpf(1.0, 0.85, k)
	var target := get_leap_target()
	if target.is_finite():
		leap_to = target
		if is_instance_valid(zone):
			zone.global_position = leap_to + slam_shape.position
	face_towards(leap_to.x - global_position.x)
	if state_time >= leap_windup:
		start_leap()


# Отрыв от земли: отметка больше не двигается
func start_leap():
	set_state(State.LEAP)
	animated_sprite_2d.scale.y = sprite_scale.y
	leap_from = global_position
	movement_component.current_velocity = Vector2.ZERO
	set_airborne(true)
	animated_sprite_2d.play("Jump")


func process_leap():
	var k := clampf(state_time / leap_air_time, 0.0, 1.0)
	global_position = leap_from.lerp(leap_to, k)
	set_air_height(4.0 * leap_height * k * (1.0 - k))   # парабола
	if k >= 0.5 and animated_sprite_2d.animation != &"Fall":
		animated_sprite_2d.play("Fall")
	if is_instance_valid(zone):
		zone.progress = k
	if k >= 1.0:
		land()
		leap_cooldown_left = leap_cooldown
		recover(recover_time + 0.25)


# Куда прыгать: туда, где игрок окажется к приземлению (с упреждением),
# не дальше leap_max_distance и только на свободное место. Vector2.INF — некуда
func get_leap_target() -> Vector2:
	var player := movement_component.get_player() as Node2D
	if player == null:
		return Vector2.INF
	var target := player.global_position
	if player is CharacterBody2D:
		target += (player as CharacterBody2D).velocity * leap_air_time * leap_lead
	var offset := target - global_position
	if offset.length() > leap_max_distance:
		target = global_position + offset.limit_length(leap_max_distance)
	return find_free_spot(target)


# Ближайшее к point место, где маг помещается на полу (Vector2.INF — не нашлось)
func find_free_spot(point: Vector2) -> Vector2:
	if fits(point):
		return point
	for radius in [10.0, 20.0, 32.0]:
		for i in 8:
			var candidate: Vector2 = point + Vector2.RIGHT.rotated(TAU * i / 8.0) * radius
			if fits(candidate):
				return candidate
	return Vector2.INF


# Приземление после прыжка или появления: удар по кругу, вспышка отметки, тряска
func land():
	set_air_height(0.0)
	set_airborne(false)
	set_active_hit(Hit.SLAM)
	if is_instance_valid(zone):
		zone.strike()
	zone = null
	shake_camera(slam_shake)


# Круглая отметка удара на полу. Живёт рядом с магом в BackLayer:
# маг во время прыжка движется, а отметка — нет
func spawn_slam_zone(at: Vector2) -> DANGER_ZONE:
	var new_zone := DANGER_ZONE.new()
	new_zone.radius = (slam_shape.shape as CircleShape2D).radius
	get_parent().add_child(new_zone)
	new_zone.global_position = at + slam_shape.position
	return new_zone


# В воздухе маг неуязвим и никого не задевает: тело пропадает со слоя монстров
# (мечи и шары пролетают сквозь), хитбоксы выключены
func set_airborne(enabled: bool):
	collision_layer = 0 if enabled else base_collision_layer
	hurt_box.set_deferred("monitoring", !enabled)
	set_active_hit(Hit.NONE if enabled else Hit.CONTACT)


func set_air_height(height: float):
	air_height = maxf(height, 0.0)
	animated_sprite_2d.position.y = -air_height
	queue_redraw()   # тень


# Тень под магом, пока он в воздухе: по ней видно, куда он опустится
func _draw():
	if air_height <= 0.5:
		return
	var k := clampf(1.0 - air_height / maxf(entrance_height, 1.0), 0.3, 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 18.0 * k, Color(0.0, 0.0, 0.0, 0.4 * k))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# Короткая тряска камеры через offset (само следование камеры за игроком не трогаем)
func shake_camera(strength: float, duration := 0.3):
	var camera := get_viewport().get_camera_2d()
	if strength <= 0.0 or camera == null:
		return
	# Твин привязан к камере: тряска доиграет и вернёт камеру на место, даже если маг погибнет
	var tween := camera.create_tween()
	var steps := 6
	for i in steps:
		var power := strength * (1.0 - float(i) / steps)
		var shift := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * power
		tween.tween_property(camera, "offset", shift, duration / (steps + 1))
	tween.tween_property(camera, "offset", Vector2.ZERO, duration / (steps + 1))


# ---------------------------------------------------------------- урон и оглушение

func on_health_changed():
	var damage := last_health - health_component.current_health
	last_health = health_component.current_health
	if is_instance_valid(health_bar):
		health_bar.set_health(health_component.get_health_value())
	if damage <= 0.0 or health_component.current_health <= 0.0:
		return
	# Оглушается только между атаками: замах и прыжок урон не прерывает
	stagger_damage += damage
	if stagger_cooldown_left <= 0.0 and (state == State.CHASE or state == State.RECOVER) \
			and stagger_damage >= health_component.max_health * stagger_damage_ratio:
		start_hurt()


# Оглушение: маг вздрагивает (TakeHit) и отшатывается от игрока
func start_hurt():
	set_state(State.HURT)
	stagger_damage = 0.0
	stagger_cooldown_left = stagger_cooldown
	set_active_hit(Hit.CONTACT)
	animated_sprite_2d.play("TakeHit")
	animated_sprite_2d.set_frame_and_progress(0, 0.0)
	var player := movement_component.get_player() as Node2D
	if player != null:
		var away := (global_position - player.global_position).normalized()
		movement_component.current_velocity = away * stagger_knockback
		face_towards(-away.x)


# ---------------------------------------------------------------- смерть

func on_died():
	if is_dead:
		return
	is_dead = true
	Global.boss_fight_ended.emit(self)
	cancel_zone()
	set_active_hit(Hit.NONE)
	if is_instance_valid(health_bar):
		health_bar.close()
	spawn_corpse(get_parent())
	drop_experience()
	queue_free()


# Тело падает анимацией Death, лежит и растворяется. Это отдельный спрайт:
# сам маг удаляется сразу и больше никого не бьёт
func spawn_corpse(layer: Node):
	var corpse := AnimatedSprite2D.new()
	corpse.sprite_frames = animated_sprite_2d.sprite_frames
	corpse.offset = animated_sprite_2d.offset
	corpse.scale = Vector2(sprite_scale.x * face, sprite_scale.y)
	if animated_sprite_2d.material is ShaderMaterial:
		var mat := animated_sprite_2d.material.duplicate() as ShaderMaterial
		mat.set_shader_parameter("percent", 0.0)   # без белой вспышки от последнего удара
		corpse.material = mat
	layer.add_child(corpse)
	corpse.global_position = global_position
	corpse.play("Death")

	# Звук — на теле, чтобы не оборвался вместе с магом
	if death_sound != null:
		var sound := AudioStreamPlayer2D.new()
		sound.stream = death_sound
		sound.bus = &"SFX"
		sound.volume_db = -3.0
		sound.max_distance = 600.0
		corpse.add_child(sound)
		sound.play()

	# Длительность падения считаем сами, чтобы растворение не зависело от сигналов анимации
	var frames := corpse.sprite_frames
	var fall_time := frames.get_frame_count("Death") / maxf(frames.get_animation_speed("Death"), 0.001)
	var tween := corpse.create_tween()
	tween.tween_interval(fall_time + corpse_linger)
	tween.tween_property(corpse, "modulate:a", 0.0, corpse_fade)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(corpse.queue_free)


# Награда — россыпь бутылок опыта вокруг тела
func drop_experience():
	if exp_bottle_scene == null:
		return
	var back_layer = get_tree().get_first_node_in_group("BackLayer")
	var parent: Node = back_layer.get_parent() if back_layer != null else get_parent()
	for i in exp_reward:
		var bottle := exp_bottle_scene.instantiate() as Node2D
		parent.add_child(bottle)
		var offset := Vector2.RIGHT.rotated(randf() * TAU) * randf_range(8.0, 36.0)
		bottle.global_position = global_position + offset
		# Бутылки разлетаются из мага: двигаем только картинку, чтобы не мешать подбору
		var sprite := bottle.get_node_or_null("Sprite2D") as Node2D
		if sprite != null:
			sprite.position = -offset + Vector2(0, -24)
			sprite.create_tween().tween_property(sprite, "position", Vector2.ZERO, 0.4)\
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# Если мага убрали не через смерть (например, перезапуск уровня) — убираем и его интерфейс
func _exit_tree():
	if is_dead:
		return
	if is_instance_valid(health_bar):
		health_bar.queue_free()
	if is_instance_valid(zone):
		zone.queue_free()
