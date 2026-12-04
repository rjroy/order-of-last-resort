extends SceneTree
## Run with OLR_TEST_SANDBOX and XDG_DATA_HOME set to the same fresh absolute directory.

const CAPTION := "You held the line, Edwin. Rather well."
var failures: Array[String] = []
var profile_path := "user://vignette_launch_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var sandbox := OS.get_environment("OLR_TEST_SANDBOX")
	if sandbox.is_empty() or not sandbox.is_absolute_path() \
			or OS.get_environment("XDG_DATA_HOME") != sandbox \
			or not OS.get_user_data_dir().begins_with(sandbox.trim_suffix("/") + "/") \
			or FileAccess.file_exists("user://battle_display.cfg") \
			or FileAccess.file_exists(profile_path) or FileAccess.file_exists(profile_path + ".backup"):
		printerr("FAIL: Set OLR_TEST_SANDBOX and XDG_DATA_HOME to the same fresh absolute directory.")
		quit(1)
		return

	var scene: Node = load("res://main.tscn").instantiate()
	scene.configure_profile_path(profile_path)
	scene.configure_launch(PackedStringArray(["--vignette=marta-edwin"]))
	root.add_child(scene)
	current_scene = scene
	await process_frame
	await process_frame
	_check(scene.current_screen() == "vignette",
		"Vignette launch opens the vignette screen, got " + scene.current_screen())
	_check(scene.battle_snapshot().is_empty(), "Vignette launch does not open a battle")

	var captions := scene.find_children("VignetteCaption", "", true, false)
	_check(captions.size() == 1, "One caption control is present")
	if captions.size() == 1:
		var caption := captions[0] as Control
		_check(caption != null and caption.is_visible_in_tree(), "Caption is visible")
		if caption is Label:
			_check(caption.text == CAPTION, "Caption contains the complete line")
		elif caption is RichTextLabel:
			_check(caption.get_parsed_text() == CAPTION, "Caption contains the complete line")
		else:
			_check(false, "Caption must be a Label or RichTextLabel")

	var replay := scene.find_child("VignetteReplay", true, false) as BaseButton
	_check(replay != null and replay.is_visible_in_tree() and not replay.disabled \
		and replay.focus_mode != Control.FOCUS_NONE, "Replay is visible, enabled and keyboard focusable")
	_check(not FileAccess.file_exists(profile_path) and not FileAccess.file_exists(profile_path + ".backup"),
		"Vignette launch does not create the configured profile or backup")

	scene.queue_free()
	await process_frame
	_check(not FileAccess.file_exists(profile_path) and not FileAccess.file_exists(profile_path + ".backup"),
		"Closing the vignette does not create the configured profile or backup")
	for path in [profile_path, profile_path + ".backup"]:
		if FileAccess.file_exists(path):
			_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK,
				"Remove unexpected test-owned profile: " + path)
	if failures.is_empty():
		print("PASS: vignette launch, caption, replay and profile isolation")
		quit(0)
	else:
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("FAIL: " + message)
