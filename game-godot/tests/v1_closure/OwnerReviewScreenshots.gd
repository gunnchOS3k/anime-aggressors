extends SceneTree
## Windowed (not headless): captures owner-review PNGs from the shipping scenes.
##   --shots=<absolute dir>   output directory
##   --set=locked             Main Menu and Fighter Select on the current profile
##   --set=portraits          Earned Fighter Select only, after ten baked tiles.
##   --set=earned             Fighter Select, Yin vs Yang, Rosamere vs Ember Vale,
##                            Rosamere Training. Loads the signed journey save
##                            unless --campaign-save= names another file.
##   --campaign-save=<user:// path>  signed campaign save to load first.
##                            Earned set defaults to the journey save below.
## Captures are review material only; they do not approve artwork.
## The earned set refuses to run unless that save authenticates Yin, Yang and Rosamere.
## It does not set unlock flags.

const EARNED_JOURNEY_SAVE := "user://earned_roster_shipping_journey.json"

var shots_dir := ""
var shot_set := "locked"
var campaign_save := ""
var written: Array = []
var roster_ids: Array = []
var portraits_ok := true
var router
var state


func _init() -> void:
	call_deferred("_run")


func wait_scene(suffix: String, maximum: int = 600) -> bool:
	for i in range(maximum):
		await process_frame
		if current_scene != null and current_scene.scene_file_path.ends_with(suffix):
			return true
	return false


func settle(n: int) -> void:
	for i in range(n):
		await process_frame
	await RenderingServer.frame_post_draw


func wait_roster_portraits() -> bool:
	## Earned and fresh selects must show baked collectible tiles, not the stick fallback.
	var baked := 0
	var expected := 0
	for _i in 900:
		await process_frame
		if current_scene != null and current_scene.has_method("roster_portrait_baked_count"):
			baked = int(current_scene.roster_portrait_baked_count())
			expected = int(current_scene.get("_tiles").size()) if current_scene.get("_tiles") != null else 0
			if current_scene.has_method("roster_portraits_baked") and current_scene.roster_portraits_baked():
				break
	await RenderingServer.frame_post_draw
	print("ROSTER_PORTRAITS baked=", baked, " expected=", expected)
	return expected > 0 and baked == expected


func shot(name: String) -> void:
	await settle(2)
	var image := root.get_viewport().get_texture().get_image()
	var path := shots_dir.path_join(name + ".png")
	if image != null and image.save_png(path) == OK:
		written.append(path)
	else:
		push_error("screenshot_failed:" + name)


func _battle(p1: String, p2: String, name: String) -> void:
	router.go("fighter_select")
	if not await wait_scene("FighterSelectScene.tscn"):
		push_error("fighter_select_missing")
		return
	await settle(10)
	var roster: Array = current_scene.get("_roster")
	if p1 not in roster or p2 not in roster:
		push_error("not_selectable:%s/%s roster=%s" % [p1, p2, roster])
		return
	current_scene.set("_cursor", roster.find(p1))
	current_scene._on_lock_in_pressed()
	current_scene.set("_cursor", roster.find(p2))
	current_scene._on_lock_in_pressed()
	state.mode = "versus"
	state.arcade_active = false
	state.p2_is_cpu = true
	state.stocks = 3
	await settle(20)
	await shot(name + "_select_locked_in")
	current_scene._on_start_match_pressed()
	if not await wait_scene("StageSelectScene.tscn"):
		return
	current_scene._on_confirm_pressed()
	if not await wait_scene("BattleScene.tscn"):
		return
	await settle(150)
	await shot(name + "_battle_countdown")
	await settle(150)
	await shot(name + "_battle_live")


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots_dir = arg.trim_prefix("--shots=")
		elif arg.begins_with("--set="):
			shot_set = arg.trim_prefix("--set=")
		elif arg.begins_with("--campaign-save="):
			campaign_save = arg.trim_prefix("--campaign-save=")
	if shots_dir.is_empty() or not OS.get_user_data_dir().get_file().begins_with("aa-native-"):
		push_error("Need --shots and an aa-native- isolated profile")
		quit(2)
		return
	# Review flags would show fighters without the signed journey. Clear them.
	OS.set_environment("AA_V1_ROUTE_REVIEW", "")
	OS.set_environment("AA_ROSAMERE_DEV_OVERRIDE", "")
	OS.set_environment("AA_STEALTH_PRERELEASE", "")
	DirAccess.make_dir_recursive_absolute(shots_dir)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	router = root.get_node("SceneRouter")
	state = root.get_node("GameState")
	if shot_set in ["earned", "portraits"] and campaign_save.is_empty():
		campaign_save = EARNED_JOURNEY_SAVE
	if not campaign_save.is_empty():
		if shot_set in ["earned", "portraits"] and not FileAccess.file_exists(campaign_save):
			push_error("earned_save_missing:" + campaign_save)
			router.quit_game(3)
			return
		var campaign = root.get_node("CampaignRuntime")
		campaign.save_path = campaign_save
		campaign.load_progress()
		if shot_set in ["earned", "portraits"]:
			var yin := bool(campaign.progress.get("yin_unlocked", false))
			var yang := bool(campaign.progress.get("yang_unlocked", false))
			var rosa := bool(campaign.progress.get("rosamere_unlocked", false))
			roster_ids = state.selectable_roster_ids(false)
			print("EARNED_PROFILE save=", campaign_save, " yin=", yin, " yang=", yang, " rosamere=", rosa, " count=", roster_ids.size(), " error=", campaign.last_error)
			if not yin or not yang or not rosa or roster_ids.size() != 10 or "yin" not in roster_ids or "yang" not in roster_ids or "rosamere" not in roster_ids:
				push_error("earned_profile_missing_authenticated_unlocks")
				router.quit_game(3)
				return
	if shot_set == "portraits":
		router.go("fighter_select")
		if await wait_scene("FighterSelectScene.tscn"):
			if current_scene.has_method("reload_selectable_roster"):
				current_scene.reload_selectable_roster()
			var shown: Variant = current_scene.get("_roster")
			if not shown is Array or shown.size() != 10 or "rosamere" not in shown:
				push_error("earned_select_showing:%s" % [shown])
				router.quit_game(3)
				return
			await settle(12)
			if not await wait_roster_portraits():
				portraits_ok = false
				push_error("earned_roster_portraits_incomplete")
			await shot("03_fighter_select_earned_ten")
	elif shot_set == "locked":
		router.go("main_menu")
		if await wait_scene("MainMenuScene.tscn"):
			await settle(60)
			await shot("01_main_menu")
		router.go("fighter_select")
		if await wait_scene("FighterSelectScene.tscn"):
			await settle(30)
			if not await wait_roster_portraits():
				portraits_ok = false
				push_error("fresh_roster_portraits_incomplete")
			await shot("02_fighter_select_fresh_profile_seven")
	else:
		router.go("fighter_select")
		if await wait_scene("FighterSelectScene.tscn"):
			if current_scene.has_method("reload_selectable_roster"):
				current_scene.reload_selectable_roster()
			var shown: Array = current_scene.get("_roster")
			if shown.size() != 10 or "rosamere" not in shown:
				push_error("earned_select_showing:%s" % [shown])
				router.quit_game(3)
				return
			await settle(20)
			if not await wait_roster_portraits():
				portraits_ok = false
				push_error("earned_roster_portraits_incomplete")
			await shot("03_fighter_select_earned_ten")
			if current_scene.has_method("reload_selectable_roster"):
				var rose_at: int = roster_ids.find("rosamere")
				if rose_at >= 0:
					current_scene.set("_cursor", rose_at)
					if current_scene.has_method("_update_preview"):
						current_scene._update_preview(rose_at, false)
					if current_scene.has_method("_refresh"):
						current_scene._refresh()
					await settle(40)
					await shot("03b_rosamere_original_spectrum_preview")
		await _battle("yin", "yang", "04_yin_vs_yang")
		await _battle("rosamere", "ember-vale", "05_rosamere_vs_ember")
		state.mode = "training"
		state.p1_fighter_id = "rosamere"
		state.p2_fighter_id = "rook-ironside"
		state.stage_id = "training-grid"
		router.go("training_battle")
		if await wait_scene("TrainingBattleScene.tscn"):
			await settle(180)
			await shot("06_training_rosamere")
	print("OWNER_REVIEW_SCREENSHOTS set=", shot_set, " written=", written.size(), " portraits_ok=", portraits_ok, " ", written)
	router.quit_game(0 if portraits_ok and not written.is_empty() else 1)
