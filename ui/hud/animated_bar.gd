extends ProgressBar
class_name AnimatedBar
# Полоска с анимацией (здоровье игрока). Значение задаётся через animate_to():
#   рост — заливка плавно доезжает до нового значения;
#   потеря — заливка сразу уменьшается, а на месте потерянного остаётся светлый «след»,
#            который догоняет её с задержкой; сама полоска вздрагивает и вспыхивает;
#   малый запас (ниже low_threshold) — полоска пульсирует, привлекая внимание.

@export var trail_color := Color(1.0, 0.9, 0.7)
@export var trail_delay := 0.3       # след стоит на месте, пока сыплются удары, сек
@export var trail_time := 0.35       # за сколько след догоняет заливку
@export var change_time := 0.15      # плавность самой заливки
@export var low_threshold := 0.3     # ниже этой доли полоска пульсирует (0 — никогда)
@export var shake_strength := 1.5    # дрожь при потере, px

var trail := 0.0:
	set(new_trail):
		trail = new_trail
		queue_redraw()
var value_tween: Tween
var trail_tween: Tween
var pulse_time := 0.0


func _ready():
	trail = value


func animate_to(target: float):
	target = clampf(target, min_value, max_value)
	var lost := target < value - 0.0001
	if value_tween != null and value_tween.is_valid():
		value_tween.kill()
	value_tween = create_tween()
	value_tween.tween_property(self, "value", target, change_time).set_ease(Tween.EASE_OUT)
	if lost:
		trail = maxf(trail, value)
		if trail_tween != null and trail_tween.is_valid():
			trail_tween.kill()
		trail_tween = create_tween()
		trail_tween.tween_interval(trail_delay)
		trail_tween.tween_property(self, "trail", target, trail_time)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		UiFx.shake(self, shake_strength, 0.2)
		UiFx.flash(self, Color(1.7, 1.7, 1.7), 0.2)
	elif trail < target:
		trail = target


func _process(delta):
	if low_threshold <= 0.0:
		return
	var ratio := (value - min_value) / maxf(max_value - min_value, 0.0001)
	if ratio > 0.0 and ratio <= low_threshold:
		pulse_time += delta
		var k := 0.5 + 0.5 * sin(pulse_time * TAU * 2.0)   # два раза в секунду
		modulate = Color.WHITE.lerp(Color(1.8, 1.45, 1.45), k)
	elif pulse_time != 0.0:
		pulse_time = 0.0
		modulate = Color.WHITE


# След рисуется справа от заливки: там виден только фон, поэтому порядок рисования не важен
func _draw():
	if trail <= value:
		return
	var span := max_value - min_value
	if span <= 0.0:
		return
	var inner := Rect2(Vector2.ZERO, size).grow(-1.0)   # внутри рамки
	var x0 := inner.position.x + inner.size.x * (value - min_value) / span
	var x1 := inner.position.x + inner.size.x * (trail - min_value) / span
	draw_rect(Rect2(x0, inner.position.y, x1 - x0, inner.size.y), trail_color)
