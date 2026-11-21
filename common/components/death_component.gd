extends Node2D
class_name DeathComp

# Если монстры умирают пачкой (например, от огненного шара), звук играет один раз,
# а не складывается в один громкий
const DEATH_SOUND_COOLDOWN_MSEC := 150
static var _last_death_sound_msec := 0

@onready var gpu_particles_2d = %GPUParticles2D
@onready var sprite_offset = $SpriteOffset

func _ready():
	var now := Time.get_ticks_msec()
	if now - _last_death_sound_msec >= DEATH_SOUND_COOLDOWN_MSEC:
		_last_death_sound_msec = now
		$HitSoundComponent.play()
