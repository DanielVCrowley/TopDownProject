extends Node2D
class_name DangerZone
# Подсветка опасной зоны перед ударом босса: прямоугольник перед ним или круг на месте приземления.
# Пока идёт замах, зона заполняется (progress 0 → 1); в момент удара вспыхивает и гаснет.
# Зона повторяет форму хитбокса удара: кого задевает красная область — тот получит урон.
# z_index -1: поверх пола и лежащего на нём декора, но под всеми персонажами.

const BACK_ALPHA := 0.14     # вся зона
const CHARGE_ALPHA := 0.26   # уже заполненная часть
const EDGE_ALPHA := 0.85     # контур
const FLASH_TIME := 0.3      # вспышка и затухание после удара

var color := Color(0.95, 0.15, 0.3)
var rect := Rect2()          # прямоугольная зона, в локальных координатах
var radius := 0.0            # круглая зона с центром в (0, 0); 0 — зона прямоугольная

var progress := 0.0:
	set(value):
		progress = clampf(value, 0.0, 1.0)
		queue_redraw()
var flash := 0.0:            # белая вспышка в момент удара: 1 — ярко, 0 — нет
	set(value):
		flash = value
		queue_redraw()
var ring := -1.0:            # расходящееся кольцо удара у круглой зоны: 0..1, -1 — нет
	set(value):
		ring = value
		queue_redraw()


func _ready():
	z_index = -1


func _draw():
	if radius > 0.0:
		_draw_circle_zone()
	else:
		_draw_rect_zone()


func _draw_rect_zone():
	draw_rect(rect, Color(color, BACK_ALPHA))
	if progress > 0.0:
		# Заполняется от мага вперёд (мага зеркалит scale.x родителя или самой зоны)
		var charged := Rect2(rect.position, Vector2(rect.size.x * progress, rect.size.y))
		draw_rect(charged, Color(color, CHARGE_ALPHA))
	if flash > 0.0:
		draw_rect(rect, Color(1.0, 0.92, 0.95, 0.5 * flash))
	draw_rect(rect, Color(color, EDGE_ALPHA), false, 1.0)


func _draw_circle_zone():
	draw_circle(Vector2.ZERO, radius, Color(color, BACK_ALPHA))
	if progress > 0.0:
		# Заполняется от центра к краю
		draw_circle(Vector2.ZERO, radius * progress, Color(color, CHARGE_ALPHA))
	if flash > 0.0:
		draw_circle(Vector2.ZERO, radius, Color(1.0, 0.92, 0.95, 0.5 * flash))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(color, EDGE_ALPHA), 1.0)
	if ring >= 0.0:
		draw_arc(Vector2.ZERO, radius * lerpf(0.5, 1.25, ring), 0.0, TAU, 48,
			Color(1.0, 0.85, 0.95, 1.0 - ring), 2.0)


# Удар: зона вспыхивает и гаснет, у круглой расходится ударная волна
func strike():
	progress = 1.0
	flash = 1.0
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "flash", 0.0, FLASH_TIME)
	tween.tween_property(self, "modulate:a", 0.0, FLASH_TIME).set_ease(Tween.EASE_IN)
	if radius > 0.0:
		tween.tween_property(self, "ring", 1.0, FLASH_TIME).from(0.0)
	tween.chain().tween_callback(queue_free)


# Удара не будет (маг погиб) — зона просто тает
func cancel():
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.15)
	tween.tween_callback(queue_free)
