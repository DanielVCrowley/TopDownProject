extends Node2D
class_name AxeAbillity

@onready var hit_box_component = $HitBoxComponent

const ROTATIONS_PER_SECOND := 2.0 / 3.0

var max_axe_radius := 100.0
var min_radius := 30.0
var duration := 3.0
var start_angle := 0.0
var total_rotations := 2.0
var base_direction := Vector2.RIGHT

func _ready():
	base_direction = Vector2.RIGHT.rotated(start_angle)
	total_rotations = duration * ROTATIONS_PER_SECOND

	# Сразу ставим топор на стартовую позицию, чтобы не было кадра в центре
	rotation_anim(0.0)

	var tween = create_tween()
	tween.tween_method(rotation_anim, 0.0, total_rotations, duration)
	tween.tween_callback(queue_free)


func rotation_anim(rotations: float):
	var percent = rotations / total_rotations
	var radius = lerp(min_radius, max_axe_radius, percent)
	var direction = base_direction.rotated(rotations * TAU)

	var player = get_tree().get_first_node_in_group("Player") as Node2D
	if player == null:
		return

	global_position = player.global_position + direction * radius
