extends Resource
class_name WaveTable
# Таблица волн на весь забег: по строке (SpawnWave) на каждую смену темпа или состава.
# Порядок строк в инспекторе не важен — волны сортируются по времени начала

@export var waves: Array[SpawnWave] = []


func get_sorted_waves() -> Array[SpawnWave]:
	var sorted := waves.filter(func(wave): return wave != null)
	sorted.sort_custom(func(a, b): return a.get_start_time() < b.get_start_time())
	var result: Array[SpawnWave] = []
	result.assign(sorted)
	return result
