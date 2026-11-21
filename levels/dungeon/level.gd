extends Node

@export var end_screen_scene: PackedScene

@onready var player = %Player


func _ready():
	player.health_companent.died.connect(on_died)
	UiFx.screen_fade(self, 1.0, 0.0, 0.5)   # уровень плавно проявляется (и после «Restart»)


func on_died():
	var end_screen_instance = end_screen_scene.instantiate() as EndScreen
	add_child(end_screen_instance)
