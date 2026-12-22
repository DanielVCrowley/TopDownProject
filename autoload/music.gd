extends Node
# Фоновая музыка (автозагрузка Music). Два проигрывателя на шине Music: новый трек
# плавно нарастает, старый в это же время затихает. Музыка живёт вне сцен, поэтому
# не обрывается при перезапуске уровня и играет на паузе и в замедлении.
#
#   Music.play(stream, fade)          — сменить трек (тот же трек продолжает играть)
#   Music.play(stream, fade, true)    — вернуться к треку с места, где он остановился
#   Music.stop(fade)                  — плавно выключить

@export_range(0.0, 1.0) var volume := 0.7   # громкость музыки на шине Music

var players: Array[AudioStreamPlayer] = []
var active := 0
var tweens := {}            # проигрыватель -> его твин громкости
var resume_positions := {}  # трек -> где он остановился, сек


func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.bus = &"Music"
		player.volume_linear = 0.0
		add_child(player)
		players.append(player)


# Выход из игры: иначе играющий трек остаётся в памяти до самого конца и Godot
# пишет при закрытии «resources still in use»
func _exit_tree():
	for player in players:
		player.stop()
		player.stream = null
	resume_positions.clear()


func play(stream: AudioStream, fade := 1.0, resume := false):
	if stream == null:
		stop(fade)
		return
	var current := players[active]
	if current.playing and current.stream == stream:
		_fade(current, volume, fade)   # тот же трек: если он затихал, возвращаем громкость
		return
	_set_loop(stream)
	var next_index := 1 - active
	var next := players[next_index]
	_remember_position(next)
	next.stream = stream
	next.volume_linear = 0.0
	next.play(resume_positions.get(stream, 0.0) if resume else 0.0)
	_fade(next, volume, fade)
	_fade(current, 0.0, fade, true)
	active = next_index


func stop(fade := 1.0):
	for player in players:
		if player.playing:
			_fade(player, 0.0, fade, true)


func _fade(player: AudioStreamPlayer, to: float, duration: float, stop_after := false):
	var old: Tween = tweens.get(player)
	if old != null and old.is_valid():
		old.kill()
	var tween := create_tween().set_ignore_time_scale()
	tween.tween_property(player, "volume_linear", to, maxf(duration, 0.01))
	if stop_after:
		tween.tween_callback(func():
			_remember_position(player)
			player.stop())
	tweens[player] = tween


func _remember_position(player: AudioStreamPlayer):
	if player.playing and player.stream != null:
		resume_positions[player.stream] = player.get_playback_position()


# Музыка в игре всегда по кругу
func _set_loop(stream: AudioStream):
	if stream is AudioStreamOggVorbis or stream is AudioStreamMP3:
		stream.loop = true
