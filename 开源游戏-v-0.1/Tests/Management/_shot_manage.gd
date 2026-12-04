extends SceneTree

const SCENE := preload("res://Scenes/Management/management_demo.tscn")


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var view := SCENE.instantiate()
	root.add_child(view)
	for i in range(40):
		await process_frame
	var light: Node = view.get_node("Management/Sheet/StatusPanel/Status/Light")
	var art: Node = light.get_node("LightArt")
	# 触发一次换档，让光环动起来
	art.call("show_tier", "bright")
	for i in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://manage_shot.png")
	print("SHOT ok")
	quit(0)