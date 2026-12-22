extends RefCounted
# Основа для файлов tests/test_*.gd: проверки и узлы, которые убираются после теста.
# Проверка не прерывает тест — в отчёт попадают все несовпадения сразу

var tree: SceneTree
var errors: Array[String] = []
var in_before_all := false      # выставляет раннер: узлы из before_all живут до конца файла
var _nodes: Array[Node] = []        # убираются после каждого теста
var _suite_nodes: Array[Node] = []  # убираются после всех тестов файла


# Переопределяются в тестах при необходимости (можно с await)
func before_all():
	pass


func after_all():
	pass


func before_each():
	pass


func after_each():
	pass


# ---------------------------------------------------------------- проверки

func check(condition: bool, message: String) -> bool:
	if not condition:
		errors.append(message)
	return condition


func check_eq(actual, expected, message: String) -> bool:
	return check(_same(actual, expected), "%s: ожидалось %s, получено %s" % [message, str(expected), str(actual)])


# int и float сравниваются как числа, String и StringName — как текст
func _same(a, b) -> bool:
	var numbers := [TYPE_INT, TYPE_FLOAT]
	if typeof(a) in numbers and typeof(b) in numbers:
		return a == b
	if typeof(a) != typeof(b):
		return typeof(a) in [TYPE_STRING, TYPE_STRING_NAME] and typeof(b) in [TYPE_STRING, TYPE_STRING_NAME] and str(a) == str(b)
	return a == b


func check_near(actual: float, expected: float, message: String, tolerance := 0.0001) -> bool:
	return check(absf(actual - expected) <= tolerance,
		"%s: ожидалось %s, получено %s" % [message, str(expected), str(actual)])


# ---------------------------------------------------------------- сцена

# Узел кладётся в дерево и удаляется после теста (или после всех тестов файла, если добавлен в before_all)
func add_node(node: Node) -> Node:
	tree.root.add_child(node)
	(_suite_nodes if in_before_all else _nodes).append(node)
	return node


# Уровень игры целиком: карта, игрок, спавн. Становится текущей сценой
func add_level() -> Node:
	var level = add_node(load("res://levels/dungeon/level.tscn").instantiate())
	tree.current_scene = level
	await frames(3)   # спавнер стартует через кадр, карта уже построена
	return level


func frames(count := 1):
	for i in count:
		await tree.process_frame


# Ждём, пока условие не станет верным, но не дольше timeout секунд. Возвращает, дождались ли
func wait_until(condition: Callable, timeout := 3.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await tree.process_frame
	return true


func cleanup(whole_suite := false):
	var nodes := _nodes + _suite_nodes if whole_suite else _nodes
	for node in nodes:
		if is_instance_valid(node):
			node.queue_free()
	_nodes.clear()
	if whole_suite:
		_suite_nodes.clear()
	tree.paused = false
	Engine.time_scale = 1.0
	# Музыку уровня включает сам уровень, а играет её автозагрузка — выключаем
	var music := tree.root.get_node_or_null("Music")
	if music != null and whole_suite:
		music.stop(0.0)
	await frames(3)
