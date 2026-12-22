extends "res://tests/test_case.gd"
# Связность подземелья: от старта можно дойти до каждой комнаты и каждой свободной клетки,
# монстры появляются только там, откуда дойдут до игрока. Карты с фиксированными сидами,
# чтобы упавший тест можно было повторить

const MAP_SCENE := "res://levels/dungeon/map_generator.tscn"
const SEEDS := [3, 7, 12, 19]


func make_map(map_seed: int) -> Node2D:
	var map = load(MAP_SCENE).instantiate()
	map.map_seed = map_seed
	add_node(map)   # карта строится в _ready
	return map


# Декор добавляется на карту отложенно (call_deferred) — удаляем её через кадр, вместе с ним
func free_map(map: Node):
	map.queue_free()
	await frames(1)


func reachable_set(map) -> Dictionary:
	var result := {}
	for cell in map.reachable_cells:
		result[cell] = true
	return result


func test_every_room_and_free_cell_is_reachable():
	for map_seed in SEEDS:
		var map := make_map(map_seed)
		var reachable := reachable_set(map)
		check(reachable.has(map.start_cell), "сид %d: старт на проходимой клетке" % map_seed)
		check(map.rooms.size() >= 2, "сид %d: на карте несколько комнат" % map_seed)
		for i in map.rooms.size():
			var room: Rect2i = map.rooms[i]
			var room_reachable := false
			for x in range(room.position.x, room.end.x):
				for y in range(room.position.y, room.end.y):
					if reachable.has(Vector2i(x, y)):
						room_reachable = true
						break
				if room_reachable:
					break
			check(room_reachable, "сид %d: комната %d (%s) достижима" % [map_seed, i, map.room_themes[i]])
		# Свободная клетка, до которой не дойти, — это карман, отрезанный декором или стенами
		var isolated := 0
		for cell in map.floor_cells:
			if map.is_walkable_cell(cell) and not reachable.has(cell):
				isolated += 1
		check_eq(isolated, 0, "сид %d: отрезанных свободных клеток" % map_seed)
		await free_map(map)


func test_spawn_points_are_reachable_and_in_ring():
	var map := make_map(SEEDS[0])
	var reachable := reachable_set(map)
	var center: Vector2 = map.cell_to_world(map.start_cell)
	var found := 0
	for i in 40:
		var point: Vector2 = map.get_random_spawn_position(center, 480.0, 620.0)
		if not point.is_finite():
			continue
		found += 1
		var distance := point.distance_to(center)
		check(distance >= 480.0 and distance <= 620.0, "точка спавна на расстоянии %.0f px — вне кольца 480–620" % distance)
		check(reachable.has(map.world_to_cell(point)), "точка спавна %s на недостижимой клетке" % str(point))
	check(found >= 30, "точку спавна нашли в %d попытках из 40" % found)


func test_same_seed_gives_same_layout():
	var first := make_map(SEEDS[1])
	var rooms_a: Array = first.rooms.duplicate()
	var floor_a: int = first.floor_cells.size()
	await free_map(first)
	var second := make_map(SEEDS[1])
	check_eq(str(second.rooms), str(rooms_a), "комнаты при одном сиде")
	check_eq(second.floor_cells.size(), floor_a, "число клеток пола при одном сиде")
