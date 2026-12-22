extends Node2D
class_name SwordProjectile
# Брошенный меч: появляется рядом с персонажем со стороны курсора и раскручивается,
# затем летит на max_distance в сторону, куда указывала мышь в момент нажатия.
# Пробивает одну цель (поражает max_targets врагов, каждого один раз), об стену — останавливается.

enum State { WINDUP, FLY, FADE }

@onready var hit_box_component: HitBoxComponent = $HitBoxComponent
@onready var hit_shape: CollisionShape2D = $HitBoxComponent/CollisionShape2D
@onready var sprite: Sprite2D = $Sprite2D

@export var windup_time := 0.22     # появление перед броском (меч делает оборот)
@export var spin_turns := 1.0       # сколько оборотов делает меч при появлении
@export var orbit_radius := 44.0    # на каком расстоянии от персонажа появляется меч
@export var min_aim_distance := 80.0   # точка сходимости мечей не ближе этого к персонажу
@export var body_center := Vector2(0, -14)   # центр персонажа относительно его ног
@export var speed := 520.0          # скорость полёта, px/с
@export var max_distance := 200.0   # дальность полёта, px
@export var max_targets := 2        # пробивает одну цель: поражает двух врагов
@export var fade_time := 0.15       # исчезновение в конце пути
@export var ghost_interval := 0.02  # след из послеобразов
@export var ghost_lifetime := 0.15

var state = State.WINDUP
var player: Node2D
var target := Vector2.ZERO
var direction := Vector2.RIGHT
var state_time := 0.0
var ghost_time_left := 0.0
var aim_direction := Vector2.RIGHT   # направление полёта этого меча
var spawn_direction := Vector2.RIGHT # с какой стороны персонажа появляется меч
var aim_point := Vector2.ZERO        # точка, в которую летит меч (место клика + зазор)
var damage := 0.0
var hit_bodies: Array[Node] = []
var throw_state: Dictionary = {}   # общее для всех мечей одного броска (звук — один раз)


# gap_offset — боковой сдвиг точки прицела (px), чтобы мечи сходились к клику не вплотную,
# spawn_angle — с какой стороны персонажа появляется меч (0 — спереди, PI/2 — справа,
# -PI/2 — слева, PI — сзади), targets — сколько врагов поражает меч, size — множитель
# размера, distance — дальность полёта (0 — max_distance), extra_windup — задержка вылета
func launch(owner_player: Node2D, target_point: Vector2, damage_amount: float,
		gap_offset := 0.0, targets := 2, size := 1.0, extra_windup := 0.0,
		spawn_angle := 0.0, distance := 0.0, shared_throw_state: Dictionary = {}):
	throw_state = shared_throw_state
	player = owner_player
	if distance > 0.0:
		max_distance = distance
	max_targets = targets
	windup_time += extra_windup
	scale = Vector2.ONE * size
	damage = damage_amount
	hit_box_component.damage = damage_amount
	# Хитбоксы врагов меч не трогают (слой 0) — урон наносит сам меч, чтобы точно
	# считать поражённые цели и бить каждого врага ровно один раз
	hit_box_component.collision_layer = 0
	hit_box_component.collision_mask = 4   # тела врагов
	hit_box_component.body_entered.connect(_on_body_entered)
	var center := _player_center()
	var to_cursor := (target_point - center).normalized()
	if to_cursor == Vector2.ZERO:
		to_cursor = Vector2.RIGHT
	# Все мечи летят в точку клика; слишком близкий клик отодвигаем, иначе боковые
	# мечи полетели бы почти поперёк
	var click_distance := maxf(center.distance_to(target_point), min_aim_distance)
	aim_point = center + to_cursor * click_distance + to_cursor.orthogonal() * -gap_offset
	spawn_direction = to_cursor.rotated(spawn_angle)
	global_position = _hold_position()
	aim_direction = (aim_point - global_position).normalized()
	direction = aim_direction
	hit_shape.disabled = true

	# Появление: меч вырастает рядом с персонажем и раскручивается,
	# останавливаясь остриём к цели
	var aim_angle := aim_direction.angle()
	rotation = aim_angle - TAU * spin_turns
	sprite.scale = Vector2.ZERO
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "rotation", aim_angle, windup_time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(sprite, "scale", Vector2.ONE * 1.15, windup_time * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.chain().tween_property(sprite, "scale", Vector2.ONE, 0.05)


func _process(delta: float):
	state_time += delta
	match state:
		State.WINDUP:
			# Пока раскручивается, меч держится рядом с персонажем
			if is_instance_valid(player):
				global_position = _hold_position()
			if state_time >= windup_time:
				_start_flight()
		State.FLY:
			_fly(delta)


func _start_flight():
	state = State.FLY
	state_time = 0.0
	# Пока меч раскручивался, персонаж мог сдвинуться — целимся в точку заново
	aim_direction = (aim_point - global_position).normalized()
	if aim_direction == Vector2.ZERO:
		aim_direction = spawn_direction
	direction = aim_direction
	rotation = direction.angle()
	sprite.scale = Vector2.ONE
	# Луч от центра персонажа: меч, появившийся у самой стены, не пролетит сквозь неё
	target = _clip_by_walls(_player_center(), global_position + direction * max_distance)
	hit_shape.disabled = false


func _fly(delta: float):
	var to_target := target - global_position
	var step := speed * delta
	if to_target.length() <= step or to_target.dot(direction) <= 0.0:
		global_position = target
		_start_fade()
		return
	global_position += direction * step

	ghost_time_left -= delta
	if ghost_time_left <= 0.0:
		ghost_time_left = ghost_interval
		_spawn_ghost()


func _on_body_entered(body: Node2D):
	if state != State.FLY or not body.is_in_group("enemy") or hit_bodies.has(body):
		return
	var health = body.get("health_component")
	if health == null:
		return
	hit_bodies.append(body)
	# Монстр, убитый мечом, умирает без своего звука: на весь бросок — один звук попадания
	DeathComp._last_death_sound_msec = Time.get_ticks_msec()
	health.damage_get(damage, &"sword")
	_play_hit_sound(body.global_position)
	if hit_bodies.size() >= max_targets:
		_start_fade()


# Звук попадания: глухой короткий удар вместо звонкого лязга металла.
# Отдельный проигрыватель, чтобы звук не обрывался, когда меч исчезает.
# Одновременные попадания нескольких мечей звучат один раз
const HIT_SOUND := preload("res://common/audio/sword_sfx.wav")
const HIT_SOUND_COOLDOWN_MSEC := 90
static var _last_hit_sound_msec := 0
@export var hit_sound_pitch := 0.88      # чуть ниже оригинала
@export var hit_sound_pitch_spread := 0.06
@export var hit_sound_volume_db := -3.0

func _play_hit_sound(at: Vector2):
	var now := Time.get_ticks_msec()
	# Один звук на весь бросок — при первом задетом монстре
	if throw_state.get("sound_played", false):
		return
	throw_state["sound_played"] = true
	if now - _last_hit_sound_msec < HIT_SOUND_COOLDOWN_MSEC:
		return
	_last_hit_sound_msec = now
	# Если этот удар убил монстра, звук смерти сразу следом не играет
	DeathComp._last_death_sound_msec = now
	var sound := AudioStreamPlayer2D.new()
	sound.stream = HIT_SOUND
	sound.bus = &"SFX"
	sound.max_distance = 300.0
	sound.volume_db = hit_sound_volume_db
	sound.pitch_scale = hit_sound_pitch + randf_range(-hit_sound_pitch_spread, hit_sound_pitch_spread)
	get_parent().add_child(sound)
	sound.global_position = at
	sound.finished.connect(sound.queue_free)
	sound.play()


func _start_fade():
	if state == State.FADE:
		return
	state = State.FADE
	hit_shape.set_deferred("disabled", true)
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, fade_time)
	tween.tween_callback(queue_free)


# Меч не пролетает сквозь стены и твёрдые объекты (слой 1)
func _clip_by_walls(from: Vector2, to: Vector2) -> Vector2:
	var query := PhysicsRayQueryParameters2D.create(from, to, 1)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return to
	return hit["position"] - direction * 6.0


func _spawn_ghost():
	var ghost := Sprite2D.new()
	ghost.texture = sprite.texture
	ghost.modulate = Color(0.8, 0.9, 1.0, 0.5)
	get_parent().add_child(ghost)
	ghost.global_transform = sprite.global_transform
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, ghost_lifetime)
	tween.tween_callback(ghost.queue_free)


func _player_center() -> Vector2:
	return player.global_position + body_center if is_instance_valid(player) else global_position


# Точка на окружности вокруг персонажа со своей стороны (спереди, справа, слева, сзади)
func _hold_position() -> Vector2:
	return _player_center() + spawn_direction * orbit_radius
