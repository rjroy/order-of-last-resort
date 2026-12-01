extends RefCounted
## Test-owned scene teardown for ordinary single-playback AudioStreamPlayers.


static func free_and_drain(tree: SceneTree, owned_root: Node, timeout_msec: int = 500) -> bool:
	if not is_instance_valid(owned_root):
		return true
	var playback_ids: Array[int] = []
	_collect_playback_ids(owned_root, playback_ids)
	owned_root.free()
	var deadline := Time.get_ticks_msec() + maxi(0, timeout_msec)
	while true:
		var pending := false
		for id in playback_ids:
			if is_instance_id_valid(id):
				pending = true
				break
		if not pending:
			return true
		if Time.get_ticks_msec() >= deadline:
			break
		await tree.process_frame
	return false


static func _collect_playback_ids(node: Node, ids: Array[int]) -> void:
	if node is AudioStreamPlayer and node.has_stream_playback():
		# Store the ID only. A playback reference would prevent its release.
		ids.append(node.get_stream_playback().get_instance_id())
	for child in node.get_children():
		_collect_playback_ids(child, ids)
