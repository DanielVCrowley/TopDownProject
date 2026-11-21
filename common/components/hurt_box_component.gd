extends Area2D

class_name HurtBoxComponent

const HIT_SOUND_COOLDOWN_MSEC := 100
static var _last_hit_sound_msec := 0

@export var health_component: HealthComponent
@export var hit_sound_component: AudioStreamPlayer2D

func _on_area_entered(area: Area2D):
	if not area is HitBoxComponent:
		return
	
	if health_component == null:
		return
	
	var hit_box_component = area as HitBoxComponent
	take_hit(hit_box_component.damage)


# Урон с звуком попадания — для атак, которые бьют напрямую, без своего хитбокса
func take_hit(damage: float):
	if health_component == null:
		return
	health_component.damage_get(damage)
	_play_hit_sound()

func _play_hit_sound():
	if hit_sound_component == null:
		return
	var now := Time.get_ticks_msec()
	if now - _last_hit_sound_msec < HIT_SOUND_COOLDOWN_MSEC:
		return
	_last_hit_sound_msec = now
	hit_sound_component.play()
