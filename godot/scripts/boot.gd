extends Node
## Picks which build to run.
##
## The stealth slice (Phase 1: Infiltration to Factory Core) is the game now,
## in portrait. The earlier landscape runner — halls, crossings, shafts — is
## still here and still playable: add ?runner to the page URL, or pass
## `-- --runner` on the command line. ?shaft (`-- --shaft`) starts the stealth
## slice on the ledge into the core shaft instead of at the first hall.

func _ready() -> void:
	var runner := "--runner" in OS.get_cmdline_user_args()
	if OS.has_feature("web"):
		var query = JavaScriptBridge.eval("window.location.search", true)
		runner = runner or (query is String and "runner" in query)
	var next := "res://scenes/infiltration.tscn"
	if runner:
		next = "res://scenes/main.tscn"
	get_tree().change_scene_to_file.call_deferred(next)
