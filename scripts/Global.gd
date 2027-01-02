extends Node

# This autoload survives the scene change and keeps the existing network session.
var restarting := false
var pending: Array[int] = []
# Scene-relative player identity only. Nodes belong to the current round.
var champion_path: NodePath


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_disconnected.connect(_peer_ready)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("quit"):
		get_tree().quit(0)
	if event.is_action_pressed("restart"):
		next_game()


func next_game() -> void:
	if restarting or not multiplayer.is_server() or not get_tree().current_scene:
		return
	if multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_reload()
	else:
		pending.assign(multiplayer.get_peers())
		pending.append(1)
		_reload.rpc()


@rpc("authority", "call_local", "reliable")
func _reload() -> void:
	if restarting:
		return
	restarting = true
	var scene := get_tree().current_scene
	if scene.has_method("finish_ceremony"):
		scene.finish_ceremony()
	# Leave the current GUI/input dispatch before removing its controls.
	_change_scene.call_deferred()


func _change_scene() -> void:
	var tree := get_tree()
	var online := not multiplayer.multiplayer_peer is OfflineMultiplayerPeer
	tree.paused = online
	if tree.reload_current_scene() != OK:
		_resume()
		push_error("Could not reload the round scene.")
		return
	await tree.scene_changed
	if not online:
		_resume()
	elif multiplayer.is_server():
		_peer_ready(1)
	else:
		_loaded.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _loaded() -> void:
	if multiplayer.is_server():
		_peer_ready(multiplayer.get_remote_sender_id())


func _peer_ready(id: int) -> void:
	if not pending.has(id):
		return
	pending.erase(id)
	if pending.is_empty():
		_resume.rpc()


@rpc("authority", "call_local", "reliable")
func _resume() -> void:
	get_tree().paused = false
	restarting = false
