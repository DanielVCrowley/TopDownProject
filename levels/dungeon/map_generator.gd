extends Node2D
# Деление целых здесь намеренное: это координаты и количества клеток сетки,
# дробная часть не нужна. Поэтому предупреждение INTEGER_DIVISION отключено для файла.
@warning_ignore_start("integer_division")
# Процедурное подземелье: комнаты, коридоры, тупики и тайники.
# Также строит поле потока (flow field), по которому монстры находят путь к игроку.

const CELL_SIZE := 16
const FACE_ROWS := 2   # высота северной кирпичной стены внутри комнат, в клетках
const NONE := Vector2i(-1, -1)

const PROPS_TEXTURE := preload("res://levels/dungeon/tiles/extra/tx_props_with_shadow.png")
const PLANTS_TEXTURE := preload("res://levels/dungeon/tiles/extra/tx_plant_with_shadow.png")

@onready var ground_layer: TileMapLayer = $Ground
@onready var obstacles_layer: TileMapLayer = $Obstacles
@onready var walls_layer: TileMapLayer = $Walls

# ID источников (атласов) в TileSet
@export var ground_source_id := 3
@export var obstacle_source_id := 0
@export var wall_source_id := 0

@export_group("Подземелье")
@export var map_seed := 0                          # 0 — каждый раз новая карта
@export var map_size := Vector2i(240, 240)         # область генерации в клетках
@export var room_count := 11
@export var start_room_size := Vector2i(32, 24)
@export var room_min_size := Vector2i(22, 17)
@export var room_max_size := Vector2i(38, 28)
@export var room_margin := 6                       # минимальный зазор между комнатами
@export var corridor_width := 7                    # проходимая ширина коридора
@export var extra_connection_chance := 0.2         # шанс лишнего коридора (кольца в лабиринте)
@export var dead_end_count := 10
@export var dead_end_length := Vector2i(8, 18)
@export var treasure_room_chance := 0.4            # шанс тайника в конце тупика
@export var safe_radius := 8                       # клетки у старта без препятствий

@export_group("Тайлы пола")
@export var grass_tiles: Array[Vector2i] = [
	Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0),
	Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1), Vector2i(5, 1),
	Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(5, 2),
]
@export var grass_detail_tiles: Array[Vector2i] = [
	Vector2i(8, 1), Vector2i(9, 3), Vector2i(10, 4), Vector2i(12, 2), Vector2i(13, 1), Vector2i(14, 3),
]
@export var grass_detail_chance := 0.06
@export var stone_tiles: Array[Vector2i] = [
	Vector2i(0, 8), Vector2i(1, 8), Vector2i(2, 8), Vector2i(3, 8), Vector2i(5, 8), Vector2i(6, 8),
	Vector2i(0, 9), Vector2i(1, 9), Vector2i(2, 9), Vector2i(5, 9), Vector2i(6, 9),
	Vector2i(8, 9), Vector2i(9, 9), Vector2i(10, 9), Vector2i(8, 10), Vector2i(9, 10), Vector2i(10, 10),
]
@export var mossy_stone_tiles: Array[Vector2i] = [
	Vector2i(12, 9), Vector2i(13, 9), Vector2i(14, 9), Vector2i(15, 9), Vector2i(12, 10), Vector2i(13, 10),
	Vector2i(0, 11), Vector2i(1, 11), Vector2i(2, 11), Vector2i(3, 11), Vector2i(0, 12), Vector2i(1, 12),
	Vector2i(5, 11), Vector2i(6, 11), Vector2i(5, 12), Vector2i(6, 12),
]
@export var corridor_moss_chance := 0.15
@export var crypt_moss_chance := 0.45

@export_group("Тайлы стен")
# Все тайлы кромки — из одной рамки атласа (колонки 9–16, ряды 2–8), чтобы стыки совпадали
@export var wall_left_tile := Vector2i(9, 6)      # левая граница (земля справа от стены)
@export var wall_right_tile := Vector2i(16, 6)    # правая граница (земля слева от стены)
@export var wall_top_tile := Vector2i(11, 2)      # верхняя граница (земля снизу от стены)
@export var wall_bottom_tile := Vector2i(11, 8)   # нижняя граница (земля сверху от стены)

# Внешние углы: земля только по диагонали
@export var corner_top_left := Vector2i(9, 2)
@export var corner_top_right := Vector2i(16, 2)
@export var corner_bottom_left := Vector2i(9, 8)
@export var corner_bottom_right := Vector2i(16, 8)

# Внутренние углы (земля сверху и сбоку): углы второй рамки атласа — у них полоса
# идёт по верхней половине и по боковой половине клетки, как у соседних тайлов
@export var inner_corner_up_right := Vector2i(7, 2)   # земля сверху и справа: ┐
@export var inner_corner_up_left := Vector2i(2, 2)    # земля сверху и слева: ┌

# Кирпичная стена под верхней границей: левый край (с тенью) и середина
@export var face_left_column := 10
@export var face_middle_columns: Array[int] = [11, 12, 13, 14]
# Ряды атласа для кирпичной стены сверху вниз (2 клетки: верх кладки и низ с цоколем)
@export var face_tile_rows: Array[int] = [3, 5]
@export var min_wall_thickness := 5   # более узкие перегородки между проходами заливаются полом


# Соседи клетки по кругу
const RING: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1),
]
const DIRS4: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]

# Декор: body — сам объект в атласе (по нему считается точка опоры), region — с тенью,
# collide — размер коллизии у основания. Коллизия только у крупных объектов (деревья,
# колонны, статуи, колодец): всё остальное лежит на полу, проходимо и рисуется под персонажами.
# occluder — объект, который может закрыть игрока: сортируется по высоте вместе
# с персонажами и становится полупрозрачным. Высокие объекты (выше tall_object_height)
# считаются такими автоматически, флаг нужен для невысоких — кустов, камня, сундука.
const DECOR := {
	# Пропсы
	"barrel":        {"tex": "props", "body": Rect2(162, 153, 28, 36), "region": Rect2(162, 153, 31, 36)},
	"crate":         {"tex": "props", "body": Rect2(163, 86, 26, 39), "region": Rect2(163, 86, 31, 39)},
	"crate_stack":   {"tex": "props", "body": Rect2(160, 18, 32, 46), "region": Rect2(160, 18, 39, 46)},
	"chest":         {"tex": "props", "body": Rect2(96, 30, 32, 31), "region": Rect2(96, 30, 37, 31), "occluder": true},
	"chest_open":    {"tex": "props", "body": Rect2(96, 76, 32, 49), "region": Rect2(96, 76, 39, 49), "occluder": true},
	"vase_tall":     {"tex": "props", "body": Rect2(165, 217, 21, 34), "region": Rect2(165, 217, 23, 34)},
	"pot":           {"tex": "props", "body": Rect2(164, 288, 25, 27), "region": Rect2(164, 288, 28, 27)},
	"vase":          {"tex": "props", "body": Rect2(165, 348, 21, 32), "region": Rect2(165, 348, 23, 32)},
	"grave_block":   {"tex": "props", "body": Rect2(227, 183, 26, 38), "region": Rect2(227, 183, 31, 38)},
	"grave_rip":     {"tex": "props", "body": Rect2(225, 239, 30, 41), "region": Rect2(225, 239, 35, 41)},
	"grave_cross":   {"tex": "props", "body": Rect2(227, 303, 26, 40), "region": Rect2(227, 303, 34, 40)},
	"grave_small":   {"tex": "props", "body": Rect2(289, 251, 30, 29), "region": Rect2(289, 251, 32, 29)},
	"pillar":        {"tex": "props", "body": Rect2(227, 9, 26, 52), "region": Rect2(227, 9, 32, 52), "collide": Vector2(22, 12)},
	"pillar_broken": {"tex": "props", "body": Rect2(227, 91, 26, 66), "region": Rect2(227, 91, 37, 66), "collide": Vector2(22, 12)},
	"tomb":          {"tex": "props", "body": Rect2(288, 87, 64, 36), "region": Rect2(288, 87, 67, 36)},
	"coffin":        {"tex": "props", "body": Rect2(288, 158, 32, 57), "region": Rect2(288, 158, 35, 57)},
	"stone_box":     {"tex": "props", "body": Rect2(288, 306, 32, 46), "region": Rect2(288, 306, 39, 46)},
	"bench":         {"tex": "props", "body": Rect2(292, 19, 56, 41), "region": Rect2(292, 19, 63, 41)},
	"statue":        {"tex": "props", "body": Rect2(445, 21, 39, 72), "region": Rect2(445, 21, 39, 72), "collide": Vector2(34, 18)},
	"shrine":        {"tex": "props", "body": Rect2(453, 118, 22, 37), "region": Rect2(453, 118, 28, 37)},
	"pillar_tall":   {"tex": "props", "body": Rect2(352, 174, 32, 77), "region": Rect2(352, 174, 44, 77), "collide": Vector2(28, 14)},
	"pillar_ruin":   {"tex": "props", "body": Rect2(416, 194, 32, 57), "region": Rect2(416, 194, 35, 57), "collide": Vector2(28, 14)},
	"standing_stone":{"tex": "props", "body": Rect2(387, 2, 27, 61), "region": Rect2(387, 2, 32, 61), "collide": Vector2(24, 12)},
	"altar":         {"tex": "props", "body": Rect2(353, 269, 94, 72), "region": Rect2(353, 269, 97, 72), "collide": Vector2(84, 46)},
	"well_ruin":     {"tex": "props", "body": Rect2(420, 359, 55, 49), "region": Rect2(420, 359, 58, 49), "collide": Vector2(50, 28)},
	"rock_big":      {"tex": "props", "body": Rect2(3, 430, 57, 42), "region": Rect2(3, 430, 60, 42), "occluder": true},
	"rock_1":        {"tex": "props", "body": Rect2(10, 492, 11, 10), "region": Rect2(10, 492, 12, 10)},
	"rock_2":        {"tex": "props", "body": Rect2(40, 490, 16, 14), "region": Rect2(40, 490, 17, 14)},
	"rock_3":        {"tex": "props", "body": Rect2(68, 487, 24, 19), "region": Rect2(68, 487, 25, 19)},
	"rock_4":        {"tex": "props", "body": Rect2(100, 487, 24, 19), "region": Rect2(100, 487, 25, 19)},
	"rock_5":        {"tex": "props", "body": Rect2(130, 484, 27, 22), "region": Rect2(130, 484, 29, 22)},
	"rubble_1":      {"tex": "props", "body": Rect2(231, 489, 18, 16), "region": Rect2(231, 489, 18, 16)},
	"rubble_2":      {"tex": "props", "body": Rect2(263, 488, 19, 16), "region": Rect2(263, 488, 19, 16)},
	"rubble_3":      {"tex": "props", "body": Rect2(289, 486, 31, 19), "region": Rect2(289, 486, 31, 19)},
	"sign":          {"tex": "props", "body": Rect2(99, 160, 27, 32), "region": Rect2(99, 160, 29, 32), "occluder": true},
	# Растения
	"tree_1":        {"tex": "plants", "body": Rect2(72, 14, 14, 139), "region": Rect2(24, 14, 113, 139), "collide": Vector2(12, 8), "spacing": 5},
	"tree_2":        {"tex": "plants", "body": Rect2(200, 17, 14, 136), "region": Rect2(161, 17, 95, 136), "collide": Vector2(12, 8), "spacing": 5},
	"tree_3":        {"tex": "plants", "body": Rect2(329, 31, 14, 120), "region": Rect2(295, 31, 83, 120), "collide": Vector2(12, 8), "spacing": 4},
	"bush_1":        {"tex": "plants", "body": Rect2(38, 198, 22, 19), "region": Rect2(38, 198, 23, 21), "occluder": true},
	"bush_2":        {"tex": "plants", "body": Rect2(98, 195, 27, 25), "region": Rect2(98, 195, 29, 27), "occluder": true},
	"bush_3":        {"tex": "plants", "body": Rect2(156, 190, 38, 32), "region": Rect2(156, 190, 41, 33), "occluder": true},
	"bush_4":        {"tex": "plants", "body": Rect2(216, 185, 47, 42), "region": Rect2(216, 185, 50, 44), "occluder": true},
	"bush_5":        {"tex": "plants", "body": Rect2(282, 186, 39, 45), "region": Rect2(282, 186, 41, 47), "occluder": true},
	"bush_6":        {"tex": "plants", "body": Rect2(346, 190, 40, 35), "region": Rect2(346, 190, 43, 37), "occluder": true},
	"grass_1":       {"tex": "plants", "body": Rect2(8, 394, 17, 9), "region": Rect2(8, 394, 17, 9)},
	"grass_2":       {"tex": "plants", "body": Rect2(41, 394, 16, 10), "region": Rect2(41, 394, 16, 10)},
	"grass_3":       {"tex": "plants", "body": Rect2(73, 394, 15, 10), "region": Rect2(73, 394, 15, 10)},
	"grass_4":       {"tex": "plants", "body": Rect2(102, 394, 15, 11), "region": Rect2(102, 394, 15, 11)},
	"grass_5":       {"tex": "plants", "body": Rect2(9, 426, 12, 10), "region": Rect2(9, 426, 12, 10)},
	"grass_6":       {"tex": "plants", "body": Rect2(43, 427, 13, 9), "region": Rect2(43, 427, 13, 9)},
	"grass_7":       {"tex": "plants", "body": Rect2(74, 427, 13, 9), "region": Rect2(74, 427, 13, 9)},
	"grass_8":       {"tex": "plants", "body": Rect2(9, 459, 12, 8), "region": Rect2(9, 459, 12, 8)},
	"grass_9":       {"tex": "plants", "body": Rect2(71, 459, 14, 10), "region": Rect2(71, 459, 14, 10)},
}
const SMALL_ROCKS := ["rock_1", "rock_2", "rock_3", "rock_4", "rock_5"]
const RUBBLE := ["rubble_1", "rubble_2", "rubble_3", "rock_1", "rock_2"]
const BUSHES := ["bush_1", "bush_2", "bush_3", "bush_4", "bush_5", "bush_6"]
const GRASS := ["grass_1", "grass_2", "grass_3", "grass_4", "grass_5", "grass_6", "grass_7", "grass_8", "grass_9"]
const TREES := ["tree_1", "tree_2", "tree_3"]
const STORAGE_PROPS := ["barrel", "barrel", "crate", "crate", "crate_stack", "pot", "vase", "vase_tall"]
const GRAVES := ["grave_rip", "grave_rip", "grave_block", "grave_cross", "grave_cross", "grave_small"]
const CRYPT_WALL_PROPS := ["pillar", "vase", "pot", "vase_tall", "shrine"]

var rng := RandomNumberGenerator.new()
var floor_cells := {}      # клетки пола (Vector2i -> true)
var wall_cells := {}       # клетки стен
var face_cells := {}       # клетки пола, закрытые кирпичной стеной (Vector2i -> ряд 0..FACE_ROWS-1)
var cell_theme := {}       # тема клетки: courtyard / storage / crypt / treasure (коридоры — не в словаре)
var rooms: Array[Rect2i] = []
var room_themes: Array[String] = []
var dead_ends: Array[Dictionary] = []   # {"cell": конец тупика, "dir": направление}
var start_cell := Vector2i.ZERO

var blocked_cells := {}    # клетки, занятые твёрдым декором
var occupied_cells := {}   # клетки, где декор уже стоит (вместе с отступами)
var keep_clear := {}       # проходы между комнатами и коридорами — без твёрдого декора
var decor_nodes: Array[Node] = []

# Навигация: сетка проходимости и поле путей к игроку.
# Всё хранится в плоских массивах по индексу клетки, чтобы расчёт был быстрым
@export var flow_update_interval := 0.2   # как часто пересчитывать пути, сек
@export var flow_cells_per_frame := 3000  # сколько клеток пересчитывать за кадр
@export var direct_chase_distance := 180.0  # ближе этого при прямой видимости монстр идёт прямо на игрока
@export var agent_radius := 11.0          # полуширина монстра для проверки прямых проходов
@export var lookahead_cells := 6          # на сколько клеток пути монстр «срезает» вперёд
const PLAYER_BODY_OFFSET := Vector2(0, -14)   # центр тела игрока относительно его ног

var nav_origin := Vector2i.ZERO
var nav_size := Vector2i.ZERO
var nav_walkable := PackedByteArray()
var nav_penalty := PackedByteArray()      # доплата за вход в клетку у стены
var nav_neighbors := PackedInt32Array()   # по 8 соседей на клетку (-1 — нет прохода)
var nav_dist := PackedInt32Array()        # цена пути до игрока (-1 — недостижимо)
var nav_next := PackedInt32Array()        # индекс следующей клетки на пути к игроку
var nav_target := NONE
# Кеш направлений по клеткам: монстры в одной клетке получают один и тот же расчёт,
# пока игрок не перешёл в другую клетку и пути не пересчитаны
var dir_cache_stamp := PackedInt32Array()   # версия, для которой посчитана клетка
var dir_cache_aim := PackedInt32Array()     # куда идти из клетки (индекс клетки)
var dir_cache_direct := PackedByteArray()   # 1 — из клетки игрок виден напрямую
var dir_cache_version := 1
var dir_cache_target_cell := Vector2i(-99999, -99999)
var flow_cooldown := 0.0

# Пересчёт путей растянут на несколько кадров: пока новое поле строится,
# монстры идут по старому. Так нет кадров-скачков на большой карте
var build_dist := PackedInt32Array()
var build_next := PackedInt32Array()
var build_buckets: Array = []   # очередь по цене пути: корзина на каждое значение цены
var build_cost := 0
var build_pending := 0
var building := false
var reachable_cells: Array[Vector2i] = []
var player_ref: Node2D
var floor_decor: Node2D   # декор без коллизии: под персонажами, над полом
var trim_layer: TileMapLayer
var void_patches: Array[Node] = []
var occluders: Array[Dictionary] = []   # {"node": Node2D, "rect": Rect2} — объекты, за которыми можно спрятаться
@export var occluder_alpha := 0.45      # прозрачность объекта, закрывающего игрока
@export var tall_object_height := 30.0   # объекты выше этого (px арта) могут закрывать игрока
@export var occluder_fade_speed := 10.0   # заплатки цвета фона под внутренними углами


func _ready():
	add_to_group("MapGenerator")
	# Карта рисуется под всеми объектами BackLayer (у него Y-сортировка)
	ground_layer.z_index = -10
	obstacles_layer.z_index = -9
	walls_layer.z_index = -9
	trim_layer = TileMapLayer.new()
	trim_layer.name = "WallTrim"
	trim_layer.tile_set = walls_layer.tile_set
	trim_layer.collision_enabled = false
	trim_layer.z_index = -9
	add_child(trim_layer)
	floor_decor = Node2D.new()
	floor_decor.name = "FloorDecor"
	floor_decor.z_index = -8
	add_child(floor_decor)
	_setup_face_collisions()
	_setup_wall_collisions()
	generate()


func _process(delta):
	_update_occluders(delta)
	if building:
		_continue_flow_build(flow_cells_per_frame)
		return
	flow_cooldown -= delta
	if flow_cooldown > 0.0:
		return
	if not is_instance_valid(player_ref):
		player_ref = get_tree().get_first_node_in_group("Player") as Node2D
		if player_ref == null:
			return
	var cell := world_to_cell(player_ref.global_position + PLAYER_BODY_OFFSET)
	if cell != nav_target:
		_start_flow_build(cell)
		_continue_flow_build(flow_cells_per_frame)
		flow_cooldown = flow_update_interval


# Объект становится полупрозрачным, если игрок стоит за ним (выше основания)
# и спрайт объекта закрывает игрока
func _update_occluders(delta: float):
	if occluders.is_empty():
		return
	if not is_instance_valid(player_ref):
		player_ref = get_tree().get_first_node_in_group("Player") as Node2D
	var has_player := is_instance_valid(player_ref)
	var player_box := Rect2()
	if has_player:
		# Примерный силуэт персонажа над точкой его ног
		player_box = Rect2(player_ref.global_position + Vector2(-8, -26), Vector2(16, 26))
	var weight := 1.0 - exp(-occluder_fade_speed * delta)
	for entry in occluders:
		var node = entry["node"]   # без типа: объект мог быть уже удалён
		if not is_instance_valid(node):
			continue
		var target := 1.0
		if has_player:
			var rect: Rect2 = entry["rect"]
			if player_ref.global_position.y < node.global_position.y and rect.intersects(player_box):
				target = occluder_alpha
		if not is_equal_approx(node.modulate.a, target):
			node.modulate.a = lerpf(node.modulate.a, target, weight)
			if absf(node.modulate.a - target) < 0.01:
				node.modulate.a = target


# ---------------------------------------------------------------- генерация

func generate():
	rng.seed = map_seed if map_seed != 0 else randi()
	ground_layer.clear()
	obstacles_layer.clear()
	walls_layer.clear()
	trim_layer.clear()
	for patch in void_patches:
		patch.queue_free()
	void_patches.clear()
	floor_cells.clear()
	wall_cells.clear()
	face_cells.clear()
	cell_theme.clear()
	rooms.clear()
	room_themes.clear()
	dead_ends.clear()
	blocked_cells.clear()
	occupied_cells.clear()
	keep_clear.clear()
	for node in decor_nodes:
		if is_instance_valid(node):
			node.queue_free()
	decor_nodes.clear()
	occluders.clear()

	# 1. Планировка
	_place_rooms()
	_connect_rooms()
	for i in dead_end_count:
		for attempt in 12:
			if _try_carve_dead_end():
				break

	# 2. Чистим форму: стены толщиной в клетку, оторванные куски, кирпичные стены
	for pass_index in 3:
		_fill_narrow_gaps()
		_fill_invalid_wall_cells()
		_compute_faces()
		if not _prune_unreachable():
			break
	_compute_faces()

	# 3. Отрисовка
	_paint_ground()
	_build_border()
	_paint_faces()
	_paint_face_trims()

	# 4. Декор и навигация
	_find_doorways()
	_decorate()
	_build_nav()
	_move_player_to_start()


func _place_rooms():
	var start := Rect2i(-start_room_size / 2, start_room_size)
	_add_room(start, "courtyard")
	start_cell = start.get_center()

	var half := map_size / 2
	var themes := ["courtyard", "storage", "storage", "crypt", "crypt"]
	for attempt in room_count * 40:
		if rooms.size() >= room_count:
			break
		var size := Vector2i(
			rng.randi_range(room_min_size.x, room_max_size.x),
			rng.randi_range(room_min_size.y, room_max_size.y))
		var pos := Vector2i(
			rng.randi_range(-half.x + 2, half.x - size.x - 2),
			rng.randi_range(-half.y + 2, half.y - size.y - 2))
		var rect := Rect2i(pos, size)
		var fits := true
		for other in rooms:
			if rect.grow(room_margin).intersects(other):
				fits = false
				break
		if fits:
			_add_room(rect, themes[rng.randi() % themes.size()])


func _add_room(rect: Rect2i, theme: String):
	rooms.append(rect)
	room_themes.append(theme)
	for x in range(rect.position.x, rect.end.x):
		for y in range(rect.position.y, rect.end.y):
			var cell := Vector2i(x, y)
			floor_cells[cell] = true
			cell_theme[cell] = theme


# Минимальное остовное дерево (алгоритм Прима) + несколько лишних связей для колец
func _connect_rooms():
	var connected: Array[int] = [0]
	var remaining: Array[int] = []
	for i in range(1, rooms.size()):
		remaining.append(i)
	var edges := {}
	while not remaining.is_empty():
		var best_a := -1
		var best_b := -1
		var best_dist := INF
		for a in connected:
			for b in remaining:
				var d := Vector2(rooms[a].get_center()).distance_to(Vector2(rooms[b].get_center()))
				if d < best_dist:
					best_dist = d
					best_a = a
					best_b = b
		_carve_corridor(rooms[best_a].get_center(), rooms[best_b].get_center())
		edges[Vector2i(mini(best_a, best_b), maxi(best_a, best_b))] = true
		connected.append(best_b)
		remaining.erase(best_b)

	# Лишние коридоры между близкими комнатами — чтобы были кольца, а не только дерево
	for a in rooms.size():
		for b in range(a + 1, rooms.size()):
			if edges.has(Vector2i(a, b)):
				continue
			var d := Vector2(rooms[a].get_center()).distance_to(Vector2(rooms[b].get_center()))
			if d < 80.0 and rng.randf() < extra_connection_chance:
				_carve_corridor(rooms[a].get_center(), rooms[b].get_center())
				edges[Vector2i(a, b)] = true


# Г-образный коридор между двумя точками
func _carve_corridor(a: Vector2i, b: Vector2i):
	if rng.randf() < 0.5:
		_carve_horizontal(a.x, b.x, a.y)
		_carve_vertical(a.y, b.y, b.x)
	else:
		_carve_vertical(a.y, b.y, a.x)
		_carve_horizontal(a.x, b.x, b.y)


# Горизонтальный коридор выше на FACE_ROWS клеток: там встанет северная кирпичная стена
func _carve_horizontal(x1: int, x2: int, y: int):
	var half := corridor_width / 2
	for x in range(mini(x1, x2) - half, maxi(x1, x2) + half + 1):
		for dy in range(-half - FACE_ROWS, corridor_width - half):
			_carve_cell(Vector2i(x, y + dy))


func _carve_vertical(y1: int, y2: int, x: int):
	var half := corridor_width / 2
	for y in range(mini(y1, y2), maxi(y1, y2) + 1):
		for dx in range(-half, corridor_width - half):
			_carve_cell(Vector2i(x + dx, y))


func _carve_cell(cell: Vector2i):
	floor_cells[cell] = true


# Ответвление от комнаты или коридора, которое никуда не ведёт
func _try_carve_dead_end() -> bool:
	var cells := floor_cells.keys()
	var start: Vector2i = cells[rng.randi() % cells.size()]
	var dir: Vector2i = DIRS4[rng.randi() % DIRS4.size()]
	var edge := start
	while floor_cells.has(edge + dir):
		edge += dir

	# Проход у начала должен быть полной ширины
	var side := Vector2i(dir.y, dir.x).abs()
	var half := corridor_width / 2
	for i in range(-half, corridor_width - half):
		if not floor_cells.has(edge + side * i):
			return false

	var length := rng.randi_range(dead_end_length.x, dead_end_length.y)
	var band := _band_offsets(dir)
	var new_cells := {}
	for step in range(1, length + 1):
		for offset in band:
			new_cells[edge + dir * step + offset] = true

	var with_room := rng.randf() < treasure_room_chance
	var room_rect := Rect2i()
	if with_room:
		var room_size := Vector2i(rng.randi_range(13, 16), rng.randi_range(13, 16))
		var tip := edge + dir * length
		var room_pos := tip - room_size / 2 + dir * (room_size / 2 + Vector2i.ONE).abs() * dir.abs()
		room_rect = Rect2i(room_pos, room_size)
		for x in range(room_rect.position.x, room_rect.end.x):
			for y in range(room_rect.position.y, room_rect.end.y):
				new_cells[Vector2i(x, y)] = true

	# Ответвление не должно касаться другой земли, кроме места, откуда растёт:
	# рядом допускается только земля позади линии старта
	var half_map := map_size / 2
	var margin := min_wall_thickness + 1
	for cell in new_cells:
		if absi(cell.x) >= half_map.x - 2 or absi(cell.y) >= half_map.y - 2:
			return false
		var along: int = (cell - edge).x * dir.x + (cell - edge).y * dir.y
		for dx in range(-margin, margin + 1):
			for dy in range(-margin, margin + 1):
				var near: Vector2i = cell + Vector2i(dx, dy)
				if new_cells.has(near) or not floor_cells.has(near):
					continue
				var near_along: int = (near - edge).x * dir.x + (near - edge).y * dir.y
				if along > margin or near_along > 0:
					return false

	for cell in new_cells:
		floor_cells[cell] = true
	if with_room:
		for x in range(room_rect.position.x, room_rect.end.x):
			for y in range(room_rect.position.y, room_rect.end.y):
				cell_theme[Vector2i(x, y)] = "treasure"
		rooms.append(room_rect)
		room_themes.append("treasure")
	else:
		dead_ends.append({"cell": edge + dir * length, "dir": dir})
	return true


# Клетки поперечного сечения коридора, идущего в направлении dir
func _band_offsets(dir: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var half := corridor_width / 2
	if dir.x != 0:
		for dy in range(-half - FACE_ROWS, corridor_width - half):
			result.append(Vector2i(0, dy))
	else:
		for dx in range(-half, corridor_width - half):
			result.append(Vector2i(dx, 0))
	return result


# Северная кирпичная стена: FACE_ROWS клеток пола под каждой верхней границей
func _compute_faces():
	face_cells.clear()
	for cell in floor_cells:
		if floor_cells.has(cell + Vector2i.UP):
			continue
		for row in FACE_ROWS:
			var face_cell: Vector2i = cell + Vector2i(0, row)
			if not floor_cells.has(face_cell):
				break
			face_cells[face_cell] = row


func is_walkable_cell(cell: Vector2i) -> bool:
	return floor_cells.has(cell) and not face_cells.has(cell) and not blocked_cells.has(cell)


# Убирает землю, до которой нельзя дойти от старта. Возвращает true, если что-то изменилось
func _prune_unreachable() -> bool:
	var reachable := _flood_walkable(start_cell)
	var keep := {}
	for cell in reachable:
		keep[cell] = true
		# Кирпичная стена над доступной клеткой остаётся
		var above: Vector2i = cell + Vector2i.UP
		while face_cells.has(above):
			keep[above] = true
			above += Vector2i.UP
	if keep.size() == floor_cells.size():
		return false
	floor_cells = keep
	return true


func _flood_walkable(from: Vector2i) -> Dictionary:
	var result := {}
	if not is_walkable_cell(from):
		return result
	result[from] = true
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var current: Vector2i = queue.pop_back()
		for dir in DIRS4:
			var next: Vector2i = current + dir
			if not result.has(next) and is_walkable_cell(next):
				result[next] = true
				queue.append(next)
	return result


# Перегородки тоньше min_wall_thickness между двумя проходами заливаются полом.
# Иначе коридоры, прошедшие рядом, дают две тонкие стены вплотную друг к другу
# или тонкую кромку прямо над кирпичной стеной
func _fill_narrow_gaps():
	var changed := true
	var guard := 0
	while changed and guard < 4:
		changed = false
		guard += 1
		var to_fill := {}
		for cell in floor_cells:
			for dir in [Vector2i.RIGHT, Vector2i.DOWN]:
				if floor_cells.has(cell + dir):
					continue
				for d in range(2, min_wall_thickness + 1):
					if floor_cells.has(cell + dir * d):
						for k in range(1, d):
							to_fill[cell + dir * k] = true
						break
		for cell in to_fill:
			if not floor_cells.has(cell):
				floor_cells[cell] = true
				changed = true


# Заполняет землёй пустые клетки, для которых в атласе нет тайла стены
func _fill_invalid_wall_cells():
	var changed := true
	while changed:
		changed = false
		var invalid := {}
		for cell in floor_cells:
			for dir in RING:
				var neighbor: Vector2i = cell + dir
				if not floor_cells.has(neighbor) and _is_invalid_wall_cell(neighbor):
					invalid[neighbor] = true
		for cell in invalid:
			floor_cells[cell] = true
			changed = true


func _is_invalid_wall_cell(cell: Vector2i) -> bool:
	# Земля с противоположных сторон: стена толщиной в одну клетку
	if floor_cells.has(cell + Vector2i.LEFT) and floor_cells.has(cell + Vector2i.RIGHT):
		return true
	if floor_cells.has(cell + Vector2i.UP) and floor_cells.has(cell + Vector2i.DOWN):
		return true

	# Несколько отдельных участков земли вокруг клетки: «щипок» по диагонали
	var arcs := 0
	for i in RING.size():
		if floor_cells.has(cell + RING[i]) and not floor_cells.has(cell + RING[i - 1]):
			arcs += 1
	return arcs > 1


# ---------------------------------------------------------------- отрисовка

func _paint_ground():
	for cell in floor_cells:
		var theme: String = cell_theme.get(cell, "corridor")
		var tile: Vector2i
		match theme:
			"courtyard":
				tile = grass_detail_tiles.pick_random() if rng.randf() < grass_detail_chance else grass_tiles.pick_random()
			"crypt":
				tile = mossy_stone_tiles.pick_random() if rng.randf() < crypt_moss_chance else stone_tiles.pick_random()
			"corridor":
				tile = mossy_stone_tiles.pick_random() if rng.randf() < corridor_moss_chance else stone_tiles.pick_random()
			_:
				tile = stone_tiles.pick_random()
		ground_layer.set_cell(cell, ground_source_id, tile)


func _build_border():
	# A. Клетки стены: пустые клетки рядом с землёй (с диагоналями, чтобы не было щелей)
	for cell in floor_cells:
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				var neighbor: Vector2i = cell + Vector2i(dx, dy)
				if not floor_cells.has(neighbor):
					wall_cells[neighbor] = true

	# B. Выбираем тайл по тому, с какой стороны земля
	for cell in wall_cells:
		var tile := _pick_wall_tile(cell)
		if tile == NONE:
			continue
		# Внутренний угол (земля сверху и сбоку)
		if tile == wall_bottom_tile and not floor_cells.has(cell + Vector2i.DOWN):
			if floor_cells.has(cell + Vector2i.RIGHT):
				tile = inner_corner_up_right
				_add_inner_corner_underlay(cell, Vector2(0, 0.5))
			elif floor_cells.has(cell + Vector2i.LEFT):
				tile = inner_corner_up_left
				_add_inner_corner_underlay(cell, Vector2(0.5, 0.5))
		walls_layer.set_cell(cell, wall_source_id, tile)


# У углового тайла прозрачны скруглённый уголок со стороны пола и четверть
# со стороны провала. Под клеткой рисуем пол соседа сверху (его видно в уголке),
# а четверть со стороны провала закрываем цветом фона
func _add_inner_corner_underlay(cell: Vector2i, void_quarter: Vector2):
	var above := cell + Vector2i.UP
	ground_layer.set_cell(cell, ground_source_id, ground_layer.get_cell_atlas_coords(above))
	var patch := Polygon2D.new()
	var half := CELL_SIZE / 2.0
	var origin := cell_to_world(cell) - Vector2(half, half) + void_quarter * CELL_SIZE
	patch.polygon = PackedVector2Array([
		origin, origin + Vector2(half, 0), origin + Vector2(half, half), origin + Vector2(0, half)])
	patch.color = ProjectSettings.get_setting("rendering/environment/defaults/default_clear_color", Color.BLACK)
	patch.z_index = -10   # тот же слой, что и пол, но добавлен позже — рисуется поверх пола
	add_child(patch)
	void_patches.append(patch)


const WALL_OUTLINE_COLOR := Color8(79, 41, 19)   # тёмная окантовка кладки в атласе

# Нижний торец вертикальной полосы: линия в 1 пиксель арта поперёк полосы
func _add_trim_end_cap(cell: Vector2i, bar_on_left: bool):
	var half := CELL_SIZE / 2.0
	var x0 := cell_to_world(cell).x - half + (0.0 if bar_on_left else half)
	var y1 := cell_to_world(cell).y + half
	var cap := Polygon2D.new()
	cap.polygon = PackedVector2Array([
		Vector2(x0, y1 - 1), Vector2(x0 + half, y1 - 1), Vector2(x0 + half, y1), Vector2(x0, y1)])
	cap.color = WALL_OUTLINE_COLOR
	cap.z_index = -9   # слой стен; добавлен после слоя кромки — рисуется поверх неё
	add_child(cap)
	void_patches.append(cap)


func _paint_faces():
	for cell in face_cells:
		var row: int = face_cells[cell]
		var column: int
		if not floor_cells.has(cell + Vector2i.LEFT):
			column = face_left_column
		else:
			column = face_middle_columns[posmod(cell.x, face_middle_columns.size())]
		walls_layer.set_cell(cell, wall_source_id, Vector2i(column, face_tile_rows[row]))


# Вертикальная кромка у проёма: на клетке пола рядом с верхом стены или кирпичной стеной
# Край кирпичной стены, выходящий в проход: кромка рисуется на самой стене
# (на верхе стены и на кладке), а не на полу — так она стоит на одной линии
# со стеной коридора над ней и не закрывает пол
func _paint_face_trims():
	var edge_cells: Array[Vector2i] = []
	for cell in face_cells:
		edge_cells.append(cell)
	for cell in wall_cells:
		if floor_cells.has(cell + Vector2i.DOWN):
			edge_cells.append(cell)
	for cell in edge_cells:
		for side in [Vector2i.LEFT, Vector2i.RIGHT]:
			var neighbor: Vector2i = cell + side
			if not floor_cells.has(neighbor) or face_cells.has(neighbor):
				continue
			# Пол слева — полоса в левой половине клетки, справа — в правой
			var tile := wall_right_tile if side == Vector2i.LEFT else wall_left_tile
			trim_layer.set_cell(cell, wall_source_id, tile)
			# Внизу кирпичной стены у полосы нет торца: закрываем его такой же тёмной
			# линией, как у цоколя кладки, — нижняя граница идёт через угол непрерывно
			if face_cells.has(cell) and not face_cells.has(cell + Vector2i.DOWN):
				_add_trim_end_cap(cell, side == Vector2i.LEFT)


# Коллизия тайлов кромки — на всю клетку: персонажи упираются ровно в край пола,
# а не заходят на полклетки в стену
func _setup_wall_collisions():
	var source := walls_layer.tile_set.get_source(wall_source_id) as TileSetAtlasSource
	var half := CELL_SIZE / 2.0
	var square := PackedVector2Array([
		Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)])
	for coords in [wall_left_tile, wall_right_tile, wall_top_tile, wall_bottom_tile,
			corner_top_left, corner_top_right, corner_bottom_left, corner_bottom_right,
			inner_corner_up_right, inner_corner_up_left]:
		if not source.has_tile(coords):
			source.create_tile(coords)
		var data := source.get_tile_data(coords, 0)
		data.set_collision_polygons_count(0, 1)
		data.set_collision_polygon_points(0, 0, square)


# Кирпичная стена непроходима: добавляем тайлам коллизию, если её нет
func _setup_face_collisions():
	var source := walls_layer.tile_set.get_source(wall_source_id) as TileSetAtlasSource
	var columns: Array[int] = [face_left_column]
	columns.append_array(face_middle_columns)
	var half := CELL_SIZE / 2.0
	var square := PackedVector2Array([
		Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)])
	for column in columns:
		for row in FACE_ROWS:
			var coords := Vector2i(column, face_tile_rows[row])
			if not source.has_tile(coords):
				source.create_tile(coords)
			var data := source.get_tile_data(coords, 0)
			if data.get_collision_polygons_count(0) == 0:
				data.add_collision_polygon(0)
				data.set_collision_polygon_points(0, 0, square)


func _pick_wall_tile(cell: Vector2i) -> Vector2i:
	var r := floor_cells.has(cell + Vector2i.RIGHT)
	var l := floor_cells.has(cell + Vector2i.LEFT)
	var u := floor_cells.has(cell + Vector2i.UP)
	var d := floor_cells.has(cell + Vector2i.DOWN)

	# Земля снизу — верх кирпичной стены. Он идёт непрерывно даже там, где сбоку
	# в комнату входит коридор: стык обрамляет кромка из _paint_face_trims
	if d: return wall_top_tile

	# Внутренние углы: нижняя граница, боковую полосу добавит _build_border
	if u: return wall_bottom_tile

	# Прямые участки
	if r: return wall_left_tile
	if l: return wall_right_tile
	if d: return wall_top_tile
	if u: return wall_bottom_tile

	# Земля только по диагонали: внешний угол карты
	if floor_cells.has(cell + Vector2i(1, 1)):   return _corner(corner_top_left, wall_left_tile)
	if floor_cells.has(cell + Vector2i(-1, 1)):  return _corner(corner_top_right, wall_right_tile)
	if floor_cells.has(cell + Vector2i(1, -1)):  return _corner(corner_bottom_left, wall_left_tile)
	if floor_cells.has(cell + Vector2i(-1, -1)): return _corner(corner_bottom_right, wall_right_tile)

	return NONE


func _corner(corner_tile: Vector2i, fallback: Vector2i) -> Vector2i:
	return corner_tile if corner_tile != NONE else fallback


# ---------------------------------------------------------------- декор

# Места, где комната переходит в коридор: там нельзя ставить твёрдый декор
func _find_doorways():
	for cell in floor_cells:
		if cell_theme.has(cell):
			continue
		for dir in DIRS4:
			if cell_theme.has(cell + dir):
				for dx in range(-2, 3):
					for dy in range(-2, 3):
						keep_clear[cell + dir + Vector2i(dx, dy)] = true


func _decorate():
	for i in rooms.size():
		var rect := rooms[i]
		match room_themes[i]:
			"courtyard":
				_decorate_courtyard(rect, i == 0)
			"storage":
				_decorate_storage(rect)
			"crypt":
				_decorate_crypt(rect)
			"treasure":
				_decorate_treasure(rect)
	_decorate_dead_ends()
	_decorate_corridors()


func _decorate_courtyard(rect: Rect2i, is_start: bool):
	var area := rect.get_area()
	if not is_start and rect.size.x >= 14 and rect.size.y >= 12 and rng.randf() < 0.3:
		_place_decor("well_ruin", _room_center_cell(rect), true)
	# Деревьев немного: двор должен оставаться открытым
	var tree_count := 2 if is_start else clampi(area / 200, 1, 4)
	for i in tree_count:
		_place_in_room(rect, TREES.pick_random(), true, 3)
	if rng.randf() < 0.12:
		_place_in_room(rect, "rock_big", true, 3)
	for i in area / 80:
		_place_in_room(rect, BUSHES.pick_random(), false, 1)
	for i in area / 10:
		_place_in_room(rect, GRASS.pick_random(), false, 0)
	for i in area / 70:
		_place_in_room(rect, SMALL_ROCKS.pick_random(), false, 0)
	if is_start:
		_place_along_wall(rect, "sign", 1)


func _decorate_storage(rect: Rect2i):
	var perimeter := (rect.size.x + rect.size.y) * 2
	for i in perimeter / 6:
		_place_along_wall(rect, STORAGE_PROPS.pick_random(), 1)
	if rng.randf() < 0.5:
		_place_in_room(rect, "crate_stack", true, 3)
	for i in rect.get_area() / 70:
		_place_in_room(rect, RUBBLE.pick_random(), false, 0)


func _decorate_crypt(rect: Rect2i):
	# Статуя у северной стены
	if rect.size.x >= 12 and rng.randf() < 0.7:
		var top_cell := Vector2i(rect.get_center().x, rect.position.y + FACE_ROWS + 1)
		_place_decor("statue", top_cell, true)
	# Колонны по углам
	var inset := 2
	for corner in [
			Vector2i(rect.position.x + inset, rect.position.y + FACE_ROWS + inset),
			Vector2i(rect.end.x - 1 - inset, rect.position.y + FACE_ROWS + inset),
			Vector2i(rect.position.x + inset, rect.end.y - 1 - inset),
			Vector2i(rect.end.x - 1 - inset, rect.end.y - 1 - inset)]:
		if rng.randf() < 0.3:
			_place_decor(["pillar_tall", "pillar_ruin", "pillar"].pick_random(), corner, true)
	# Ряды могил
	for y in range(rect.position.y + FACE_ROWS + 4, rect.end.y - 2, 6):
		for x in range(rect.position.x + 4, rect.end.x - 3, 6):
			if rng.randf() < 0.35:
				var grave: String = "tomb" if rng.randf() < 0.1 else GRAVES.pick_random()
				_place_decor(grave, Vector2i(x, y), true)
	for i in (rect.size.x + rect.size.y) / 9:
		_place_along_wall(rect, CRYPT_WALL_PROPS.pick_random(), 1)
	for i in rect.get_area() / 60:
		_place_in_room(rect, RUBBLE.pick_random(), false, 0)


func _decorate_treasure(rect: Rect2i):
	_place_decor("chest" if rng.randf() < 0.7 else "chest_open", _room_center_cell(rect), true)
	for i in 4:
		_place_along_wall(rect, ["pot", "vase", "vase_tall", "barrel"].pick_random(), 1)
	for i in 3:
		_place_in_room(rect, RUBBLE.pick_random(), false, 0)


func _decorate_dead_ends():
	for dead_end in dead_ends:
		var roll := rng.randf()
		var decor: String
		if roll < 0.45:
			decor = "chest" if rng.randf() < 0.6 else "chest_open"
		elif roll < 0.85:
			decor = ["pot", "vase", "barrel", "crate"].pick_random()
		else:
			decor = ["rock_big", "pillar_ruin", "standing_stone"].pick_random()
		# Конец тупика может быть под кирпичной стеной — отступаем назад
		var cell: Vector2i = dead_end["cell"]
		var dir: Vector2i = dead_end["dir"]
		for back in 6:
			if _place_decor(decor, cell - dir * back, true):
				break


func _decorate_corridors():
	for cell in floor_cells:
		if cell_theme.has(cell) or not is_walkable_cell(cell):
			continue
		var roll := rng.randf()
		if roll < 0.025:
			_place_decor(RUBBLE.pick_random(), cell, false)
		elif roll < 0.04:
			_place_decor(GRASS.pick_random(), cell, false)


func _room_center_cell(rect: Rect2i) -> Vector2i:
	# Центр проходимой части комнаты (без кирпичной стены сверху)
	return Vector2i(rect.get_center().x, (rect.position.y + FACE_ROWS + rect.end.y) / 2)


# Случайная клетка внутри комнаты, не ближе wall_gap клеток к стенам
func _place_in_room(rect: Rect2i, decor: String, solid: bool, wall_gap: int) -> bool:
	var min_cell := Vector2i(rect.position.x + wall_gap, rect.position.y + FACE_ROWS + wall_gap)
	var max_cell := Vector2i(rect.end.x - 1 - wall_gap, rect.end.y - 1 - wall_gap)
	if min_cell.x > max_cell.x or min_cell.y > max_cell.y:
		return false
	for attempt in 12:
		var cell := Vector2i(
			rng.randi_range(min_cell.x, max_cell.x),
			rng.randi_range(min_cell.y, max_cell.y))
		if _place_decor(decor, cell, solid):
			return true
	return false


# Клетка у стены комнаты
func _place_along_wall(rect: Rect2i, decor: String, attempts_scale: int) -> bool:
	for attempt in 12 * attempts_scale:
		var cell: Vector2i
		match rng.randi() % 4:
			0: cell = Vector2i(rng.randi_range(rect.position.x, rect.end.x - 1), rect.position.y + FACE_ROWS)
			1: cell = Vector2i(rng.randi_range(rect.position.x, rect.end.x - 1), rect.end.y - 1)
			2: cell = Vector2i(rect.position.x, rng.randi_range(rect.position.y + FACE_ROWS, rect.end.y - 1))
			_: cell = Vector2i(rect.end.x - 1, rng.randi_range(rect.position.y + FACE_ROWS, rect.end.y - 1))
		if _place_decor(decor, cell, true):
			return true
	return false


# Сдвигает основание по горизонтали так, чтобы спрайт (вместе с тенью) не заезжал
# на стены ни в одном из рядов, которые он закрывает. Vector2.INF — не помещается
func _fit_between_walls(def: Dictionary, cell: Vector2i, base: Vector2) -> Vector2:
	var body: Rect2 = def["body"]
	var region: Rect2 = def["region"]
	var anchor_x := body.position.x + body.size.x / 2.0 - region.position.x
	var left_extent := anchor_x
	var right_extent := region.size.x - anchor_x
	if def["tex"] == "plants":   # растения бывают отражены — берём запас с обеих сторон
		left_extent = maxf(left_extent, right_extent)
		right_extent = left_extent

	var origin_x := ground_layer.global_position.x
	var min_x := -INF
	var max_x := INF
	var rows := ceili(minf(body.size.y, 40.0) / CELL_SIZE)
	for row in rows:
		var y := cell.y - row
		# Ближайшая стена слева и справа в этом ряду (кирпичная стена тоже считается)
		for dx in range(0, 6):
			var c := Vector2i(cell.x - dx, y)
			if not floor_cells.has(c) or (row == 0 and face_cells.has(c)):
				min_x = maxf(min_x, origin_x + (c.x + 1) * CELL_SIZE + left_extent + 1)
				break
		for dx in range(0, 6):
			var c := Vector2i(cell.x + dx, y)
			if not floor_cells.has(c) or (row == 0 and face_cells.has(c)):
				max_x = minf(max_x, origin_x + c.x * CELL_SIZE - right_extent - 1)
				break
	if min_x > max_x:
		return Vector2.INF
	return Vector2(clampf(base.x, min_x, max_x), base.y)


# Ставит декор так, чтобы его основание было в нижней части клетки
func _place_decor(decor: String, cell: Vector2i, solid: bool) -> bool:
	var def: Dictionary = DECOR[decor]
	var collide: Vector2 = def.get("collide", Vector2.ZERO)
	solid = solid and collide != Vector2.ZERO
	var base := cell_to_world(cell) + Vector2(0, CELL_SIZE / 2.0 - 2)
	# Спрайт шире клетки: сдвигаем его от стен, чтобы он целиком стоял на полу
	var shifted := _fit_between_walls(def, cell, base)
	if not shifted.is_finite():
		return false
	base = shifted

	var footprint: Array[Vector2i] = [cell]
	if solid:
		footprint = _footprint_cells(base, collide)
	for c in footprint:
		if not is_walkable_cell(c) or occupied_cells.has(c):
			return false
		if solid and (keep_clear.has(c) or Vector2(c - start_cell).length() < safe_radius):
			return false
	# Твёрдому декору нужна свободная клетка вокруг, чтобы он не перегородил проход
	if solid:
		for c in footprint:
			for dir in RING:
				if occupied_cells.has(c + dir) and blocked_cells.has(c + dir):
					return false
	# Спрайты не должны налезать друг на друга: проверяем клетки, которые объект
	# закрывает на экране (по ширине объекта и до 40 px вверх от основания)
	var body: Rect2 = def["body"]
	var visual := _footprint_cells(base, Vector2(body.size.x, minf(body.size.y, 40.0)))
	for c in visual:
		if occupied_cells.has(c):
			return false
	# Большим объектам (деревьям) — отступ побольше, чтобы кроны не сливались
	var spacing: int = def.get("spacing", 0)
	for dx in range(-spacing, spacing + 1):
		for dy in range(-spacing, spacing + 1):
			if blocked_cells.has(cell + Vector2i(dx, dy)):
				return false

	_spawn_decor(def, base, solid, collide)
	for c in visual:
		occupied_cells[c] = true
	for c in footprint:
		occupied_cells[c] = true
		if solid:
			blocked_cells[c] = true
	return true


func _footprint_cells(base: Vector2, collide: Vector2) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var top_left := world_to_cell(base + Vector2(-collide.x / 2.0, -collide.y))
	var bottom_right := world_to_cell(base + Vector2(collide.x / 2.0 - 0.01, -0.01))
	for x in range(top_left.x, bottom_right.x + 1):
		for y in range(top_left.y, bottom_right.y + 1):
			result.append(Vector2i(x, y))
	return result


func _spawn_decor(def: Dictionary, base: Vector2, solid: bool, collide: Vector2):
	# Твёрдые объекты сортируются по высоте вместе с персонажами (BackLayer),
	# проходимые лежат на нижнем слое и никогда не перекрывают игрока
	var back_layer = get_tree().get_first_node_in_group("BackLayer")
	var parent: Node = floor_decor
	# Высокие объекты (деревья, надгробия, колонны, ящики...) и отмеченные occluder
	# сортируются вместе с персонажами и становятся полупрозрачными, закрывая игрока
	var occluder: bool = def.get("occluder", false) or (def["body"] as Rect2).size.y >= tall_object_height
	if (solid or occluder) and back_layer != null:
		parent = back_layer

	var body: Rect2 = def["body"]
	var region: Rect2 = def["region"]
	var atlas := AtlasTexture.new()
	atlas.atlas = PROPS_TEXTURE if def["tex"] == "props" else PLANTS_TEXTURE
	atlas.region = region
	# Точка опоры — низ объекта по центру (без тени)
	var anchor := Vector2(body.position.x + body.size.x / 2.0, body.end.y) - region.position

	var node: Node2D
	if solid:
		var static_body := StaticBody2D.new()
		static_body.collision_layer = 1
		static_body.collision_mask = 0
		var shape := CollisionShape2D.new()
		var rect_shape := RectangleShape2D.new()
		rect_shape.size = collide
		shape.shape = rect_shape
		shape.position = Vector2(0, -collide.y / 2.0)
		static_body.add_child(shape)
		node = static_body
	else:
		node = Node2D.new()

	var sprite := Sprite2D.new()
	sprite.texture = atlas
	sprite.centered = false
	sprite.offset = -anchor
	if rng.randf() < 0.5 and def["tex"] == "plants":
		sprite.flip_h = true
		sprite.offset.x = anchor.x - region.size.x
	node.add_child(sprite)
	node.position = base
	parent.add_child.call_deferred(node)
	decor_nodes.append(node)
	if occluder:
		# Прямоугольник спрайта в мировых координатах (без тени по краям — с запасом не страшно)
		occluders.append({"node": node, "rect": Rect2(base + sprite.offset, region.size)})


# ---------------------------------------------------------------- навигация
# Поле путей к игроку строится алгоритмом Дейкстры с корзинами (алгоритм Дайала):
# шаг по прямой стоит 4, по диагонали 6, а вход в клетку рядом со стеной дороже.
# Поэтому пути идут по середине проходов, а не вдоль стен и не впритирку к углам.

const STEP_COST: Array[int] = [4, 6, 4, 6, 4, 6, 4, 6]   # порядок как в RING: прямые и диагонали
const WALL_PENALTY: Array[int] = [0, 10, 4, 1]          # доплата по расстоянию до стены: 1, 2, 3 клетки
const BUCKETS := 17                                     # больше максимальной цены шага (6 + 10)


func _build_nav():
	var min_cell := Vector2i(1 << 20, 1 << 20)
	var max_cell := -min_cell
	for cell in floor_cells:
		min_cell = Vector2i(mini(min_cell.x, cell.x), mini(min_cell.y, cell.y))
		max_cell = Vector2i(maxi(max_cell.x, cell.x), maxi(max_cell.y, cell.y))
	nav_origin = min_cell
	nav_size = max_cell - min_cell + Vector2i.ONE
	var total := nav_size.x * nav_size.y
	nav_walkable = PackedByteArray()
	nav_walkable.resize(total)
	nav_dist = PackedInt32Array()
	nav_dist.resize(total)
	nav_dist.fill(-1)
	nav_next = PackedInt32Array()
	nav_next.resize(total)
	nav_next.fill(-1)

	reachable_cells.clear()
	for cell in _flood_walkable(start_cell):
		nav_walkable[_nav_index(cell)] = 1
		reachable_cells.append(cell)

	# Соседи считаются один раз: в поиске пути остаются только операции с числами
	nav_neighbors = PackedInt32Array()
	nav_neighbors.resize(total * 8)
	nav_neighbors.fill(-1)
	for cell in reachable_cells:
		var base := _nav_index(cell) * 8
		for k in RING.size():
			var dir := RING[k]
			if not _nav_walkable(cell + dir):
				continue
			# По диагонали — только если не срезаем угол стены
			if dir.x != 0 and dir.y != 0:
				if not _nav_walkable(cell + Vector2i(dir.x, 0)) or not _nav_walkable(cell + Vector2i(0, dir.y)):
					continue
			nav_neighbors[base + k] = _nav_index(cell + dir)
	_build_wall_penalty(total)
	nav_target = NONE
	flow_cooldown = 0.0
	building = false


# Расстояние до ближайшей стены (в клетках, до 3) → доплата за вход в клетку
func _build_wall_penalty(total: int):
	var clearance := PackedByteArray()
	clearance.resize(total)
	var queue := PackedInt32Array()
	for cell in reachable_cells:
		for dir in RING:
			if not _nav_walkable(cell + dir):
				var index := _nav_index(cell)
				clearance[index] = 1
				queue.append(index)
				break
	var head := 0
	var width := nav_size.x
	while head < queue.size():
		var index := queue[head]
		head += 1
		var value := clearance[index]
		if value >= WALL_PENALTY.size() - 1:
			continue
		var cell := Vector2i(index % width, index / width) + nav_origin
		for dir in RING:
			var next_index := _nav_index(cell + dir)
			if next_index >= 0 and nav_walkable[next_index] == 1 and clearance[next_index] == 0:
				clearance[next_index] = value + 1
				queue.append(next_index)
	nav_penalty = PackedByteArray()
	nav_penalty.resize(total)
	for index in total:
		var value := clearance[index]
		nav_penalty[index] = WALL_PENALTY[value] if value < WALL_PENALTY.size() else 0


func _nav_index(cell: Vector2i) -> int:
	var local := cell - nav_origin
	if local.x < 0 or local.y < 0 or local.x >= nav_size.x or local.y >= nav_size.y:
		return -1
	return local.y * nav_size.x + local.x


func _nav_walkable(cell: Vector2i) -> bool:
	var index := _nav_index(cell)
	return index >= 0 and nav_walkable[index] == 1


func _world_index(world_pos: Vector2) -> int:
	return _nav_index(world_to_cell(world_pos))


func _index_to_world(index: int) -> Vector2:
	var width := nav_size.x
	return cell_to_world(Vector2i(index % width, index / width) + nav_origin)


# Полный пересчёт за один вызов (для отладки и тестов)
func _compute_flow(target: Vector2i):
	_start_flow_build(target)
	if building:
		_continue_flow_build(1 << 30)


# Начало пошагового пересчёта путей к клетке target
func _start_flow_build(target: Vector2i):
	nav_target = target
	var start := _nearest_nav_cell(target)
	if start < 0:
		return
	build_dist = nav_dist.duplicate()
	build_dist.fill(-1)
	build_next = nav_next.duplicate()
	build_next.fill(-1)
	build_buckets.clear()
	for i in BUCKETS:
		build_buckets.append([])
	build_dist[start] = 0
	build_buckets[0].append(start)
	build_cost = 0
	build_pending = 1
	building = true


# Обрабатывает не больше budget клеток; когда очередь кончилась — подменяет поле
func _continue_flow_build(budget: int):
	var dist := build_dist
	var next := build_next
	var neighbors := nav_neighbors
	var penalty := nav_penalty
	var buckets := build_buckets
	var cost := build_cost
	var pending := build_pending
	var processed := 0
	while pending > 0 and processed < budget:
		var bucket: Array = buckets[cost % BUCKETS]
		if bucket.is_empty():
			cost += 1
			continue
		var index: int = bucket.pop_back()
		pending -= 1
		if dist[index] != cost:
			continue   # устаревшая запись: клетку уже нашли дешевле
		processed += 1
		var base := index * 8
		for k in 8:
			var neighbor := neighbors[base + k]
			if neighbor < 0:
				continue
			var new_cost: int = cost + STEP_COST[k] + penalty[neighbor]
			if dist[neighbor] < 0 or new_cost < dist[neighbor]:
				dist[neighbor] = new_cost
				next[neighbor] = index
				buckets[new_cost % BUCKETS].append(neighbor)
				pending += 1
	build_dist = dist
	build_next = next
	build_cost = cost
	build_pending = pending
	if pending == 0:
		nav_dist = build_dist
		nav_next = build_next
		building = false
		dir_cache_version += 1   # пути поменялись — кеш направлений устарел


func _nearest_nav_cell(target: Vector2i) -> int:
	if _nav_walkable(target):
		return _nav_index(target)
	for radius in range(1, 4):
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				if _nav_walkable(target + Vector2i(dx, dy)):
					return _nav_index(target + Vector2i(dx, dy))
	return -1


# Направление к игроку в обход стен. from и target — центры тел (не ноги).
# Монстр идёт к самой дальней точке своего пути (до lookahead_cells клеток),
# до которой прямая свободна с учётом его ширины, — так он не виляет между клетками
# и не цепляет углы. При прямой видимости и небольшом расстоянии — прямо на игрока
func get_flow_direction(from: Vector2, target: Vector2) -> Vector2:
	var index := _world_index(from)
	if index < 0 or nav_walkable[index] == 0 or nav_dist[index] < 0:
		# Монстра вытолкнуло из проходимых клеток — сначала возвращаемся на них
		var near := _nearest_nav_cell(world_to_cell(from))
		if near >= 0 and near != index:
			return (_index_to_world(near) - from).normalized()
		return (target - from).normalized()
	_refresh_dir_cache(target)
	if dir_cache_stamp[index] != dir_cache_version:
		_compute_cell_direction(index, target)
	if dir_cache_direct[index] == 1 and from.distance_to(target) <= direct_chase_distance:
		return (target - from).normalized()
	var aim := dir_cache_aim[index]
	if aim < 0:
		return (target - from).normalized()
	return (_index_to_world(aim) - from).normalized()


# Кеш сбрасывается, когда игрок переходит в другую клетку
func _refresh_dir_cache(target: Vector2):
	var cell := world_to_cell(target)
	if cell != dir_cache_target_cell:
		dir_cache_target_cell = cell
		dir_cache_version += 1
	var count := nav_size.x * nav_size.y
	if dir_cache_stamp.size() != count:
		dir_cache_stamp.resize(count)
		dir_cache_stamp.fill(0)
		dir_cache_aim.resize(count)
		dir_cache_direct.resize(count)


# Расчёт для клетки от её центра: видно ли игрока и до какой клетки пути можно «срезать»
func _compute_cell_direction(index: int, target: Vector2):
	var center := _index_to_world(index)
	dir_cache_stamp[index] = dir_cache_version
	# небольшой запас к дальности, т.к. считаем от центра клетки, а не от самого монстра
	var direct := center.distance_to(target) <= direct_chase_distance + CELL_SIZE 		and _is_path_clear(center, target)
	dir_cache_direct[index] = 1 if direct else 0
	var aim := nav_next[index]
	if aim >= 0:
		var probe := aim
		for i in lookahead_cells:
			var further := nav_next[probe]
			if further < 0 or not _is_path_clear(center, _index_to_world(further)):
				break
			aim = further
			probe = further
	dir_cache_aim[index] = aim


# Свободна ли прямая для тела шириной 2 × agent_radius: проверяем среднюю линию и края
func _is_path_clear(a: Vector2, b: Vector2) -> bool:
	var delta := b - a
	var length := delta.length()
	if length < 1.0:
		return true
	var dir := delta / length
	var side := dir.orthogonal() * agent_radius
	var steps := ceili(length / 6.0)
	for i in steps + 1:
		var point := a + dir * (length * i / steps)
		# средняя линия и оба края — без временного массива, это горячий цикл
		if !_walkable_at(point) or !_walkable_at(point + side) or !_walkable_at(point - side):
			return false
	return true


func _walkable_at(world_pos: Vector2) -> bool:
	var cell_index := _world_index(world_pos)
	return cell_index >= 0 and nav_walkable[cell_index] != 0


# Примерное число клеток пути до игрока (-1 — недостижимо)
func get_path_distance(from: Vector2) -> int:
	var index := _nav_index(world_to_cell(from))
	if index < 0 or nav_dist[index] < 0:
		return -1
	return nav_dist[index] / STEP_COST[0]


# Случайная доступная точка на расстоянии от min_distance до max_distance от позиции.
# Сначала — случайные точки прямо в кольце (равномерно по площади): клетка пола там находится
# почти всегда. Раньше брались случайные клетки всей карты, и в кольцо попадала малая их доля:
# 20–30% попыток спавна пропадали, а у края карты — больше половины
func get_random_spawn_position(around: Vector2, min_distance: float, max_distance: float) -> Vector2:
	if reachable_cells.is_empty():
		return Vector2.INF
	var min_sq := min_distance * min_distance
	var max_sq := max_distance * max_distance
	for attempt in 40:
		var radius := sqrt(rng.randf_range(min_sq, max_sq))
		var cell := world_to_cell(around + Vector2.RIGHT.rotated(rng.randf() * TAU) * radius)
		if not _nav_walkable(cell):
			continue
		var pos := cell_to_world(cell)
		var distance_sq := pos.distance_squared_to(around)
		if distance_sq >= min_sq and distance_sq <= max_sq:
			return pos
	# В кольце мало пола (тупик у края карты) — перебираем все его клетки
	var candidates: Array[Vector2i] = []
	var corner_from := world_to_cell(around - Vector2.ONE * max_distance)
	var corner_to := world_to_cell(around + Vector2.ONE * max_distance)
	for y in range(corner_from.y, corner_to.y + 1):
		for x in range(corner_from.x, corner_to.x + 1):
			var cell := Vector2i(x, y)
			if not _nav_walkable(cell):
				continue
			var distance_sq := cell_to_world(cell).distance_squared_to(around)
			if distance_sq >= min_sq and distance_sq <= max_sq:
				candidates.append(cell)
	if candidates.is_empty():
		return Vector2.INF
	return cell_to_world(candidates[rng.randi() % candidates.size()])


# Карта не поворачивается и не масштабируется, поэтому перевод координат — простая арифметика
func world_to_cell(world_pos: Vector2) -> Vector2i:
	var local := world_pos - ground_layer.global_position
	return Vector2i(floori(local.x / CELL_SIZE), floori(local.y / CELL_SIZE))


func cell_to_world(cell: Vector2i) -> Vector2:
	return ground_layer.global_position + (Vector2(cell) + Vector2(0.5, 0.5)) * CELL_SIZE


# Точка в мировых координатах на свободной земле?
func is_inside_map(world_pos: Vector2) -> bool:
	return _nav_walkable(world_to_cell(world_pos))


const CIRCLE_PROBES := [
	Vector2(0, 0), Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1),
	Vector2(0.7071, 0.7071), Vector2(-0.7071, 0.7071), Vector2(0.7071, -0.7071), Vector2(-0.7071, -0.7071)]

# Помещается ли круг (тело монстра) на проходимых клетках: центр + 8 точек по краю.
# Горячая функция — всё посчитано на месте, без вызовов других функций
func is_circle_walkable(center: Vector2, radius: float) -> bool:
	var origin := ground_layer.global_position
	var w := nav_size.x
	var h := nav_size.y
	for d in CIRCLE_PROBES:
		var p: Vector2 = center + d * radius - origin
		var x := floori(p.x / CELL_SIZE) - nav_origin.x
		var y := floori(p.y / CELL_SIZE) - nav_origin.y
		if x < 0 or y < 0 or x >= w or y >= h or nav_walkable[y * w + x] != 1:
			return false
	return true


func _move_player_to_start():
	var player = get_tree().get_first_node_in_group("Player") as Node2D
	if player != null:
		player.global_position = cell_to_world(_room_center_cell(rooms[0]))
