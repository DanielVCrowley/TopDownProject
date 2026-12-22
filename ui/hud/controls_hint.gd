extends CanvasLayer
# Подсказка управления в начале забега, внизу по центру.
# Появляется, когда уровень проявился. Строка тускнеет, как только игрок попробовал
# это действие. Вся подсказка плавно исчезает, когда испробовано всё
# или прошло show_time секунд, — смотря что раньше, и сразу, если игрок погиб.
# Плашка лёгкая и полупрозрачная: это подсказка поверх боя, а не окно

const HINTS := [
	{"keys": "WASD", "text": "Move", "actions": ["move_up", "move_down", "move_left", "move_right"]},
	{"keys": "LMB", "text": "Throw sword", "actions": ["left_click"]},
	{"keys": "Shift", "text": "Sprint", "actions": ["sprint"]},
	{"keys": "Space", "text": "Dash", "actions": ["dash"]},
]
const KEY_COLOR := Color("ffd84a")
const USED_ALPHA := 0.35
const BOTTOM_MARGIN := 18.0   # над полоской опыта
const BACK_COLOR := Color(0.06, 0.04, 0.03, 0.7)
const BORDER_COLOR := Color(0.4, 0.27, 0.11, 0.8)

@export var appear_delay := 0.6   # уровень проявляется за 0.5 с — подсказка следом
@export var show_time := 8.0      # дольше подсказка не висит, даже если не всё испробовано
@export var fade_time := 0.6

var panel: PanelContainer
var rows := []          # {"actions": [...], "items": [Label, Label], "used": bool}
var time_left := 0.0
var is_leaving := false
var appear_tween: Tween


func _ready():
	build()
	panel.modulate.a = 0.0
	time_left = show_time
	appear_tween = create_tween()
	appear_tween.tween_interval(appear_delay)
	appear_tween.tween_property(panel, "modulate:a", 1.0, 0.4)


func build():
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_bottom = -BOTTOM_MARGIN
	var style := StyleBoxFlat.new()
	style.bg_color = BACK_COLOR
	style.border_color = BORDER_COLOR
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	panel.add_theme_stylebox_override("panel", style)
	root.add_child(panel)

	# Две пары в строке: «WASD Move   LMB Throw sword»
	var grid := GridContainer.new()
	grid.columns = 4
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 0)
	panel.add_child(grid)

	for i in HINTS.size():
		var hint: Dictionary = HINTS[i]
		var key_label := Label.new()
		key_label.text = hint["keys"]
		key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		key_label.add_theme_color_override("font_color", KEY_COLOR)
		grid.add_child(key_label)
		var text_label := Label.new()
		text_label.text = hint["text"] + ("  " if i % 2 == 0 else "")   # зазор между парами
		grid.add_child(text_label)
		rows.append({"actions": hint["actions"], "items": [key_label, text_label], "used": false})


func _process(delta):
	if is_leaving:
		return
	time_left -= delta
	# Игрок погиб (его уже нет в группе) — подсказка больше ни к чему
	if time_left <= 0.0 or get_tree().get_first_node_in_group("Player") == null:
		leave()


func _input(event):
	if is_leaving:
		return
	for row in rows:
		if row["used"]:
			continue
		for action in row["actions"]:
			if event.is_action_pressed(action):
				mark_used(row)
				break


# Испробованное действие тускнеет; когда испробовано всё — подсказка уходит
func mark_used(row: Dictionary):
	row["used"] = true
	for item in row["items"]:
		create_tween().tween_property(item, "modulate:a", USED_ALPHA, 0.25)
	if rows.all(func(r): return r["used"]):
		time_left = minf(time_left, 0.8)   # пусть последнее действие успеет потускнеть


func leave():
	is_leaving = true
	if appear_tween != null and appear_tween.is_valid():
		appear_tween.kill()
	# В реальном времени: в замедлении смерти подсказка иначе не успела бы погаснуть до Game Over
	var tween := create_tween().set_ignore_time_scale()
	tween.tween_property(panel, "modulate:a", 0.0, fade_time)
	tween.tween_callback(queue_free)
