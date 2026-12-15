extends SceneTree
## Actual BattleScene captures for the six shipping stages.
## Ember Vale versus Rook Ironside, CPU on, after the countdown.
## Review material only. HUMAN_ART_APPROVED stays false.

const STAGES := [
	"training-grid",
	"skyline-arena",
	"neon-rooftops",
	"cascade-foundry",
	"void-pier",
	"ember-courtyard",
]

var shots_dir := ""
var written: Array = []


func _init() -> void:
	call_deferred("_run")


func _wait_suffix(suffix: String, maximum: int = 900) -> bool:
	for _i in range(maximum):
		await process_frame
		if current_scene != null and current_scene.scene_file_path.ends_with(suffix):
			return true
	return false


func _settle(n: int) -> void:
	for _i in range(n):
		await process_frame
	await RenderingServer.frame_post_draw


func _shot(name: String) -> void:
	await _settle(2)
	var image := root.get_viewport().get_texture().get_image()
	var path := shots_dir.path_join(name + ".png")
	if image != null and image.save_png(path) == OK:
		written.append(path)
		print("BATTLE_SHOT ", path)
	else:
		push_error("screenshot_failed:" + name)


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots_dir = arg.trim_prefix("--shots=")
	if shots_dir.is_empty() or not OS.get_user_data_dir().get_file().begins_with("aa-native-"):
		push_error("Need --shots and an aa-native- isolated profile")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(shots_dir)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var router = root.get_node("SceneRouter")
	var state = root.get_node("GameState")
	for stage_id in STAGES:
		state.p1_fighter_id = "ember-vale"
		state.p2_fighter_id = "rook-ironside"
		state.p1_body_variant = "female"
		state.p2_body_variant = "male"
		state.p2_is_cpu = true
		state.mode = "versus"
		state.arcade_active = false
		state.stocks = 3
		state.stage_id = stage_id
		state.p1_ready = true
		state.p2_ready = true
		router.go("versus")
		if not await _wait_suffix("BattleScene.tscn"):
			push_error("battle_missing:" + stage_id)
			quit(3)
			return
		await _settle(220)
		await _shot(stage_id + "-battle")
		router.go("main_menu")
		if not await _wait_suffix("MainMenuScene.tscn", 300):
			push_error("menu_missing_after:" + stage_id)
			quit(4)
			return
		await _settle(8)
	print("STAGE_BATTLE_SHOTS written=", written.size())
	quit(0 if written.size() == STAGES.size() else 1)
