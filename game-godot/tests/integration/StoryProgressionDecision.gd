extends SceneTree

## Qualified Story receipts for the owner progression decision.
## Fixture evidence satisfies the real objective validator. This is not a playthrough.

const Contract = preload("res://scripts/story/v1_progression_contract.gd")
const Surfaces = preload("res://scripts/story/secret_roster_surfaces.gd")
const Replay = preload("res://scripts/net/replay_store.gd")

var failures: Array = []
var checks := 0
var campaign
var state


func _init() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)


func _run() -> void:
	OS.set_environment("AA_V1_ROUTE_REVIEW", "")
	OS.set_environment("AA_ROSAMERE_DEV_OVERRIDE", "")
	campaign = root.get_node("CampaignRuntime")
	state = root.get_node("GameState")
	state.battle_eval_mode = false
	campaign.save_path = "user://story_progression_decision.json"
	check(campaign.reset_campaign(), "reset")
	await _locked_profile()
	_partial_kaia_does_not_unlock()
	_full_kaia_unlocks_pair()
	await _variations_and_sevenfold()
	await _rosamere_reveal()
	_migrations()
	_blocked_writers()
	_scope_records()
	_cleanup_env()
	var ok := failures.is_empty()
	print("STORY_PROGRESSION_DECISION ", "PASS" if ok else "FAIL", " checks=", checks, " failures=", failures)
	quit(0 if ok else 1)


func _cleanup_env() -> void:
	OS.set_environment("AA_V1_ROUTE_REVIEW", "")
	OS.set_environment("AA_ROSAMERE_DEV_OVERRIDE", "")
	state.battle_eval_mode = false


func _locked_profile() -> void:
	check(OS.get_environment("AA_ROSAMERE_DEV_OVERRIDE") != "1", "dev_override_absent")
	for starter in Contract.SPECTRAL_ROUTES:
		check(starter in state.selectable_roster_ids(false), "starter_open_" + starter)
	check("yin" not in state.selectable_roster_ids(false), "yin_locked_on_empty_story")
	check("yang" not in state.selectable_roster_ids(false), "yang_locked_on_empty_story")
	check("rosamere" not in state.selectable_roster_ids(false), "secret_absent_from_selectable")
	check(not campaign.route_available("sevenfold-convergence"), "sevenfold_locked_on_empty_story")
	check(not campaign.progress["yin_unlocked"] and not campaign.progress["yang_unlocked"], "empty_story_hides_pair")
	check(not campaign.progress["rosamere_unlocked"], "empty_story_hides_rosamere")
	var before := JSON.stringify(campaign.progress)
	check(not campaign.note_watch_playback("kaia-windrow"), "watch_does_not_write")
	check(JSON.stringify(campaign.progress) == before, "watch_progress_unchanged")
	check(not campaign.acknowledge_scene(), "dialogue_watch_cannot_finish_battle")
	check(not campaign.note_side_mode("training"), "training_does_not_unlock")
	check(not campaign.note_side_mode("convergence_unbound"), "unbound_does_not_unlock")
	check(not campaign.note_side_mode("tutorial"), "tutorial_does_not_unlock")
	check(not campaign.note_rejected_reveal_hook("kaia-windrow:pink_revelation"), "pink_hook_rejected")
	check(not Contract.hint_can_unlock({
		"id": "kaia-windrow:pink_revelation",
		"fighter_hint": "rosamere",
		"copy_status": "STUB_OWNER_REVIEW",
	}), "pink_stub_is_not_an_entitlement")
	state.unlocked_fighters = state.roster_ids()
	var before_count: int = int(state.collection_fighter_count())
	state.unlocked_fighters.append("rosamere")
	check("rosamere" not in state.selectable_roster_ids(false), "profile_list_is_not_a_story_claim")
	check(not state.secret_tenth_persisted(), "profile_list_does_not_persist_secret")
	check(state.collection_fighter_count() == before_count, "collection_ignores_unearned_secret")
	check(not Surfaces.contains_secret(Surfaces.collection_label(state.collection_fighter_count(), false)), "collection_label_hides_name")
	_assert_locked_copy("tips", state.loading_tip_text())
	_assert_locked_copy("tutorial", "\n".join(Surfaces.tutorial_lines(state.training_roster_labels(), false)))
	_assert_locked_copy("localization", "\n".join(Surfaces.localization_lines(false)))
	_assert_locked_copy("training_labels", "\n".join(state.training_roster_labels()))
	for index in 12:
		check(state.random_opponent_id(index) != "rosamere", "random_hides_secret")
	check("rosamere" not in state.cpu_opponent_ids(), "cpu_hides_secret")
	var replay := Replay.create_record({"seed": 3, "roster": ["kaia-windrow", "rosamere"]}, [{"frame": 1, "p0": {}, "p1": {}}], {})
	_assert_locked_copy("replay", str(replay.get("public_label", "")))
	var guest: String = str(state.replay_public_label({"roster": ["kaia-windrow", "rosamere"], "guest_brought_secret": true}))
	check(guest.find("Rosamere") >= 0, "guest_match_keeps_readable_name")
	check(Surfaces.match_hud_name("rosamere", true, "Fighter") == "Rosamere", "live_match_name_stays_readable")
	check(Surfaces.match_hud_name("rosamere", false, "Fighter") == "Fighter", "locked_menu_name_stays_hidden")
	var ach = root.get_node("AchievementRuntime")
	ach.configure_isolated("user://story_progression_achievements.json")
	ach._state["notifications"] = [{"text": "Rosamere is waiting"}]
	var notes: Array = ach.drain_notifications()
	_assert_locked_copy("notification", JSON.stringify(notes))
	var browser := ""
	for entry in ach.browser_entries():
		browser += str(entry.get("title", "")) + " " + str(entry.get("description", ""))
	_assert_locked_copy("achievements", browser)
	await _read_menu_surfaces()
	OS.set_environment("AA_ROSAMERE_DEV_OVERRIDE", "1")
	check(not campaign.begin_secret_reveal(), "dev_override_cannot_start_reveal")
	check(not campaign.acknowledge_secret_reveal(), "dev_override_cannot_persist_reveal")
	check(campaign.save_progress(), "dev_override_save")
	campaign.load_progress()
	check(not campaign.progress["rosamere_unlocked"], "dev_override_save_stays_locked")
	OS.set_environment("AA_ROSAMERE_DEV_OVERRIDE", "")
	campaign.recompute_earned_progress()


func _read_menu_surfaces() -> void:
	var training_scene = load("res://scenes/training/TrainingMenuScene.tscn")
	if training_scene == null:
		check(false, "training_scene_missing")
		return
	var training = training_scene.instantiate()
	root.add_child(training)
	await process_frame
	var training_text := ""
	if training.p1_option:
		for index in training.p1_option.item_count:
			training_text += training.p1_option.get_item_text(index) + "\n"
	if training.p2_option:
		for index in training.p2_option.item_count:
			training_text += training.p2_option.get_item_text(index) + "\n"
	check(not training_text.is_empty(), "training_menu_has_labels")
	_assert_locked_copy("training_menu", training_text)
	check("kaia-windrow" in training._roster and "rosamere" not in training._roster, "training_uses_selectable_roster")
	training.queue_free()
	var select_scene = load("res://scenes/menus/FighterSelectScene.tscn")
	if select_scene == null:
		check(false, "select_scene_missing")
		return
	var select = select_scene.instantiate()
	root.add_child(select)
	await process_frame
	var select_text := ""
	for id in select._roster:
		select_text += select.get("_roster")[select._roster.find(id)] + " " + state.public_fighter_name(str(id)) + "\n"
	for tile in select._tiles:
		var name_l = tile.get_node_or_null("VBox/NameLabel")
		if name_l:
			select_text += name_l.text + "\n"
	check(not select_text.is_empty(), "fighter_select_has_labels")
	_assert_locked_copy("fighter_select", select_text)
	select.queue_free()
	var tutorial_scene = load("res://scenes/menus/TutorialScene.tscn")
	if tutorial_scene == null:
		check(false, "tutorial_scene_missing")
		return
	var tutorial = tutorial_scene.instantiate()
	root.add_child(tutorial)
	await process_frame
	var status = tutorial.get_node_or_null("%StatusLabel")
	_assert_locked_copy("tutorial_scene", status.text if status else "")
	tutorial.queue_free()
	await process_frame


func _assert_locked_copy(label: String, text: String) -> void:
	check(not Surfaces.contains_secret(text), label + "_hides_secret_name")


func _evidence(node: Dictionary, paired_index: int) -> Dictionary:
	var kind := str(node.get("objective_contract", "STOCK_WIN"))
	var puppets: Dictionary = node.get("puppets", {})
	var yin: Array = puppets.get("yin", []) if puppets.get("yin") is Array else []
	var yang: Array = puppets.get("yang", []) if puppets.get("yang") is Array else []
	match kind:
		"STOCK_WIN":
			return {"stock_win": true}
		"COSMIC_SURVIVAL":
			return {"survived": true, "elapsed": float(node.get("survive_seconds", 0))}
		"FIRST_LOSS":
			var interaction := str(node.get("consequence", {}).get("interaction", ""))
			var evidence := {"objective_complete": true, "interaction": interaction, "steps": 2}
			if interaction == "LAST_VECTOR_ESCORT":
				evidence["decision"] = "ESCORT_TEAM"
				evidence["escorted_fighters"] = ["a", "b", "c", "d", "e"]
			return evidence
		"PUPPET_IMBALANCE":
			return {"objective_complete": true, "yin_count": 3, "yang_count": 2, "player_hits": 1}
		"PUPPET_EQUILIBRIUM":
			return {"objective_complete": true, "yin_count": 2, "yang_count": 2, "guard_seconds": 8.0}
		"FIRST_RELEASE":
			var released := str(yin[0]) if not yin.is_empty() else ""
			return {"objective_complete": true, "released": [released], "player_damage": {released: 40.0}}
		"PAIRED_RELEASE":
			var yin_pick := str(yin[mini(paired_index, yin.size() - 1)]) if not yin.is_empty() else ""
			var yang_pick := str(yang[mini(paired_index, yang.size() - 1)]) if not yang.is_empty() else ""
			return {
				"objective_complete": true,
				"released": [yin_pick, yang_pick],
				"player_damage": {yin_pick: 40.0, yang_pick: 40.0},
			}
		"PRISMATIC_TRANSFORMATION":
			return {"objective_complete": true, "perspectives": 6, "form": "PRISMATIC_GRAY", "steps": 6}
		"GRAY_DEMONSTRATION":
			return {"objective_complete": true, "form": "PRISMATIC_GRAY", "elapsed": 18.0, "attack": true, "guard": true, "traversal": true}
		"SEVENFOLD_REUNION":
			return {"objective_complete": true, "steps": 6}
		"SEVENFOLD_TRIAL":
			return {"objective_complete": true, "identities_exercised": 7}
		"SEVENFOLD_EQUILIBRIUM":
			return {"objective_complete": true, "alternations": 6, "elapsed": 21.0}
		_:
			return {}


func _earn(route_id: String, qualifying := true, stop_after := "", skip_qualify := "") -> void:
	var entry: Dictionary = campaign.progress["routes"][route_id]
	entry["completed"] = []
	entry["receipts"] = {}
	var paired := 0
	for node in campaign.route_data(route_id).get("nodes", []):
		var node_id := str(node.get("id", ""))
		entry["completed"].append(node_id)
		if str(node.get("kind", "")) == "STORY_BATTLE":
			var evidence := _evidence(node, paired)
			if str(node.get("objective_contract", "")) == "PAIRED_RELEASE":
				paired += 1
			check(campaign.validate_objective(node, evidence), "evidence_" + node_id)
			entry["receipts"][node_id] = {
				"node_id": node_id,
				"winner": 1,
				"token": "prog-" + node_id,
				"qualifying": qualifying and node_id != skip_qualify,
				"objective_evidence": evidence,
			}
		if node_id == stop_after:
			break
	campaign._rebuild_cursor(route_id)


func _partial_kaia_does_not_unlock() -> void:
	_earn("kaia-windrow", true, "kaia-windrow:prismatic_gray")
	check(str(campaign.progress["routes"]["kaia-windrow"].get("form", "")) == "PRISMATIC_GRAY", "prismatic_form_reached")
	check(not bool(campaign.progress["routes"]["kaia-windrow"].get("complete", false)), "prismatic_is_not_full_route")
	check(not campaign.progress["yin_unlocked"] and not campaign.progress["yang_unlocked"], "prismatic_gray_does_not_unlock_pair")
	check(not campaign.progress["rosamere_unlocked"], "prismatic_does_not_unlock_rosamere")
	campaign.progress["routes"]["kaia-windrow"]["completed"].append("kaia-windrow:pink_revelation")
	campaign._rebuild_cursor("kaia-windrow")
	check(not campaign.progress["rosamere_unlocked"], "pink_revelation_alone_does_not_unlock_rosamere")


func _full_kaia_unlocks_pair() -> void:
	_earn("kaia-windrow")
	check(bool(campaign.progress["routes"]["kaia-windrow"].get("complete", false)), "kaia_complete")
	check(bool(campaign.progress["routes"]["kaia-windrow"].get("earned", false)), "kaia_earned")
	check(campaign.progress["yin_unlocked"] and campaign.progress["yang_unlocked"], "full_kaia_unlocks_yin_and_yang")
	check(not campaign.progress["rosamere_unlocked"], "full_kaia_does_not_unlock_rosamere")
	check(str(campaign.progress["entitlements"]["yin"].get("source", "")) == "kaia-windrow:full_qualified_route", "yin_source_is_kaia")
	check(str(campaign.progress["entitlements"]["yang"].get("source", "")) == "kaia-windrow:full_qualified_route", "yang_source_is_kaia")
	check(campaign.save_progress(), "kaia_save")
	campaign.load_progress()
	check(campaign.progress["yin_unlocked"] and campaign.progress["yang_unlocked"], "reload_keeps_yin_and_yang")
	check(not campaign.progress["rosamere_unlocked"], "reload_keeps_rosamere_locked")
	check(not campaign.route_available("sevenfold-convergence"), "kaia_alone_does_not_open_sevenfold")
	var snapshot := JSON.stringify(campaign.progress["entitlements"])
	campaign.recompute_earned_progress()
	check(JSON.stringify(campaign.progress["entitlements"]) == snapshot, "recompute_does_not_duplicate_pair")
	_earn("kaia-windrow", true, "", "kaia-windrow:prologue")
	check(not campaign.progress["yin_unlocked"] and not campaign.progress["yang_unlocked"], "unqualified_battle_blocks_pair")
	check(campaign.save_progress(), "unqualified_save")
	campaign.load_progress()
	check(not campaign.progress["yin_unlocked"], "unqualified_reload_stays_locked")
	_earn("kaia-windrow")
	check(campaign.save_progress(), "restore_kaia_save")


func _variations_and_sevenfold() -> void:
	var earned_variations: Array = []
	for route_id in Contract.VARIATION_ROUTES:
		_earn(route_id)
		earned_variations.append(route_id)
		check(bool(campaign.progress["routes"][route_id].get("earned", false)), "variation_earned_" + route_id)
		var bonuses: Dictionary = campaign.progress["variation_bonuses"]
		check(bonuses.size() == earned_variations.size(), "bonus_count_" + route_id)
		check(bonuses.has(route_id), "bonus_record_" + route_id)
		check(str(bonuses[route_id].get("missing_approved_asset", "")) == route_id + ":approved_variation_reward", "missing_asset_" + route_id)
		check(str(bonuses[route_id].get("granted_asset", "")) == "", "no_invented_asset_" + route_id)
		check(int(bonuses[route_id].get("grant_count", 0)) == 1, "one_bonus_" + route_id)
		check(not campaign.progress["rosamere_unlocked"], "variation_does_not_unlock_rosamere_" + route_id)
		if earned_variations.size() < Contract.VARIATION_ROUTES.size():
			check(not campaign.route_available("sevenfold-convergence"), "sevenfold_waits_" + route_id)
	check(campaign.route_available("sevenfold-convergence"), "sevenfold_opens_after_seven_spectral_routes")
	check(campaign.progress["variation_bonuses"].size() == 6, "six_independent_bonuses")
	check(not campaign.progress["variation_bonuses"].has("kaia-windrow"), "kaia_is_not_a_variation_bonus")
	campaign.recompute_earned_progress()
	check(int(campaign.progress["variation_bonuses"]["ember-vale"].get("grant_count", 0)) == 1, "replay_does_not_duplicate_bonus")
	check(not campaign.begin_secret_reveal(), "seven_routes_do_not_start_rosamere_reveal")
	var early_story := await _mount_story_scene()
	check(early_story != null, "story_scene_loads_before_final_record")
	if early_story != null:
		var early_button := early_story.find_child("OpenFinalRecord", true, false) as Button
		check(early_button != null and not early_button.visible, "final_record_hidden_before_eight_routes")
		check(not Surfaces.contains_secret(_story_scene_text(early_story)), "story_scene_hides_secret_before_eight_routes")
		early_story.queue_free()
		await process_frame
	_earn("sevenfold-convergence")
	check(bool(campaign.progress["routes"]["sevenfold-convergence"].get("earned", false)), "sevenfold_earned")
	check(not campaign.progress["rosamere_unlocked"], "sevenfold_completion_does_not_unlock_rosamere")
	check(campaign.progress["yin_unlocked"] and campaign.progress["yang_unlocked"], "pair_remains_after_sevenfold")


func _rosamere_reveal() -> void:
	check(campaign.begin_secret_reveal(), "reveal_starts_after_eight_routes")
	campaign.abandon_secret_reveal()
	check(not campaign.progress["rosamere_unlocked"], "interrupted_reveal_does_not_grant")
	check(not bool(campaign.progress["secret_reveal"].get("presented", false)), "interrupted_reveal_is_not_presented")
	check(campaign.progress["yin_unlocked"] and campaign.progress["yang_unlocked"], "interrupted_reveal_keeps_pair")
	check(campaign.begin_secret_reveal(), "reveal_can_restart")
	var story := await _mount_story_scene()
	var opened := false
	check(story != null, "story_scene_loads_for_final_record")
	if story != null:
		check(not Surfaces.contains_secret(_story_scene_text(story)), "final_record_prompt_hides_secret_name")
		var button := story.find_child("OpenFinalRecord", true, false) as Button
		check(button != null and button.visible and not button.disabled, "final_record_step_visible")
		if button != null:
			button.pressed.emit()
			await process_frame
			opened = bool(campaign.progress["rosamere_unlocked"])
		story.queue_free()
		await process_frame
	check(opened, "reveal_persists_rosamere")
	check(campaign.progress["rosamere_unlocked"], "rosamere_entitlement_separate")
	check(campaign.progress["yin_unlocked"] and campaign.progress["yang_unlocked"], "pair_independent_of_rosamere")
	check(int(campaign.progress["entitlements"]["rosamere"].get("grant_count", 0)) == 1, "one_rosamere_grant")
	check(str(campaign.progress["secret_reveal"].get("script_status", "")) == "MISSING_APPROVED_REVEAL_SCRIPT", "reveal_script_not_invented")
	check(str(campaign.progress["secret_reveal"].get("body", "")) == "", "reveal_body_not_invented")
	var stamped: Array = campaign.rosamere_required_route_ids()
	check(stamped.size() == 8, "stamped_eight_routes")
	check(not Contract.added_route_revokes_stamp(Contract.PREREQUISITE_SET_VERSION, "future-route"), "future_route_does_not_revoke_stamp")
	var replay_story := await _mount_story_scene()
	var replayed := false
	check(replay_story != null, "story_scene_reloads_after_final_record")
	if replay_story != null:
		var replay_button := replay_story.find_child("OpenFinalRecord", true, false) as Button
		check(replay_button != null and replay_button.visible, "final_record_replay_stays_available")
		check(not Surfaces.contains_secret(replay_button.text if replay_button != null else ""), "replayed_record_button_is_not_a_dialogue_script")
		if replay_button != null:
			replay_button.pressed.emit()
			await process_frame
			replayed = bool(campaign.progress["rosamere_unlocked"])
		replay_story.queue_free()
		await process_frame
	check(replayed, "replayed_reveal_acknowledged")
	check(int(campaign.progress["entitlements"]["rosamere"].get("grant_count", 0)) == 1, "replayed_reveal_does_not_duplicate")
	campaign.load_progress()
	check(campaign.progress["rosamere_unlocked"], "reload_keeps_rosamere")
	check(campaign.progress["yin_unlocked"] and campaign.progress["yang_unlocked"], "reload_keeps_pair_with_rosamere")
	check("rosamere" in state.selectable_roster_ids(false), "unlocked_profile_can_select_rosamere")
	check(state.public_fighter_name("rosamere") == "Rosamere", "unlocked_profile_uses_name")
	check("Rosamere" in Surfaces.localization_lines(true), "unlocked_localization_can_name_her")


func _mount_story_scene() -> Node:
	var packed = load("res://scenes/menus/StoryCampaignScene.tscn")
	if packed == null:
		return null
	var scene: Node = packed.instantiate()
	root.add_child(scene)
	await process_frame
	return scene


func _story_scene_text(scene: Node) -> String:
	var text := ""
	for label in scene.find_children("*", "Label", true, false):
		text += label.text + "\n"
	for button in scene.find_children("*", "Button", true, false):
		text += button.text + "\n"
	for picker in scene.find_children("*", "OptionButton", true, false):
		for index in picker.item_count:
			text += picker.get_item_text(index) + "\n"
	return text


func _resign(mutate: Callable) -> void:
	var envelope: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(campaign.save_path))
	var payload: Dictionary = JSON.parse_string(str(envelope.get("payload", "{}")))
	mutate.call(payload)
	var text := JSON.stringify(payload)
	var key := FileAccess.get_file_as_bytes(campaign.save_path + ".key")
	var signature := Crypto.new().hmac_digest(HashingContext.HASH_SHA256, key, text.to_utf8_buffer()).hex_encode()
	var file := FileAccess.open(campaign.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"payload": text, "hmac_sha256": signature}))
	file.close()
	campaign.load_progress()


func _migrations() -> void:
	var pristine := FileAccess.get_file_as_string(campaign.save_path)
	_resign(func(payload: Dictionary) -> void:
		payload.erase("entitlements")
		payload.erase("prerequisite_sets")
		payload.erase("secret_reveal")
		payload["yin_unlocked"] = false
		payload["yang_unlocked"] = false
		payload["rosamere_unlocked"] = false
		for route_id in payload.get("routes", {}).keys():
			if str(route_id) == "kaia-windrow":
				continue
			payload["routes"][route_id]["completed"] = []
			payload["routes"][route_id]["receipts"] = {})
	check(campaign.progress["yin_unlocked"] and campaign.progress["yang_unlocked"], "old_kaia_completion_migrates_to_pair")
	check(not campaign.progress["rosamere_unlocked"], "old_kaia_does_not_migrate_rosamere")
	check(str(campaign.progress["entitlements"]["yin"].get("source", "")) == "kaia-windrow:full_qualified_route", "migrated_pair_uses_kaia_evidence")
	var file := FileAccess.open(campaign.save_path, FileAccess.WRITE)
	file.store_string(pristine)
	file.close()
	campaign.load_progress()
	_resign(func(payload: Dictionary) -> void:
		payload.erase("entitlements")
		payload.erase("prerequisite_sets")
		payload.erase("secret_reveal")
		payload["yin_unlocked"] = true
		payload["yang_unlocked"] = true
		payload["rosamere_unlocked"] = false)
	check(campaign.progress["yin_unlocked"] and campaign.progress["yang_unlocked"], "old_sevenfold_pair_preserved")
	check(str(campaign.progress["entitlements"]["yin"].get("source", "")) == "legacy_sevenfold_qualified_route", "legacy_source_recorded")
	check(not campaign.progress["rosamere_unlocked"], "legacy_pair_does_not_grant_rosamere")
	file = FileAccess.open(campaign.save_path, FileAccess.WRITE)
	file.store_string(pristine)
	file.close()
	campaign.load_progress()
	_resign(func(payload: Dictionary) -> void:
		payload.erase("entitlements")
		payload.erase("prerequisite_sets")
		payload.erase("secret_reveal")
		payload["yin_unlocked"] = true
		payload["yang_unlocked"] = true
		payload["rosamere_unlocked"] = true
		for route_id in payload.get("routes", {}).keys():
			payload["routes"][route_id]["completed"] = []
			payload["routes"][route_id]["receipts"] = {})
	check(not campaign.progress["yin_unlocked"] and not campaign.progress["yang_unlocked"], "missing_evidence_does_not_grant_pair")
	check(not campaign.progress["rosamere_unlocked"], "missing_evidence_does_not_grant_rosamere")
	file = FileAccess.open(campaign.save_path, FileAccess.WRITE)
	file.store_string(pristine)
	file.close()
	campaign.load_progress()
	check(campaign.progress["yin_unlocked"] and campaign.progress["rosamere_unlocked"], "pristine_evidence_restored")


func _blocked_writers() -> void:
	var disk := FileAccess.get_file_as_bytes(campaign.save_path)
	OS.set_environment("AA_V1_ROUTE_REVIEW", "1")
	campaign.recompute_earned_progress()
	check(not campaign.progress["yin_unlocked"], "route_review_does_not_keep_earned_pair")
	check(not campaign.progress["rosamere_unlocked"], "route_review_does_not_keep_earned_rosamere")
	check(FileAccess.get_file_as_bytes(campaign.save_path) == disk, "route_review_does_not_rewrite_save")
	OS.set_environment("AA_V1_ROUTE_REVIEW", "")
	campaign.recompute_earned_progress()
	check(campaign.progress["yin_unlocked"] and campaign.progress["rosamere_unlocked"], "earned_flags_return_without_review")
	state.battle_eval_mode = true
	campaign.recompute_earned_progress()
	check(not campaign.progress["yin_unlocked"] and not campaign.progress["rosamere_unlocked"], "battle_eval_does_not_keep_earned_flags")
	check(FileAccess.get_file_as_bytes(campaign.save_path) == disk, "battle_eval_does_not_rewrite_save")
	state.battle_eval_mode = false
	campaign.recompute_earned_progress()
	OS.set_environment("AA_ROSAMERE_DEV_OVERRIDE", "1")
	campaign.recompute_earned_progress()
	check(not campaign.begin_secret_reveal(), "override_cannot_begin_earned_reveal")
	check(not campaign.note_side_mode("developer_preview"), "developer_preview_does_not_unlock")
	check(not campaign.progress["rosamere_unlocked"], "override_session_hides_persisted_flag")
	check(FileAccess.get_file_as_bytes(campaign.save_path) == disk, "override_session_does_not_rewrite_save")
	OS.set_environment("AA_ROSAMERE_DEV_OVERRIDE", "")
	campaign.recompute_earned_progress()
	check(campaign.progress["rosamere_unlocked"], "persisted_rosamere_survives_override_session")


func _scope_records() -> void:
	var forms := Contract.form_contract()
	check(forms.get("manifestations", []) == ["FAMILIAR_ROSE", "FIRST_BLOOM", "EVERLASTING_ORIGIN"], "three_manifestations")
	check(not bool(forms.get("gameplay_contract_is_form", true)), "competitive_contract_is_not_a_form")
	check(not bool(forms.get("human_art_approved", true)), "human_art_stays_unapproved")
	var trials := Contract.trial_scope()
	check(not bool(trials.get("counts_toward_rosamere", true)), "trials_are_not_a_rosamere_gate")
	check(not bool(trials.get("runtime_ported", true)), "trial_runtime_not_claimed_ported")
	var subtitles: Dictionary = trials.get("subtitles", {})
	check(str(subtitles.get("resonance_trial", "")) == "Impact Dummy Derby", "subtitle_derby")
	check(str(subtitles.get("fractured_accord", "")) == "Flagline Clash", "subtitle_flagline")
	check(str(subtitles.get("prism_weave", "")) == "Paint the Floor", "subtitle_paint")
	check(str(subtitles.get("riftline_defense", "")) == "4-Lane Blaster", "subtitle_lanes")
	check(str(subtitles.get("echoes_gauntlet", "")) == "Survival Gauntlet", "subtitle_gauntlet")
	check(str(subtitles.get("convergence_unbound", "")) == "Convergence Unbound", "subtitle_unbound")
	check("convergence_unbound" not in Contract.ROSAMERE_ROUTES, "unbound_not_in_rosamere_routes")
	for trial_id in Contract.OPEN_TRIALS:
		check(trial_id in trials.get("open_without_story", []), "open_trial_" + trial_id)
	var claim := Contract.cross_game_claim()
	check(str(claim.get("status", "")) == "BLOCKED_NO_AUTHORIZED_MECHANISM", "cross_game_claim_blocked")
	check(claim.get("name", "named") == null, "cross_game_name_unset")
	check(not bool(claim.get("implemented", true)), "cross_game_not_implemented")
	check(str(claim.get("candidate_opening_date", "")) == "2026-12-25", "candidate_opening_date_recorded")
	check(str(claim.get("opening_clock", "")) == "UNCONFIRMED_TIMEZONE_AND_TIME", "opening_clock_unconfirmed")
