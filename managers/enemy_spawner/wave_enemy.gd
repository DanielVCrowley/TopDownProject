extends Resource
class_name WaveEnemy
# Монстр в составе волны: какая сцена и с каким весом выпадает при обычном спавне.
# Вес относительный: глаз 30 и скелет 70 — скелет появляется в 70% случаев

@export var scene: PackedScene
@export_range(0, 100) var weight := 10
