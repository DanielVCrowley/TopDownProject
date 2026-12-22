extends Node
# Забег. Связывает части уровня, которые не знают друг о друге:
#   смерть игрока — забег сразу заканчивается (время, опыт, статистика, пауза по Esc),
#                   а Game Over появляется, когда доиграет анимация смерти;
#   музыка — тема забега, на бою с мини-боссом — его тема, после победы над ним — снова тема забега

@export var end_screen_scene: PackedScene

@export_group("Музыка")
@export var run_music: AudioStream
@export var boss_music: AudioStream
@export var music_fade := 1.5   # длительность перехода между треками, сек

@onready var player = %Player
@onready var arena_time_manager: ArenaTimeManager = $ArenaTimeManager
@onready var experience_manager: ExpirienceManager = $Expirience_manager
@onready var run_stats: RunStats = $RunStats
@onready var pause_menu = $PauseMenu


func _ready():
	Engine.time_scale = 1.0   # на всякий случай: замедление смерти не должно пережить перезапуск
	player.health_companent.died.connect(on_player_died)
	player.death_finished.connect(on_player_death_finished)
	Global.boss_fight_started.connect(on_boss_fight_started)
	Global.boss_fight_ended.connect(on_boss_fight_ended)
	Music.play(run_music, music_fade)
	UiFx.screen_fade(self, 1.0, 0.0, 0.5)   # уровень плавно проявляется (и после «Restart»)


func on_player_died():
	arena_time_manager.stop()   # победа по таймеру больше не наступит
	experience_manager.stop()   # долетевшие бутылки не откроют экран улучшений
	run_stats.finish()
	pause_menu.process_mode = Node.PROCESS_MODE_DISABLED   # Esc не прервёт анимацию смерти
	Music.stop(death_music_fade())


func on_player_death_finished():
	var end_screen_instance = end_screen_scene.instantiate() as EndScreen
	add_child(end_screen_instance)


func death_music_fade() -> float:
	return player.death_animation_time + player.death_linger


func on_boss_fight_started(_boss: Node):
	if boss_music != null:
		Music.play(boss_music, music_fade)


func on_boss_fight_ended(_boss: Node):
	if boss_music != null and not player.is_dead:
		Music.play(run_music, music_fade * 1.5, true)
