extends Node3D


func _ready() -> void:
	print("Playhouse TV Godot Ready")
	if "--smoke-exit" in OS.get_cmdline_user_args():
		get_tree().quit(0)
