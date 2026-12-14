extends SceneTree
## One ordinary Versus of two starter fighters. Review capture only.
## Requires --shots=<dir> and an aa-native- user dir. Not campaign acceptance.

func _init() -> void:
	call_deferred("_run")


func _wait_suffix(suffix: String, maximum: int = 600) -> bool:
	for _i in range(maximum):
		await process_frame
		if current_scene != null and current_scene.scene_file_path.ends_with(suffix):
			return true
	return false


func _settle(n: int) -> void:
	for _i in range(n):
		await process_frame
	await RenderingServer.frame_post_draw


func _shot(shots_dir: String, name: String) -> String:
	await _settle(2)
	var image := root.get_viewport().get_texture().get_image()
	var path := shots_dir.path_join(name + ".png")
	if image != null and image.save_png(path) == OK:
		print("VERSUS_SHOT ", path)
		return path
	push_error("screenshot_failed:" + name)
	return ""


func _run() -> void:
	var shots_dir := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots_dir = arg.trim_prefix("--shots=")
	if shots_dir.is_empty() or not OS.get_user_data_dir().get_file().begins_with("aa-native-"):
		push_error("Need --shots and an aa-native- isolated profile")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(shots_dir)
	var router = root.get_node("SceneRouter")
	var state = root.get_node("GameState")
	router.go("fighter_select")
	if not await _wait_suffix("FighterSelectScene.tscn"):
		push_error("fighter_select_missing")
		quit(3)
		return
	await _settle(15)
	var roster: Array = current_scene.get("_roster")
	if "ember-vale" not in roster or "rook-ironside" not in roster:
		push_error("starters_missing")
		quit(4)
		return
	current_scene.set("_cursor", roster.find("ember-vale"))
	current_scene._on_lock_in_pressed()
	current_scene.set("_cursor", roster.find("rook-ironside"))
	current_scene._on_lock_in_pressed()
	state.mode = "versus"
	state.arcade_active = false
	state.p2_is_cpu = true
	state.stocks = 3
	await _settle(20)
	current_scene._on_start_match_pressed()
	if not await _wait_suffix("StageSelectScene.tscn"):
		push_error("stage_select_missing")
		quit(5)
		return
	await _shot(shots_dir, "03_stage_select")
	current_scene._on_confirm_pressed()
	if not await _wait_suffix("BattleScene.tscn"):
		push_error("battle_missing")
		quit(6)
		return
	await _settle(90)
	await _shot(shots_dir, "04_versus_countdown")
	await _settle(180)
	await _shot(shots_dir, "05_versus_live")
	var hud_text := ""
	var hud := current_scene.find_child("RosamerePresentationHud", true, false)
	if hud != null and hud.has_method("get_text"):
		hud_text = str(hud.get_text())
	print("VERSUS_LIVE mode=", state.mode, " stage=", state.stage_id, " rose_hud=", hud_text)
	print("VERSUS_SHOT_DONE")
	router.quit_game(0)
