extends Node


signal player_damaged()
signal expirience_collected(expirience)
signal abillity_upgrade_added(upgrade: AbillityUpgrade, current_upgrades: Dictionary)

# Статистика забега (RunStats): урон по монстрам с меткой оружия и убийства.
# Шлёт HealthComponent монстра; source — &"sword", &"axe", &"fireball"
signal enemy_damaged(amount: float, source: StringName)
signal enemy_killed(enemy: Node)

# Бой с мини-боссом: уровень переключает музыку на тему босса и обратно
signal boss_fight_started(boss: Node)
signal boss_fight_ended(boss: Node)
