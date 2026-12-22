extends Node2D
class_name FireballAbillity
# Огненный шар в полёте и его взрыв. Спрайт полёта нарисован шаром вниз, пламенем вверх,
# поэтому «вперёд» у него — низ кадра. Спрайт стоит в центре шара (на 10 px выше точки
# узла, как и хитбоксы) и поворачивается вокруг него по направлению полёта.
# Взрыв не поворачивается: он круглый

signal explode(position:Vector2)

@export var speed := 150.0
@export var min_pierce := 2                 # сквозь сколько врагов шар пролетает перед взрывом...
@export var max_pierce := 3                 # ...случайно от min до max
@export var pierce_damage_ratio := 0.5      # урон врагу, сквозь которого пролетел, от урона взрыва
@export var max_flight_time := 3.0          # если цели кончились — взрыв через это время

@onready var hit_box_component = $HitBoxComponent
@onready var animated_sprite_2d = $AnimatedSprite2D
@onready var collision_shape_2d = $HitBoxComponent/CollisionShape2D

var direction = Vector2.ZERO
var explosion_scale := 1.0   # размер взрыва (задаёт контроллер по уровню шара), полёт — обычного размера
var is_dead = false
var pierce_left := 0
var flight_time := 0.0
var pierced: Array[Node2D] = []   # кого уже прошили — второй раз не считаем


func _ready():
	collision_shape_2d.disabled = true
	pierce_left = randi_range(min_pierce, max_pierce)


func set_direction(dir: Vector2):
	direction = dir
	if dir != Vector2.ZERO:
		animated_sprite_2d.rotation = dir.angle() - Vector2.DOWN.angle()


func _process(delta):
	if is_dead:
		return
	if direction == Vector2.ZERO:
		return
	global_position += direction * speed * delta
	flight_time += delta
	if flight_time >= max_flight_time:
		explode_now()


func _on_hurt_box_component_body_entered(body):
	if is_dead or !body.is_in_group("enemy") or body in pierced:
		return
	if pierce_left > 0:
		# Пролетаем насквозь, слегка обжигая врага
		pierce_left -= 1
		pierced.append(body)
		var hurt_box = body.get_node_or_null("HurtBoxComponent") as HurtBoxComponent
		if hurt_box != null:
			hurt_box.take_hit(hit_box_component.damage * pierce_damage_ratio, hit_box_component.source)
		return
	explode_now()


func explode_now():
	if is_dead:
		return
	is_dead = true
	speed = 0
	scale = Vector2.ONE * explosion_scale
	explode.emit(global_position)
	animated_sprite_2d.rotation = 0.0
	animated_sprite_2d.offset = Vector2.ZERO   # центр взрыва — там, где летел шар
	animated_sprite_2d.play("explosion")
	collision_shape_2d.set_deferred("disabled", false)
	await animated_sprite_2d.animation_finished
	collision_shape_2d.set_deferred("disabled", true)
	queue_free()
