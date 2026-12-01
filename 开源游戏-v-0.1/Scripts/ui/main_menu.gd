extends Control


func _ready() -> void:
	GameAudio.stop_music(0.35)
	%Start.grab_focus()


func _start_battle() -> void:
	get_tree().change_scene_to_file("res://Scenes/battle.tscn")


func _quit() -> void:
	get_tree().quit()
