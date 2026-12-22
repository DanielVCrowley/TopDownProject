extends Node2D

@onready var collision_shape_2d = $Area2D/CollisionShape2D


# Сколько опыта даёт бутылка. Обычно 1; компонент выпадения может выставить больше
@export var potion_expirience := 1.0

const TURN_PART := 0.3   # к этой доле пути бутылка уже развёрнута к игроку

func tween_exp_bottle(percent: float, start_position: Vector2, start_rotation: float):
	var player = get_tree().get_first_node_in_group("Player") as Node2D
	if player == null:
		return

	global_position = start_position.lerp(player.global_position, percent)

	# Спрайт нарисован горлышком вверх, а угол направления отсчитывается от оси X,
	# поэтому прибавляем четверть оборота: бутылка летит к игроку горлышком вперёд.
	# Поворот зависит от пройденного пути, а не от кадров — одинаков при любом FPS
	var direction = player.global_position - start_position
	var target_rotation = direction.angle() + PI / 2.0
	rotation = lerp_angle(start_rotation, target_rotation, minf(percent / TURN_PART, 1.0))



func disable_collision():
	collision_shape_2d.disabled = true


func exp_collected():
	Global.expirience_collected.emit(potion_expirience)
	queue_free()
	


func _on_area_2d_area_entered(area):
	Callable(disable_collision).call_deferred()
	var rng = randi_range(20,40)
	var player = get_tree().get_first_node_in_group("Player") as Node2D
	if player == null:
		return
	var away_point = global_position + (global_position - player.global_position).normalized() * rng
	var tween_out = create_tween()
	tween_out.tween_property(self, "global_position", away_point, 0.4)\
	.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BOUNCE)
	await tween_out.finished
	var tween = create_tween()
	tween.tween_method(tween_exp_bottle.bind(global_position, rotation), 0.0, 1.0, 0.3)\
	.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tween.tween_callback(exp_collected)
