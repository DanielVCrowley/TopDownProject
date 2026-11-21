extends Camera2D
# Плавное следование за игроком.
# Экран растягивается в режиме canvas_items, поэтому камера и спрайты двигаются
# с точностью до экранного пикселя, а не шагами по пикселю арта — без рывков.

@export var follow_speed := 14.0   # больше — камера догоняет быстрее
@export var max_lag := 24.0        # камера не отстаёт от игрока дальше этого (px)

@onready var player = %Player as Node2D


func _ready():
	position_smoothing_enabled = false
	process_priority = 100   # после движения игрока в этом же кадре
	if is_instance_valid(player):
		global_position = player.global_position


func _process(delta):
	if not is_instance_valid(player):
		return
	var target: Vector2 = player.global_position
	global_position = global_position.lerp(target, 1.0 - exp(-follow_speed * delta))
	# На рывке или спринте камера не теряет игрока
	var lag := global_position - target
	if lag.length() > max_lag:
		global_position = target + lag.limit_length(max_lag)
