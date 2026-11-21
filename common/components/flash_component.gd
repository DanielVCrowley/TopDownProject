extends Node

@export var health_companent: HealthComponent
@export var sprite: AnimatedSprite2D
@export var flash_material: ShaderMaterial

var flash_tween: Tween

func _ready():
	health_companent.health_changed.connect(on_health_changed)
	sprite.material = flash_material


func on_health_changed():
	if flash_tween != null && flash_tween.is_valid():
		flash_tween.kill()
	(sprite.material as ShaderMaterial).set_shader_parameter("percent", 1.0)
	flash_tween = create_tween()
	flash_tween.tween_method(
	func(v): (sprite.material as ShaderMaterial).set_shader_parameter("percent", v),
	1.0,
	0.0,
	0.25
)
	
	#flash_tween.tween_property(sprite.material, "percent", 0.0, 0.25)
	#.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
