extends Node

class_name ExpirienceManager

signal level_up(current_lvl)
signal expirience_update(current_expirience:float, target_expirience: float)

var current_expirience = 0 
var target_expirience = 1
var target_after_lvlup = 5
var current_lvl = 1


func _ready():
	Global.expirience_collected.connect(on_exp_potion_collected)


func on_exp_potion_collected(expirience):
	current_expirience = min(current_expirience + expirience,target_expirience)
	expirience_update.emit(current_expirience,target_expirience)
	
	if current_expirience == target_expirience:
		current_lvl += 1
		current_expirience = 0
		target_expirience += target_after_lvlup
		expirience_update.emit(current_expirience,target_expirience)
		level_up.emit(current_lvl)
