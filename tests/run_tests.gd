extends SceneTree
# Автотесты логики. Запуск из папки проекта одной командой:
#   godot --headless --path . -s res://tests/run_tests.gd
# Только часть файлов — по кусочку имени, например только тесты улучшений:
#   godot --headless --path . -s res://tests/run_tests.gd -- upgrade
# Второй кусочек отбирает тесты внутри файлов:
#   godot --headless --path . -s res://tests/run_tests.gd -- upgrade pause
#
# Тест — метод test_* в файле tests/test_*.gd, наследнике tests/test_case.gd.
# Файлы и методы идут по алфавиту. Код возврата 0 — всё прошло, 1 — есть упавшие
# (пригодится для CI). Автозагрузки (Global, Music) в тестах уже работают

const TESTS_DIR := "res://tests"


func _initialize():
	run()


func run():
	# Первый кадр: дерево и автозагрузки готовы, узлы получают _ready
	await process_frame
	var args := OS.get_cmdline_user_args()
	var filter: String = args[0] if args.size() > 0 else ""
	var method_filter: String = args[1] if args.size() > 1 else ""

	var started := Time.get_ticks_msec()
	var total := 0
	var failed: Array[String] = []
	for file in get_test_files(filter):
		var script = load(TESTS_DIR.path_join(file))
		if script == null:
			failed.append("%s: не загрузился" % file)
			continue
		var suite = script.new()
		suite.tree = self
		print("\n%s" % file)
		suite.in_before_all = true
		await suite.before_all()
		suite.in_before_all = false
		for method in get_test_methods(suite, method_filter):
			total += 1
			suite.errors.clear()
			var test_started := Time.get_ticks_msec()
			await suite.before_each()
			await suite.call(method)
			await suite.after_each()
			await suite.cleanup()
			var ms := Time.get_ticks_msec() - test_started
			if suite.errors.is_empty():
				print("  ok    %s  (%d ms)" % [method, ms])
			else:
				print("  FAIL  %s" % method)
				for error in suite.errors:
					print("        - %s" % error)
				failed.append("%s :: %s" % [file, method])
		await suite.after_all()
		await suite.cleanup(true)
		suite = null   # иначе последний файл со своими ресурсами доживает до выхода

	print("\n%d tests, %d failed, %.1f s" % [total, failed.size(), (Time.get_ticks_msec() - started) / 1000.0])
	for name in failed:
		print("  FAILED: %s" % name)
	quit(1 if not failed.is_empty() or total == 0 else 0)


func get_test_files(filter: String) -> Array[String]:
	var files: Array[String] = []
	for file in DirAccess.get_files_at(TESTS_DIR):
		if file.begins_with("test_") and file.ends_with(".gd") and file != "test_case.gd" and (filter == "" or filter in file):
			files.append(file)
	files.sort()
	return files


func get_test_methods(suite: Object, filter: String) -> Array[String]:
	var methods: Array[String] = []
	for method in suite.get_method_list():
		var name: String = method["name"]
		if name.begins_with("test_") and (filter == "" or filter in name) and not name in methods:
			methods.append(name)
	methods.sort()
	return methods
