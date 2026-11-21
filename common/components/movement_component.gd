extends Node

@export var max_speed: int = 50
@export var acceleration: float = 5

@export_group("Навигация монстров")
@export var repath_interval := 0.08   # как часто монстр пересчитывает направление, сек
@export var wall_push := 0.35         # отталкивание от стены при касании (доля max_speed)
@export var stuck_speed := 0.25       # быстрее этой доли max_speed — не застрял
@export var stuck_time_limit := 0.4   # столько секунд почти без движения — застрял
@export var unstick_duration := 0.35  # сколько длится боковой толчок

@export_group("Расталкивание монстров")
# Монстры не сталкиваются друг с другом физически (это самая дорогая часть физики в толпе),
# а мягко расходятся: каждый отходит от соседей ближе separation_radius
@export var separation_radius := 24.0
@export var separation_strength := 2.5   # сила расталкивания (доля max_speed)

@export_group("Движение по сетке карты")
# Монстры проверяют стены по сетке проходимых клеток карты, а не физикой:
# физический move_and_slide у толпы — самая дорогая часть кадра.
# Стены, кирпичная кладка и твёрдые декорации на сетке уже отмечены
@export var grid_movement := true

@export_group("За экраном")
# Монстр за экраном двигается не каждый кадр, а шагами раз в столько секунд,
# проходя за шаг всё накопленное расстояние. Физика за экраном считается реже,
# а столкновения остаются — монстры не слипаются. 0 — каждый кадр
@export var offscreen_step_interval := 0.05

const PLAYER_BODY_OFFSET := Vector2(0, -14)

var current_velocity = Vector2.ZERO

# Ссылки кэшируются: поиск по группам каждый кадр у десятков монстров заметно дорогой
var player_ref: Node2D
var map_ref: Node

var body_offset := Vector2.ZERO   # центр тела относительно ног (по форме коллизии)
var cached_direction := Vector2.ZERO
var repath_left := 0.0
var stuck_time := 0.0
var unstick_left := 0.0
var unstick_direction := Vector2.ZERO
var offscreen_accum := 0.0
var optimizer_ref: Node
var body_radius := 10.0           # радиус тела для проверки стен по сетке


func _ready():
	var shape = owner.get_node_or_null("CollisionShape2D") if owner != null else null
	if shape != null:
		body_offset = shape.position
		if shape.shape is CircleShape2D:
			body_radius = shape.shape.radius - 1.0
	# Разносим пересчёт направлений разных монстров по кадрам
	repath_left = randf() * repath_interval
	offscreen_accum = randf() * offscreen_step_interval   # шаги разных монстров — в разные кадры
	if owner != null:
		optimizer_ref = owner.get_node_or_null("OffscreenOptimizer")


func get_player() -> Node2D:
	if not is_instance_valid(player_ref):
		player_ref = get_tree().get_first_node_in_group("Player") as Node2D
	return player_ref


func get_map() -> Node:
	if not is_instance_valid(map_ref):
		map_ref = get_tree().get_first_node_in_group("MapGenerator")
	return map_ref


func move_to_player(mob: CharacterBody2D):
	move_in_direction(mob, get_direction())


# ---------------------------------------------------------------- расталкивание
# Общая для всех монстров сетка соседей, перестраивается раз в кадр первым, кто её спросит
const GRID_CELL := 24.0
static var _grid := {}
static var _grid_frame := -1


static func _rebuild_grid(tree: SceneTree):
	_grid.clear()
	for enemy in tree.get_nodes_in_group("enemy"):
		var body := enemy as CharacterBody2D
		# глаз в рывке пролетает сквозь толпу — его не учитываем
		if body == null or body.collision_layer == 0 or body.is_in_group("ignore_crowd"):
			continue
		var key := Vector2i(floori(body.global_position.x / GRID_CELL), floori(body.global_position.y / GRID_CELL))
		if _grid.has(key):
			_grid[key].append(body)
		else:
			_grid[key] = [body]


func get_separation(mob: Node2D) -> Vector2:
	if mob.is_in_group("ignore_crowd"):
		return Vector2.ZERO   # проходит сквозь других монстров
	var frame := Engine.get_process_frames()
	if _grid_frame != frame:
		_grid_frame = frame
		_rebuild_grid(get_tree())
	var pos := mob.global_position
	var cx := floori(pos.x / GRID_CELL)
	var cy := floori(pos.y / GRID_CELL)
	var push := Vector2.ZERO
	var r2 := separation_radius * separation_radius
	for gx in range(cx - 1, cx + 2):
		for gy in range(cy - 1, cy + 2):
			var bucket = _grid.get(Vector2i(gx, gy))
			if bucket == null:
				continue
			for other in bucket:
				if other == mob:
					continue
				var offset: Vector2 = pos - other.global_position
				var d2 := offset.length_squared()
				if d2 >= r2:
					continue
				if d2 < 0.01:
					# стоят точно в одной точке — расходимся в случайную сторону
					offset = Vector2.RIGHT.rotated(randf() * TAU)
					d2 = 1.0
				var d := sqrt(d2)
				push += offset / d * (1.0 - d / separation_radius)
	if push.length_squared() > 1.0:
		push = push.normalized()
	return push * max_speed * separation_strength


# Движение по уже посчитанному направлению — чтобы не считать его дважды за кадр
func move_in_direction(mob: CharacterBody2D, direction: Vector2):
	var frame_delta := get_process_delta_time()
	var delta := frame_delta
	if offscreen_step_interval > 0.0 and is_offscreen():
		offscreen_accum += frame_delta
		if offscreen_accum < offscreen_step_interval:
			return
		delta = offscreen_accum
		offscreen_accum = 0.0
	accelerate_to_direction(direction, delta)
	var moved := move_body(mob, current_velocity + get_separation(mob), delta)
	_check_stuck(mob, direction, delta, moved)


# Сдвигает монстра со скоростью velocity на время delta, не заходя в стены.
# Возвращает пройденное расстояние
func move_body(mob: CharacterBody2D, velocity: Vector2, delta: float) -> float:
	var start := mob.global_position
	var map := get_map()
	if grid_movement and map != null:
		_move_on_grid(mob, map, velocity * delta)
	else:
		# запасной путь — обычная физика (move_and_slide берёт длительность кадра сам)
		mob.velocity = velocity * delta / maxf(get_process_delta_time(), 0.0001)
		mob.move_and_slide()
	mob.velocity = current_velocity
	return mob.global_position.distance_to(start)


# Сначала пробуем весь шаг, упёрлись — скользим вдоль стены по одной из осей
func _move_on_grid(mob: Node2D, map: Node, motion: Vector2):
	var pos := mob.global_position
	if motion == Vector2.ZERO:
		return
	# Если монстр уже стоит в стене (появился неудачно), не держим его — путь выведет обратно
	if !_fits(map, pos):
		mob.global_position = pos + motion
		return
	if _fits(map, pos + motion):
		mob.global_position = pos + motion
		return
	var x_ok := absf(motion.x) > 0.001 and _fits(map, pos + Vector2(motion.x, 0))
	var y_ok := !x_ok and absf(motion.y) > 0.001 and _fits(map, pos + Vector2(0, motion.y))
	if x_ok:
		mob.global_position = pos + Vector2(motion.x, 0)
	elif y_ok:
		mob.global_position = pos + Vector2(0, motion.y)
	# мягко отталкиваемся от стены, чтобы не тереться о неё боком
	var away := Vector2.ZERO
	if x_ok:
		away.y = -signf(motion.y)   # шли вдоль x — значит, стена по y
	elif y_ok:
		away.x = -signf(motion.x)
	else:
		away = -motion.normalized()
		current_velocity *= 0.5
	current_velocity += away * max_speed * wall_push


# Помещается ли тело, если ноги стоят в точке feet
func _fits(map: Node, feet: Vector2) -> bool:
	return map.is_circle_walkable(feet + body_offset, body_radius)


func is_offscreen() -> bool:
	return optimizer_ref != null and !optimizer_ref.on_screen


func get_direction() -> Vector2:
	var mob = owner as Node2D
	var player := get_player()
	if player == null:
		return Vector2.ZERO
	repath_left -= get_process_delta_time()
	if repath_left <= 0.0 or cached_direction == Vector2.ZERO:
		repath_left = repath_interval
		var map := get_map()
		var from: Vector2 = mob.global_position + body_offset
		var to: Vector2 = player.global_position + PLAYER_BODY_OFFSET
		if map != null:
			# В подземелье идём по полю путей в обход стен
			cached_direction = map.get_flow_direction(from, to)
		else:
			cached_direction = (to - from).normalized()
	if unstick_left > 0.0:
		return (cached_direction + unstick_direction).normalized()
	return cached_direction


# Если монстр почти стоит на месте, хотя пытается идти, — толкаем его вбок
func _check_stuck(mob: Node2D, direction: Vector2, delta: float, moved: float):
	unstick_left = maxf(unstick_left - delta, 0.0)
	var player := get_player()
	var near_player := player != null and mob.global_position.distance_to(player.global_position) < 40.0
	if direction == Vector2.ZERO or near_player or moved / maxf(delta, 0.0001) > max_speed * stuck_speed:
		stuck_time = 0.0
		return
	stuck_time += delta
	if stuck_time >= stuck_time_limit:
		stuck_time = 0.0
		unstick_left = unstick_duration
		unstick_direction = direction.orthogonal() * (1.0 if randf() < 0.5 else -1.0)
		repath_left = 0.0


func accelerate_to_direction(direction: Vector2, delta := -1.0):
	if delta < 0.0:
		delta = get_process_delta_time()
	var final_velocity = max_speed * direction
	current_velocity = current_velocity.lerp(final_velocity, 1 - exp(-acceleration * delta))
	return current_velocity
