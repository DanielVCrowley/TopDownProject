extends VisibleOnScreenNotifier2D
class_name OffscreenOptimizer
# Оптимизация для монстров: пока монстр за экраном, его анимация стоит.
# Столкновения не трогаем: если их выключать, монстры за экраном слипаются в кучу,
# а при появлении на экране резко расталкиваются и вылетают за стены.
# Вешается дочерним узлом на тело монстра; rect задаёт, что считается «на экране»
# (с запасом вокруг спрайта, чтобы переключение не было заметно у края).

@export var sprite: AnimatedSprite2D

var on_screen := true
var active_speed_scale := 1.0   # скорость анимации на экране (у сильного скелета она выше)


func _ready():
	screen_entered.connect(set_on_screen.bind(true))
	screen_exited.connect(set_on_screen.bind(false))
	_init_state.call_deferred()


func _init_state():
	if sprite != null:
		active_speed_scale = sprite.speed_scale
	set_on_screen(is_on_screen())


func set_on_screen(value: bool):
	on_screen = value
	if sprite != null:
		sprite.speed_scale = active_speed_scale if on_screen else 0.0
