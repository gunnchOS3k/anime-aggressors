extends SceneTree
## Headless: grab whiff playback uses the collectible whiff sample.
## fighter.gd _emit_grab_whiff calls v1_candidate_sfx.play_event(fighter_id, "whiff", self).
## This script does not preload fighter.gd: that script names autoloads at parse time.

const Sfx = preload("res://scripts/audio/v1_candidate_sfx.gd")
const Bank = preload("res://scripts/audio/procedural_audio_bank.gd")

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var playback: Dictionary = Sfx.play_event("ember-vale", "whiff", root)
	var path := str(playback.get("path", ""))
	var source := FileAccess.get_file_as_string("res://scripts/fighters/fighter.gd")
	var wired := source.contains("play_event(fighter_id, \"whiff\", self)")
	var ok := wired and path.ends_with("ember-vale/whiff.wav") and bool(playback.get("ok", false)) and bool(playback.get("playing", false))
	var players := root.get_node_or_null("ProceduralAudioPlayers")
	if players != null:
		for child in players.get_children():
			if child is AudioStreamPlayer:
				child.stop()
				child.stream = null
			child.free()
		players.free()
	Bank._cache.clear()
	print("GRAB_WHIFF_PLAYBACK ", "PASS" if ok else "FAIL", " path=", path, " wired=", wired)
	quit(0 if ok else 1)
