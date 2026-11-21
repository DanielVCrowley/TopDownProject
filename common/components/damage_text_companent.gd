extends Node2D
# Всплывающая цифра урона. Анимация «damage_text» (AnimationPlayer): цифра выскакивает,
# поднимается и исчезает. Поверх неё:
#   небольшой разброс и снос в сторону — цифры от частых ударов не слипаются в столбик;
#   вид зависит от силы удара: слабые мельче, сильные крупнее, жёлтые и оранжевые;
#   урон по игроку — красный.

@onready var label = $Label
@onready var animation_player = $AnimationPlayer

const PLAYER_COLOR := Color("ff5a5a")
const BIG_HIT := 15.0             # урон, начиная с которого цифра жёлтая
const BIG_COLOR := Color("ffe14a")
const HUGE_HIT := 30.0            # оранжевая и ещё крупнее
const HUGE_COLOR := Color("ff9a3a")
const SPREAD := 6.0               # разброс по горизонтали при появлении, px
const DRIFT := 10.0               # снос в сторону за время полёта, px


func damage_text(damage, is_player := false):
	var format_text = "%0.1f"
	if damage == round(damage):
		format_text = "%0.0f"
	label.text = (format_text % damage)

	var size_k := 1.0
	if is_player:
		label.modulate = PLAYER_COLOR
		size_k = 1.1
	elif damage >= HUGE_HIT:
		label.modulate = HUGE_COLOR
		size_k = 1.35
	elif damage >= BIG_HIT:
		label.modulate = BIG_COLOR
		size_k = 1.15
	elif damage < 5.0:
		size_k = 0.85
	scale = Vector2.ONE * size_k

	var side := randf_range(-1.0, 1.0)
	position.x += side * SPREAD
	create_tween().tween_property(self, "position:x", position.x + side * DRIFT, 0.5)\
		.set_ease(Tween.EASE_OUT)
	animation_player.play("damage_text")
