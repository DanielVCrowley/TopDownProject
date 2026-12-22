extends CharacterBody2D
# Игрок. При уроне коротко играет Hurt. Смерть — не мгновенный Game Over:
# время замедляется, играет анимация Death, тело немного лежит, и только потом
# приходит death_finished — по нему уровень показывает экран конца забега.
# Пока игрок умирает, его уже нет в группе «Player»: монстры, оружие, спавн
# и бутылки опыта его не находят, а сам он не двигается и урона не получает

signal death_finished

@onready var health_companent = $HealthCompanent
@onready var grace_period = $GracePeriod
@onready var progress_bar = $ProgressBar
@onready var abillity_manager = $AbillityManager
@onready var animated_sprite_2d = $AnimatedSprite2D
@onready var movement_component = $MovementComponent
@onready var stamina_bar = $StaminaBar

@export var sprint_multiplier = 1.6
@export var max_stamina = 100.0
@export var stamina_drain = 34.0   # расход в секунду при ускорении
@export var stamina_regen = 20.0   # восстановление в секунду

@export_group("Рывок")
@export var dash_speed_multiplier = 3.5
@export var dash_duration = 0.18
@export var dash_stamina_cost = 40.0      # фиксированная цена рывка: 100 выносливости — 2 рывка, 160 (6 ур. Move Speed) — 4
@export var dash_regen_delay = 0.5        # пауза восстановления, если рывок опустошил выносливость
@export var dash_ghost_interval = 0.035   # как часто оставлять послеобраз
@export var dash_ghost_lifetime = 0.25
@export var dash_cooldown = 0.5          # задержка после окончания рывка до следующего

@export_group("Урон и смерть")
@export var hurt_animation_speed = 1.5   # Hurt — 4 кадра по 8 к/с: с ускорением 1.5 — треть секунды
@export var death_time_scale = 0.3       # во сколько раз замедляется время, пока игрок умирает
@export var death_animation_time = 1.2   # сколько реальных секунд идёт анимация Death
@export var death_linger = 0.6           # сколько реальных секунд тело лежит до экрана Game Over

var base_max_health = 0.0
var base_hp_regen = 0.0
var base_damage_resistance = 0.0
var base_speed = 0
var base_max_stamina = 0.0
var base_stamina_regen = 0.0
var colliding_hitboxes: Array[Area2D] = []  # хитбоксы врагов, касающихся игрока
var stamina = 0.0
var is_exhausted = false   # выносливость кончилась: нужно отпустить кнопку
var stamina_regen_delay_left = 0.0
var dash_direction = Vector2.ZERO
var dash_time_left = 0.0
var dash_ghost_time_left = 0.0
var dash_cooldown_left = 0.0
var base_sprite_scale = Vector2.ONE
var hurt_time_left = 0.0   # пока идёт Hurt, Run и Idle её не перебивают
var is_dead = false

func _ready():
	base_speed = movement_component.max_speed
	base_max_health = health_companent.max_health
	base_hp_regen = health_companent.max_health_regen
	base_damage_resistance = health_companent.damage_resistance
	base_max_stamina = max_stamina
	base_stamina_regen = stamina_regen
	base_sprite_scale = animated_sprite_2d.scale.abs()
	stamina = max_stamina
	health_companent.died.connect(on_died)
	health_companent.health_changed.connect(on_health_changed)
	Global.abillity_upgrade_added.connect(on_abillity_upgrade_added)
	health_update()
	

func _process(delta):
	if is_dead:
		return
	hurt_time_left = max(hurt_time_left - delta, 0.0)
	dash_cooldown_left = max(dash_cooldown_left - delta, 0.0)
	if dash_time_left <= 0.0:
		check_dash_input()
	if dash_time_left > 0.0:
		update_dash(delta)
		return

	var direction = movement_vector().normalized()
	if update_sprint(direction != Vector2.ZERO, delta):
		velocity = movement_component.accelerate_to_direction(direction * sprint_multiplier)
	else:
		velocity = movement_component.accelerate_to_direction(direction)

	move_and_slide()
	
	if hurt_time_left > 0.0:
		pass
	elif direction.x != 0 || direction.y != 0:
		animated_sprite_2d.play("Run")
	else:
		animated_sprite_2d.play("Idle")
		
	var face_sign = sign(direction.x)
	if face_sign != 0:
		if face_sign < 0:
			animated_sprite_2d.scale.x = -base_sprite_scale.x
		else:
			animated_sprite_2d.scale.x = base_sprite_scale.x
	

func movement_vector():
	var movement_x = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	var movement_y = Input.get_action_strength("move_down") - Input.get_action_strength("move_up")
	return Vector2(movement_x,movement_y)


func update_sprint(is_moving, delta):
	var is_pressed = Input.is_action_pressed("sprint")
	if !is_pressed:
		is_exhausted = false

	stamina_regen_delay_left = max(stamina_regen_delay_left - delta, 0.0)
	var is_sprinting = is_pressed && is_moving && !is_exhausted
	if is_sprinting:
		stamina = max(stamina - stamina_drain * delta, 0.0)
		is_exhausted = stamina == 0.0
	elif stamina_regen_delay_left == 0.0:
		stamina = min(stamina + stamina_regen * delta, max_stamina)

	update_stamina_bar()
	return is_sprinting


func update_stamina_bar():
	stamina_bar.value = stamina / max_stamina
	stamina_bar.visible = stamina < max_stamina


func check_dash_input():
	# Рывок только если хватает выносливости на полную цену
	if Input.is_action_just_pressed("dash") && stamina >= dash_stamina_cost && dash_cooldown_left <= 0.0:
		start_dash()


func start_dash():
	# Рывок идёт по направлению движения; если стоим — туда, куда смотрит персонаж
	dash_direction = movement_vector().normalized()
	if dash_direction == Vector2.ZERO:
		dash_direction = Vector2(sign(animated_sprite_2d.scale.x), 0)
	dash_time_left = dash_duration
	dash_ghost_time_left = 0.0

	stamina = max(stamina - dash_stamina_cost, 0.0)
	if stamina == 0.0:
		is_exhausted = true
		stamina_regen_delay_left = dash_regen_delay
	update_stamina_bar()

	if dash_direction.x != 0:
		animated_sprite_2d.scale.x = base_sprite_scale.x * sign(dash_direction.x)
	hurt_time_left = 0.0
	animated_sprite_2d.play("Dash")


func update_dash(delta):
	dash_time_left -= delta
	velocity = dash_direction * movement_component.max_speed * dash_speed_multiplier
	move_and_slide()

	dash_ghost_time_left -= delta
	if dash_ghost_time_left <= 0.0:
		dash_ghost_time_left = dash_ghost_interval
		spawn_dash_ghost()

	# Наклон и растяжение нарастают к середине рывка и спадают к концу
	var pulse = sin(PI * clamp(1.0 - dash_time_left / dash_duration, 0.0, 1.0))
	var stretch = pulse * 0.25 * (abs(dash_direction.x) - abs(dash_direction.y))
	animated_sprite_2d.rotation = dash_direction.x * pulse * 0.35
	animated_sprite_2d.scale = base_sprite_scale * Vector2(
		sign(animated_sprite_2d.scale.x) * (1.0 + stretch),
		1.0 - stretch
	)

	if dash_time_left <= 0.0:
		end_dash()


func end_dash():
	dash_cooldown_left = dash_cooldown
	# Пока идёт задержка между рывками, выносливость не восстанавливается —
	# так число рывков подряд ровно равно запасу / цене
	stamina_regen_delay_left = max(stamina_regen_delay_left, dash_cooldown)
	# Передаём скорость рывка компоненту, чтобы персонаж плавно затормозил
	movement_component.current_velocity = velocity
	animated_sprite_2d.rotation = 0.0
	animated_sprite_2d.scale = base_sprite_scale * Vector2(sign(animated_sprite_2d.scale.x), 1.0)
	# Враг мог остаться вплотную: новых сигналов столкновения уже не будет
	check_if_damaged()


func spawn_dash_ghost():
	var ghost = Sprite2D.new()
	ghost.texture = animated_sprite_2d.sprite_frames.get_frame_texture(
		animated_sprite_2d.animation, animated_sprite_2d.frame
	)
	ghost.modulate = Color(0.55, 0.8, 1.0, 0.7)
	get_tree().get_first_node_in_group("BackLayer").add_child(ghost)
	ghost.global_transform = animated_sprite_2d.global_transform

	var tween = ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, dash_ghost_lifetime)
	tween.tween_callback(ghost.queue_free)


func check_if_damaged():
	if is_dead || !grace_period.is_stopped() || dash_time_left > 0.0:
		return
	var damage = get_contact_damage()
	if damage <= 0.0:
		return
	health_companent.damage_get(damage)
	grace_period.start()


# Урон от самого сильного из касающихся врагов
func get_contact_damage() -> float:
	var damage = 0.0
	for hitbox in colliding_hitboxes:
		if !is_instance_valid(hitbox):
			continue
		var enemy = hitbox.get_parent()
		var enemy_damage = enemy.get_damage() if enemy.has_method("get_damage") else 1.0
		damage = max(damage, enemy_damage)
	return damage
	

func health_update():
	progress_bar.animate_to(health_companent.get_health_value())   # плавно, со «следом» при потере
	

func _on_player_hurt_box_area_entered(area):
	colliding_hitboxes.append(area)
	check_if_damaged()


func _on_player_hurt_box_area_exited(area):
	colliding_hitboxes.erase(area)
	

func on_health_changed():
	Global.player_damaged.emit()
	health_update()
	# Смертельный удар Hurt не играет — сразу начнётся Death
	if !is_dead && dash_time_left <= 0.0 && health_companent.current_health > 0.0:
		play_hurt()


func play_hurt():
	var frames = animated_sprite_2d.sprite_frames
	animated_sprite_2d.play("Hurt", hurt_animation_speed)
	hurt_time_left = frames.get_frame_count("Hurt") / maxf(frames.get_animation_speed("Hurt") * hurt_animation_speed, 0.001)


func on_died():
	if is_dead:
		return
	is_dead = true
	remove_from_group("Player")
	velocity = Vector2.ZERO
	colliding_hitboxes.clear()
	grace_period.stop()
	$HealthRegenerationTimer.stop()
	$PlayerHurtBox.set_deferred("monitoring", false)
	$PickupArea.set_deferred("monitorable", false)
	abillity_manager.process_mode = Node.PROCESS_MODE_DISABLED   # оружие перестаёт стрелять
	stamina_bar.visible = false
	# Рывок мог оборваться на середине — возвращаем спрайту обычный вид
	dash_time_left = 0.0
	animated_sprite_2d.rotation = 0.0
	animated_sprite_2d.scale = base_sprite_scale * Vector2(sign(animated_sprite_2d.scale.x), 1.0)
	play_death()


# Замедление, анимация Death и пауза над телом; всё считается в реальных секундах
func play_death():
	Engine.time_scale = death_time_scale
	var frames = animated_sprite_2d.sprite_frames
	var length = frames.get_frame_count("Death") / maxf(frames.get_animation_speed("Death"), 0.001)
	# В замедленном времени анимация шла бы дольше — подгоняем скорость под death_animation_time
	animated_sprite_2d.play("Death", length / (death_animation_time * death_time_scale))
	await get_tree().create_timer(death_animation_time + death_linger, true, false, true).timeout
	Engine.time_scale = 1.0
	death_finished.emit()
	

func _on_grace_period_timeout():
	check_if_damaged()
	

func on_abillity_upgrade_added(upgrade: AbillityUpgrade, current_upgrades: Dictionary):
	if upgrade is NewAbillity:
		var new_abillity = upgrade as NewAbillity
		abillity_manager.add_child(new_abillity.new_abillity_scene.instantiate())
	if not upgrade.stat_effects.is_empty():
		apply_stat_effects(current_upgrades)


# Характеристики считаются заново от базовых по эффектам всех взятых улучшений
# (StatEffect в .tres), поэтому порядок и количество улучшений не важны
func apply_stat_effects(current_upgrades: Dictionary):
	var bonuses := StatEffect.collect(current_upgrades)
	movement_component.max_speed = StatEffect.apply(base_speed, bonuses[StatEffect.Stat.MOVE_SPEED])

	var new_max_stamina := StatEffect.apply(base_max_stamina, bonuses[StatEffect.Stat.MAX_STAMINA])
	stamina += new_max_stamina - max_stamina   # прибавка к запасу сразу доступна
	max_stamina = new_max_stamina
	stamina_regen = StatEffect.apply(base_stamina_regen, bonuses[StatEffect.Stat.STAMINA_REGEN])
	update_stamina_bar()

	var new_max_health := StatEffect.apply(base_max_health, bonuses[StatEffect.Stat.MAX_HEALTH])
	health_companent.current_health += new_max_health - health_companent.max_health   # прибавка к HP сразу доступна
	health_companent.max_health = new_max_health
	health_companent.max_health_regen = StatEffect.apply(base_hp_regen, bonuses[StatEffect.Stat.HEALTH_REGEN])
	health_companent.damage_resistance = StatEffect.apply(base_damage_resistance, bonuses[StatEffect.Stat.DAMAGE_RESISTANCE])
	health_update()
	

# Здоровье растёт, но не выше максимума. При нуле не лечим: проверка смерти
# отложена до конца кадра, и тик регенерации успел бы «воскресить» игрока
func _on_health_regeneration_timer_timeout():
	var health = health_companent
	if health.current_health <= 0.0 or health.current_health >= health.max_health:
		return
	health.current_health = minf(health.current_health + health.max_health_regen, health.max_health)
	progress_bar.animate_to(health.get_health_value())

