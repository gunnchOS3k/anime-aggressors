extends SceneTree
## Fighter Select at desktop, handheld, and mobile window sizes.
## Original Spectrum, then Living Legends on Yin, Yang, and Rosamere.
## Requires the signed earned journey save. Does not set unlock flags.
## Review material only. HUMAN_ART_APPROVED stays false.

const EARNED := "user://earned_roster_shipping_journey.json"
const Appearance = preload("res://scripts/visual/appearance_collection.gd")

const SIZES := [
	["desktop", Vector2i(1920, 1080)],
	["handheld", Vector2i(1280, 800)],
	["mobile", Vector2i(2400, 1080)],
]

var shots_dir := ""
var written: Array = []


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


func _shot(name: String) -> void:
	await _settle(2)
	var image := root.get_viewport().get_texture().get_image()
	var path := shots_dir.path_join(name + ".png")
	if image != null and image.save_png(path) == OK:
		written.append(path)
		print("SELECT_SHOT ", path)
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
	if not FileAccess.file_exists(EARNED):
		push_error("earned_save_missing")
		quit(3)
		return
	OS.set_environment("AA_V1_ROUTE_REVIEW", "")
	OS.set_environment("AA_ROSAMERE_DEV_OVERRIDE", "")
	OS.set_environment("AA_STEALTH_PRERELEASE", "")
	DirAccess.make_dir_recursive_absolute(shots_dir)
	var router = root.get_node("SceneRouter")
	var state = root.get_node("GameState")
	var campaign = root.get_node("CampaignRuntime")
	campaign.save_path = EARNED
	campaign.load_progress()
	var roster: Array = state.selectable_roster_ids(false)
	print("EARNED_PROFILE count=", roster.size(), " error=", campaign.last_error)
	if roster.size() != 10 or "yin" not in roster or "yang" not in roster or "rosamere" not in roster:
		push_error("earned_roster_incomplete")
		quit(3)
		return
	for spec in SIZES:
		var label := str(spec[0])
		var window: Vector2i = spec[1]
		DisplayServer.window_set_size(window)
		await _settle(4)
		router.go("fighter_select")
		if not await _wait_suffix("FighterSelectScene.tscn"):
			push_error("select_missing:" + label)
			quit(4)
			return
		if current_scene.has_method("reload_selectable_roster"):
			current_scene.reload_selectable_roster()
		for fid in ["yin", "yang", "rosamere"]:
			Appearance.reset_fighter(fid)
		if current_scene.has_method("_rebake_tiles"):
			current_scene._rebake_tiles()
		if current_scene.has_method("_layout_select"):
			current_scene._layout_select()
		await _settle(20)
		var shown: Array = current_scene.get("_roster")
		if shown.size() != 10:
			push_error("shown_roster:" + str(shown.size()))
			quit(4)
			return
		var audit: Dictionary = current_scene.layout_audit()
		print("SELECT_AUDIT ", label, " ", audit)
		if not bool(audit.get("title_visible", false)) or not bool(audit.get("detail_above_actions", false)) or not bool(audit.get("chrome_above_actions", false)) or not bool(audit.get("prompt_below_actions", false)):
			push_error("layout_audit_failed:" + label)
		await _shot(label + "_original_spectrum")
		for fid in ["yin", "yang", "rosamere"]:
			Appearance.set_preference(fid, Appearance.LIVING, 0.0)
		current_scene.set("_cursor", shown.find("rosamere"))
		current_scene._refresh()
		current_scene._rebake_tiles()
		current_scene._sync_collection_controls()
		current_scene._update_preview(shown.find("rosamere"), false)
		current_scene._layout_select()
		await _settle(16)
		print("SELECT_AUDIT ", label, "_living ", current_scene.layout_audit())
		await _shot(label + "_living_legends")
		for fid in ["yin", "yang", "rosamere"]:
			Appearance.reset_fighter(fid)
	print("SELECT_REVIEW_SHOTS written=", written.size())
	quit(0 if written.size() == SIZES.size() * 2 else 1)
