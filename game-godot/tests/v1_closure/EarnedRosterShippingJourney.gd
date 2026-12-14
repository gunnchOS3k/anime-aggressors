extends SceneTree

## Earned roster through the shipping scenes.
## Boot and main menu load first. Fighter Select starts with the seven spectral
## fighters. A qualified Kaia route adds Yin and Yang. Eight qualified routes plus
## the Story scene's Final Record button add Rosamere. Then every selectable
## fighter goes through Fighter Select, Stage Select and BattleScene with real
## input actions: movement, jump, jab, neutral special, grab hold and throw,
## live shield block, super, KO and Results. Training then pins and starts a
## Rosamere special.
## Story receipts are signed fixtures checked by the real objective validator.
## This is not a human playthrough and not exported-build proof.

const Contract = preload("res://scripts/story/v1_progression_contract.gd")
const Surfaces = preload("res://scripts/story/secret_roster_surfaces.gd")
const Data = preload("res://scripts/data/data_loader.gd")

var failures: Array = []
var checks := 0
var rows: Array = []
var stages: Dictionary = {}
var campaign
var state
var router
var output_dir := ""


func _init() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)


func frames(n: int) -> void:
	for i in range(n):
		await physics_frame


func press(actions: Array, hold: int = 3) -> void:
	for action in actions:
		Input.action_press(action)
	await frames(hold)
	for action in actions:
		Input.action_release(action)
	await frames(2)


func wait_scene(suffix: String, maximum: int = 400) -> bool:
	for i in range(maximum):
		await physics_frame
		if current_scene != null and current_scene.scene_file_path.ends_with(suffix):
			await frames(5)
			return true
	return false


func _run() -> void:
	create_timer(900).timeout.connect(func():
		push_error("time_guard")
		quit(2))
	await process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ordinary-output="):
			output_dir = arg.get_slice("=", 1)
	if not OS.get_user_data_dir().get_file().begins_with("aa-native-"):
		push_error("Refusing owner profile")
		quit(2)
		return
	OS.set_environment("AA_V1_ROUTE_REVIEW", "")
	OS.set_environment("AA_ROSAMERE_DEV_OVERRIDE", "")
	OS.set_environment("AA_STEALTH_PRERELEASE", "")
	campaign = root.get_node("CampaignRuntime")
	state = root.get_node("GameState")
	router = root.get_node("SceneRouter")
	state.battle_eval_mode = false
	campaign.save_path = "user://earned_roster_shipping_journey.json"
	check(campaign.reset_campaign(), "reset_signed_save")

	await _boot_to_main_menu()
	await _locked_select()
	_earn("kaia-windrow")
	_signed_reload()
	await _cosmic_select()
	for route_id in Contract.VARIATION_ROUTES:
		_earn(route_id)
	_earn("sevenfold-convergence")
	_signed_reload()
	check(not campaign.progress["rosamere_unlocked"], "eight_routes_alone_wait_for_final_record")
	await _final_record()
	_signed_reload()
	check(campaign.progress["rosamere_unlocked"], "rosamere_persists_after_reload")
	await _full_select()
	for fid in state.selectable_roster_ids(false):
		await _battle_journey(str(fid))
	await _training_rosamere_pin()
	_write_evidence()
	var ok := failures.is_empty()
	print("EARNED_ROSTER_SHIPPING_JOURNEY ", "PASS" if ok else "FAIL", " checks=", checks, " fighters=", rows.size(), " failures=", failures)
	router.quit_game(0 if ok else 1)


func _boot_to_main_menu() -> void:
	var main_scene := str(ProjectSettings.get_setting("application/run/main_scene"))
	change_scene_to_file(main_scene)
	check(await wait_scene(main_scene.get_file()), "boot_scene_loads")
	router.go("main_menu")
	check(await wait_scene("MainMenuScene.tscn"), "main_menu_loads")
	stages["boot_main_menu"] = true


func _select_roster() -> Array:
	router.go("fighter_select")
	if not await wait_scene("FighterSelectScene.tscn"):
		check(false, "fighter_select_loads")
		return []
	return current_scene.get("_roster").duplicate()


func _select_text() -> String:
	var text := ""
	for tile in current_scene.get("_tiles"):
		var name_label = tile.get_node_or_null("VBox/NameLabel")
		if name_label != null:
			text += str(name_label.text) + "\n"
	return text


func _locked_select() -> void:
	var roster := await _select_roster()
	check(roster.size() == Contract.SPECTRAL_ROUTES.size(), "locked_select_has_seven")
	for fid in Contract.SPECTRAL_ROUTES:
		check(fid in roster, "locked_select_has_" + fid)
	for fid in ["yin", "yang", "rosamere"]:
		check(fid not in roster, "locked_select_hides_" + fid)
	check(not Surfaces.contains_secret(_select_text()), "locked_select_hides_secret_name")
	stages["locked_select"] = roster


func _cosmic_select() -> void:
	check(campaign.progress["yin_unlocked"] and campaign.progress["yang_unlocked"], "kaia_grants_pair")
	check(not campaign.progress["rosamere_unlocked"], "kaia_does_not_grant_rosamere")
	var roster := await _select_roster()
	check(roster.size() == 9, "cosmic_select_has_nine")
	check("yin" in roster and "yang" in roster, "cosmic_select_has_pair")
	check("rosamere" not in roster, "cosmic_select_hides_rosamere")
	check(not Surfaces.contains_secret(_select_text()), "cosmic_select_hides_secret_name")
	stages["cosmic_select"] = roster


func _final_record() -> void:
	router.go("story")
	check(await wait_scene("StoryCampaignScene.tscn"), "story_scene_loads")
	var button := current_scene.find_child("OpenFinalRecord", true, false) as Button
	check(button != null and button.visible and not button.disabled, "final_record_button_visible")
	if button != null:
		button.pressed.emit()
		await frames(3)
	check(campaign.progress["rosamere_unlocked"], "final_record_grants_rosamere")
	check(int(campaign.progress["entitlements"]["rosamere"].get("grant_count", 0)) == 1, "one_rosamere_grant")
	stages["final_record"] = true


func _full_select() -> void:
	var roster := await _select_roster()
	check(roster.size() == 10, "full_select_has_ten")
	check("rosamere" in roster, "full_select_has_rosamere")
	check(state.public_fighter_name("rosamere") == "Rosamere", "rosamere_named_after_reveal")
	stages["full_select"] = roster


func _signed_reload() -> void:
	check(campaign.save_progress(), "signed_save")
	campaign.load_progress()


func _evidence(node: Dictionary, paired_index: int) -> Dictionary:
	var puppets: Dictionary = node.get("puppets", {})
	var yin: Array = puppets.get("yin", []) if puppets.get("yin") is Array else []
	var yang: Array = puppets.get("yang", []) if puppets.get("yang") is Array else []
	match str(node.get("objective_contract", "STOCK_WIN")):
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
			return {"objective_complete": true, "released": [yin_pick, yang_pick], "player_damage": {yin_pick: 40.0, yang_pick: 40.0}}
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
	return {}


func _earn(route_id: String) -> void:
	var entry: Dictionary = campaign.progress["routes"][route_id]
	entry["completed"] = []
	entry["receipts"] = {}
	var paired := 0
	for node in campaign.route_data(route_id).get("nodes", []):
		var node_id := str(node.get("id", ""))
		entry["completed"].append(node_id)
		if str(node.get("kind", "")) != "STORY_BATTLE":
			continue
		var evidence := _evidence(node, paired)
		if str(node.get("objective_contract", "")) == "PAIRED_RELEASE":
			paired += 1
		check(campaign.validate_objective(node, evidence), "validator_accepts_" + node_id)
		entry["receipts"][node_id] = {"node_id": node_id, "winner": 1, "token": "journey-" + node_id, "qualifying": true, "objective_evidence": evidence}
	campaign._rebuild_cursor(route_id)
	check(bool(campaign.progress["routes"][route_id].get("earned", false)), "route_earned_" + route_id)


func _opponent_for(fid: String) -> String:
	return "rook-ironside" if fid != "rook-ironside" else "ember-vale"


func _expected_move(fid: String, command: String) -> Dictionary:
	return Data.find_move_by_input(Data.load_moves(fid), command, false)


func _reset_pair(player, other, gap: float) -> void:
	var y: float = player.spawn_point.y
	player.position = Vector2(-60.0, y)
	other.position = Vector2(-60.0 + gap, y)
	player.velocity = Vector2.ZERO
	other.velocity = Vector2.ZERO
	player.facing = 1
	other.facing = -1
	player.move_runner.cancel()
	other.move_runner.cancel()
	player.state_machine.enter("idle")
	other.state_machine.enter("idle")
	player.shielding = false
	other.shielding = false


func _settle(player) -> void:
	for i in range(60):
		if player.is_on_floor() and player.state_machine.can_attack():
			break
		await physics_frame


func _battle_journey(fid: String) -> void:
	var start := failures.size()
	var row := {"fighter_id": fid, "opponent": _opponent_for(fid)}
	var roster := await _select_roster()
	if fid not in roster:
		check(false, "selectable:" + fid)
		return
	var select = current_scene
	select.set("_cursor", roster.find(fid))
	select._on_lock_in_pressed()
	select.set("_cursor", roster.find(_opponent_for(fid)))
	select._on_lock_in_pressed()
	check(select.can_start_match(), "lock_in:" + fid)
	state.mode = "versus"
	state.arcade_active = false
	state.p2_is_cpu = false
	state.hazards_enabled = false
	state.items_enabled = false
	state.stocks = 1
	state.match_timer_seconds = 600
	select._on_start_match_pressed()
	check(await wait_scene("StageSelectScene.tscn"), "stage_select:" + fid)
	check(state.p1_fighter_id == fid, "selection_payload:" + fid)
	current_scene._on_confirm_pressed()
	check(await wait_scene("BattleScene.tscn", 600), "battle_loads:" + fid)
	await frames(220)
	var battle = current_scene
	if battle == null or not ("fighter1" in battle):
		check(false, "battle_scene:" + fid)
		return
	var player = battle.fighter1
	var other = battle.fighter2
	check(player.fighter_id == fid, "battle_fighter:" + fid)
	row["model_source"] = str(player.model_3d.truth_flags().get("CURRENT_MODEL_SOURCE", "")) if player.model_3d != null else "NONE"
	other.controls_enabled = false
	other.is_cpu = false
	other.invincible = false
	player.invincible = false

	var x: float = player.position.x
	await press(["p1_right"], 10)
	check(player.position.x != x, "move:" + fid)
	await _settle(player)
	Input.action_press("p1_jump")
	var lift_frame := -1
	for i in range(30):
		await physics_frame
		if i == 3:
			Input.action_release("p1_jump")
		if player.velocity.y < 0.0 and not player.is_on_floor():
			lift_frame = i
			break
	Input.action_release("p1_jump")
	check(lift_frame >= 0, "jump:" + fid)
	row["jump_lift_frame"] = lift_frame
	await frames(90)

	_reset_pair(player, other, 400.0)
	await _settle(player)
	await press(["p1_attack"])
	check(str(player._current_move.get("move_id", "")) == "jab_1", "jab:" + fid)
	await frames(60)

	var special := _expected_move(fid, "special_neutral")
	var spawned := [0]
	var on_spawn := func(_p): spawned[0] += 1
	player.projectile_spawner.projectile_spawned.connect(on_spawn)
	_reset_pair(player, other, 400.0)
	await _settle(player)
	await press(["p1_special"])
	check(str(player._current_move.get("move_id", "")) == str(special.get("move_id", "?")), "neutral_special:" + fid)
	await frames(60)
	if special.get("projectile") is Dictionary and not (special.get("projectile") as Dictionary).is_empty():
		check(spawned[0] > 0, "projectile_spawned:" + fid)
	player.projectile_spawner.projectile_spawned.disconnect(on_spawn)
	row["neutral_special"] = str(special.get("move_id", ""))
	await frames(60)

	var grabs: Array = []
	var on_grab := func(info: Dictionary): grabs.append(str(info.get("result", "")))
	player.grab_event.connect(on_grab)
	_reset_pair(player, other, 34.0)
	other.damage_percent = 0.0
	await _settle(player)
	await press(["p1_grab"])
	for i in range(30):
		if player.state_machine.current_state == "grab_hold":
			break
		await physics_frame
	check("success" in grabs and player.grabbed_target == other, "grab_hold:" + fid)
	Input.action_press("p1_right")
	await frames(2)
	await press(["p1_attack"])
	Input.action_release("p1_right")
	await frames(40)
	check("throw" in grabs, "throw:" + fid)
	check(other.damage_percent > 0.0, "throw_damage:" + fid)
	check(player.grabbed_target == null and other.grabbed_by == null, "throw_releases_pair:" + fid)
	player.grab_event.disconnect(on_grab)
	row["grab_events"] = grabs.duplicate()
	await frames(90)

	var shield_events: Array = []
	var on_shield := func(info: Dictionary): shield_events.append(info.duplicate())
	player.shield_event.connect(on_shield)
	_reset_pair(player, other, 40.0)
	await _settle(player)
	await _settle(other)
	Input.action_press("p1_shield")
	await frames(12)
	var before: float = player.damage_percent
	other.training_play_move("jab_1")
	await frames(20)
	Input.action_release("p1_shield")
	check(player.damage_percent == before, "shield_blocks_damage:" + fid)
	check(bool(player._last_hit_result.get("blocked", false)) or not shield_events.is_empty(), "shield_contact:" + fid)
	player.shield_event.disconnect(on_shield)
	await frames(60)

	_reset_pair(player, other, 400.0)
	await _settle(player)
	player.aura = 100.0
	await press(["p1_attack"])
	check(str(player._current_move.get("move_id", "")) == "aura_burst", "super:" + fid)
	await frames(150)
	player.aura = 0.0

	other.stocks = 1
	other.position.x = float(battle.blast.get("right", 2000)) + 100.0
	check(await wait_scene("ResultsScene.tscn", 240), "results:" + fid)
	check(state.last_winner_slot == 1, "victory:" + fid)
	current_scene.on_back()
	await frames(6)
	row["ok"] = failures.size() == start
	row["failures"] = failures.slice(start)
	rows.append(row)
	print("EARNED_ROSTER_FIGHTER ", fid, " ", "PASS" if row["ok"] else "FAIL", " model=", row["model_source"], " special=", row.get("neutral_special", ""), " grab=", row.get("grab_events", []))


func _training_rosamere_pin() -> void:
	state.mode = "training"
	state.p1_fighter_id = "rosamere"
	state.p2_fighter_id = "rook-ironside"
	state.stage_id = "training-grid"
	router.go("training_battle")
	check(await wait_scene("TrainingBattleScene.tscn", 600), "training_battle_loads")
	await frames(120)
	var training = current_scene
	if training == null or not ("fighter1" in training) or training.fighter1 == null:
		check(false, "training_fighter")
		return
	check(training.fighter1.fighter_id == "rosamere", "training_uses_rosamere")
	var special := _expected_move("rosamere", "special_neutral")
	var entry := {"move_id": str(special.get("move_id", "")), "display_name": "Bloom Seed", "input_glyphs": {"compact": "Special"}, "damage": float(special.get("damage", 0.0))}
	training._on_training_pin(entry)
	check(str(training._pin_reminder.text).begins_with("PRACTICE: Bloom Seed"), "training_pin_prompt")
	await _settle(training.fighter1)
	await press(["p1_special"])
	check(str(training._pin_reminder.text).begins_with("MOVE STARTED: " + str(entry["move_id"])), "training_pin_observes_rosamere_special")
	stages["training_rosamere_pin"] = str(training._pin_reminder.text)
	router.go("main_menu")
	await wait_scene("MainMenuScene.tscn")


func _write_evidence() -> void:
	var path := output_dir.path_join("earned_roster_shipping_journey.json") if not output_dir.is_empty() else "user://earned_roster_shipping_journey_evidence.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({
		"ok": failures.is_empty(),
		"checks": checks,
		"failures": failures,
		"stages": stages,
		"fighters": rows,
		"story_receipts_are_fixtures": true,
		"human_playthrough": false,
		"exported_build": false,
		"HUMAN_ART_APPROVED": false,
		"RC2_READY": false,
		"V1_0_0_RELEASE_AUTHORIZED": false,
	}, "  ") + "\n")
	file.close()
