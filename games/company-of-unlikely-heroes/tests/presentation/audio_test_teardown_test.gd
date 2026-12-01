extends SceneTree
## godot --headless --verbose --path games/company-of-unlikely-heroes --script res://tests/presentation/audio_test_teardown_test.gd

const AudioTestTeardown = preload("res://tests/support/audio_test_teardown.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var unrelated := Node.new()
	root.add_child(unrelated)
	var unrelated_id := unrelated.get_instance_id()

	var owned := Node.new()
	root.add_child(owned)
	var owned_id := owned.get_instance_id()
	var player := _start_player(owned)
	# Keep only the ID: holding the playback would itself prevent the drain.
	var playback_id := player.get_stream_playback().get_instance_id()
	_check(await AudioTestTeardown.free_and_drain(self, owned), "active playback drains")
	_check(not is_instance_id_valid(owned_id), "owned root was freed")
	_check(not is_instance_id_valid(playback_id), "playback was released")
	_check(is_instance_id_valid(unrelated_id), "unrelated scene child was preserved")
	if is_instance_id_valid(owned_id):
		owned.free()
	unrelated.free()
	await _drain_after_failure(playback_id)

	var timeout_root := Node.new()
	root.add_child(timeout_root)
	var timeout_root_id := timeout_root.get_instance_id()
	var timeout_player := _start_player(timeout_root)
	var retained := timeout_player.get_stream_playback()
	var timeout_playback_id := retained.get_instance_id()
	_check(not await AudioTestTeardown.free_and_drain(self, timeout_root, 0),
		"retained playback reports timeout")
	_check(not is_instance_id_valid(timeout_root_id), "timeout still frees owned root")
	_check(is_instance_id_valid(timeout_playback_id), "retained playback remains live")
	if is_instance_id_valid(timeout_root_id):
		timeout_root.free()
	retained = null
	_check(await _drain_after_failure(timeout_playback_id), "released playback clears after timeout")

	if failures.is_empty():
		print("PASS: audio test teardown")
	else:
		for failure in failures:
			print("FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)


func _start_player(parent: Node) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	parent.add_child(player)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 22050
	var samples := PackedByteArray()
	samples.resize(3 * wav.mix_rate)
	wav.data = samples
	player.stream = wav
	player.play()
	return player


func _drain_after_failure(playback_id: int) -> bool:
	var deadline := Time.get_ticks_msec() + 500
	while is_instance_id_valid(playback_id) and Time.get_ticks_msec() < deadline:
		await process_frame
	return not is_instance_id_valid(playback_id)


func _check(condition: bool, description: String) -> void:
	if not condition:
		failures.append(description)
