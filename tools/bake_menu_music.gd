extends SceneTree
## Bakes the menu music (MenuMusic.render) to MenuMusic.PATH.
## Run: godot --headless -s tools/bake_menu_music.gd, then godot --headless --import.


func _init() -> void:
	var stream := MenuMusic.render()
	var error := stream.save_to_wav(ProjectSettings.globalize_path(MenuMusic.PATH))
	print("baked %s: %.2f s (%s)" % [MenuMusic.PATH, stream.data.size() / 2.0 / MenuMusic.RATE, error_string(error)])
	quit(0 if error == OK else 1)
