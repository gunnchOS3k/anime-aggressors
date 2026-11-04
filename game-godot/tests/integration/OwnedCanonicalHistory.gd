extends "res://tests/integration/OwnedCanonicalActions.gd"
## Real-engine acceptance fixture, NOT RUN until the shared resource gate opens.
## Public repository models, isolated Training profile and ordinary InputMap
## presses. No fabricated damage, confirms, positions, hitstun or unlock saves.
var history_fighter := "kaia-windrow"
var history_opponent := "juno-spark"
var history_rows: Array = []
var history_native_contacts: Array = []
var owned_inputs: Array = []
var native_start_frame := 0

func run() -> void:
	await process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ordinary-output="): output = arg.trim_prefix("--ordinary-output=")
		if arg.begins_with("--history-fighter="): history_fighter = arg.trim_prefix("--history-fighter=")
	var original := ["ember-vale","rook-ironside","juno-spark","kaia-windrow","nix-calder","orion-vell","vesper-nyx","yin","yang"]
	if output.is_empty() or history_fighter not in original or not OS.get_user_data_dir().get_file().begins_with("aa-native-"):
		push_error("Explicit original fighter and isolated history profile required"); quit(2); return
	if history_fighter == "juno-spark": history_opponent = "kaia-windrow"
	trial_script = load("res://scripts/net/experimental/flat_combat_trial.gd")
	resim_script = load("res://scripts/net/experimental/flat_combat_resim.gd")
	var story_before := JSON.stringify(root.get_node("CampaignRuntime").progress)
	for fighter in original:
		var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/moves/%s.json" % fighter))
		var before := var_to_bytes(manifest)
		var catalog: Dictionary = trial_script.canonical_history_catalog(manifest, fighter, "")
		check(catalog.has("jab_1") and catalog.has("jab_2"), fighter + ":canonical_first_and_second_jab")
		check(catalog.has("jab_finisher") == (fighter != "rook-ironside"), fighter + ":finisher_armor_not_stripped")
		check(var_to_bytes(manifest) == before, fighter + ":manifest_unchanged_by_catalog")
		registry_rows.append({"fighter":fighter,"move_ids":catalog.keys(),"scope":"source catalog only"})
	# This file can be run serially once per --history-fighter. Source selection
	# is declared fixture selection, never evidence of an earned Story unlock.
	for presentations in [["female","male"],["male","female"]]:
		bodies = presentations
		for seat in range(2):
			if not await neutral_history_case(seat): finish(); return
			if not await stale_window_case(seat): finish(); return
	bodies = ["female","male"]
	if not await authored_sequence_case(0): finish(); return
	if not await cancel_case(0, "body"): finish(); return
	for defense in ["whiff", "shield", "perfect_guard", "wrong_direction", "late", "heavy_chord"]:
		if not await cancel_case(0, defense): finish(); return
	if not await guarded_input_case(): finish(); return
	if not await stale_damage_case(): finish(); return
	if await fresh_training() and bind_trial(1501): correction_history_case()
	if history_fighter == "rook-ironside" and await fresh_training() and bind_trial(1502): unsupported_armor_case()
	check(JSON.stringify(root.get_node("CampaignRuntime").progress) == story_before, "isolated_fixture_does_not_change_earned_Story")
	finish()

func bind_trial(epoch_value: int) -> bool:
	trial = trial_script.new(); root.add_child(trial)
	var stage: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/stages/training-grid.json"))
	var ok: bool = trial.configure_from_live(battle.fighter1,battle.fighter2,stage,epoch_value,{},true,true)
	check(ok, "clean_source_bound_action_history")
	if ok:
		check(trial.capture().schema == "flat_combat_trial/v4", "history_schema_v4")
		owned_inputs.clear(); history_native_contacts.clear(); native_start_frame = Engine.get_physics_frames()
		for actor in [battle.fighter1,battle.fighter2]:
			actor.hit_resolver.hit_confirmed.connect(func(a,d,info):
				history_native_contacts.append({"attacker":a.slot,"defender":d.slot,"info":info.duplicate(true),"native_frame":Engine.get_physics_frames()}))
	return ok

func step_pair(first: Dictionary, second: Dictionary) -> bool:
	owned_inputs.append({"frame":trial.frame+1,"p1":first.duplicate(true),"p2":second.duplicate(true)})
	var ok: bool = await both_step(first, second)
	if not ok: check(false,"supported_history_step:" + trial.failure)
	return ok

func seat_step(seat: int, request: Dictionary, defense: Dictionary = {}) -> bool:
	var other := command() if defense.is_empty() else defense
	return await step_pair(request if seat == 0 else other, request if seat == 1 else other)

func source_actor(seat: int):
	return battle.fighter1 if seat == 0 else battle.fighter2

func histories_agree(seat: int) -> void:
	var native = source_actor(seat); var owned = trial.actors[seat]
	check(native._jab_chain == owned._jab_chain and native._recent_move_ids == owned._recent_move_ids, "production_chain_and_eight_move_history_parity")
	check(native.move_runner.activation_id == owned.attack_count and native.move_runner.move_data == owned.move_runner.move_data, "activation_ownership_and_resolved_values_match")
	check(native.combo_count == owned.combo_count and is_equal_approx(native.aura,owned.aura), "production_combo_scaling_counter_and_earned_aura_match")
	var actual: Array = []; var expected: Array = []
	for entry in native.authored_cancel_history:
		var row: Dictionary = entry.duplicate(true); row.erase("gameplay_frame"); actual.append(row)
	for entry in owned.authored_cancel_history:
		var row: Dictionary = entry.duplicate(true); row.erase("gameplay_frame"); expected.append(row)
	# Engine absolute physics frames and owned epoch frames are different clocks;
	# retain both in evidence, compare every semantic frame/window field.
	check(actual == expected, "actual_body_confirmed_cancel_history_matches_production")

func settle() -> bool:
	for i in range(80):
		if not await step_pair(command(),command()): return false
		if not trial.actors[0].move_runner.active and not trial.actors[1].move_runner.active and trial.actors[0]._hitstop <= 0.0 and trial.actors[1]._hitstop <= 0.0: return true
	check(false,"bounded_recovery_completed"); return false

func replay_exact(start: Dictionary, label: String) -> void:
	var end: Dictionary = trial.capture()
	check(trial.restore(start),label + ":restore_initial_history")
	for row in owned_inputs:
		if row.frame <= start.frame: continue
		if not trial.advance_owned(trial.epoch,row.frame,row.p1,row.p2): break
	check(trial.capture() == end,label + ":same_inputs_replay_exact_history_damage_cancels_and_intents")
	var poison: Dictionary = end.duplicate(true); poison.actors[0]._recent_move_ids.append("not-a-canonical-move")
	check(not trial.restore(poison) and trial.capture() == end,label + ":malformed_history_restore_is_atomic")
	poison = end.duplicate(true); poison.actors[0].action_held.attack = 1
	check(not trial.restore(poison) and trial.capture() == end,label + ":malformed_sampled_edge_restore_is_atomic")
	poison = end.duplicate(true); poison.schema = "flat_combat_trial/v3"
	check(not trial.restore(poison) and trial.capture() == end,label + ":initiating_only_snapshot_cannot_install_history")
	history_rows.append({"label":label,"start":start,"end":end,"native_contacts":history_native_contacts.duplicate(true)})

func neutral_history_case(seat: int) -> bool:
	if not await fresh_training() or not bind_trial(1200 + history_rows.size()): return false
	await physics_frame
	var start: Dictionary = trial.capture()
	var actor = trial.actors[seat]
	var count := 2 if not actor.history_moves.has("jab_finisher") else 4
	for index in range(count):
		if not await seat_step(seat,action_input("attack_neutral",1 if seat == 0 else -1)): return false
		check(actor.selected_move_id == ["jab_1","jab_2","jab_finisher","jab_1"][index], "production_neutral_chain_order")
		if not await settle(): return false
		histories_agree(seat)
	var chain: int = actor._jab_chain
	for i in range(120):
		if not await step_pair(command(),command()): return false
	check(actor._jab_chain == chain and source_actor(seat)._jab_chain == chain, "no_invented_idle_timeout_for_jab_chain")
	replay_exact(start,"neutral_" + actor.fighter_id + "_" + actor.body_variant)
	trial.free(); trial = null
	return true

func stale_window_case(seat: int) -> bool:
	if not await fresh_training() or not bind_trial(1250 + history_rows.size()): return false
	await physics_frame
	var start: Dictionary = trial.capture()
	# Up/down/Heavy are unarmored for all nine. Ten real whiffs prove FIFO
	# eviction without manufacturing damage or using an unsupported Rook tilt.
	var actions := ["attack_down","attack_up","attack_up","attack_up","attack_up","attack_up","attack_up","attack_up","attack_up","attack_down"]
	for action in actions:
		if not await seat_step(seat,action_input(action,1 if seat == 0 else -1)) or not await settle(): return false
		histories_agree(seat)
		for move_id in ["up_tilt","down_tilt"]:
			check(trial.actors[seat].stale_repeat_count(move_id) == source_actor(seat).stale_repeat_count(move_id),"production_stale_repeat_count_after_each_real_start")
	check(trial.actors[seat]._recent_move_ids.size() == 8 and trial.actors[seat].stale_repeat_count("down_tilt") == 0, "old_down_tilt_evicted_from_eight_move_window")
	check(trial.actors[seat].stale_repeat_count("up_tilt") == 6, "remaining_seven_up_tilts_include_current_history_window")
	replay_exact(start,"stale_" + trial.actors[seat].fighter_id + "_" + trial.actors[seat].body_variant)
	trial.free(); trial = null
	return true

func approach() -> bool:
	for i in range(180):
		if trial.actors[1].position.x - trial.actors[0].position.x < 61.0: break
		if not await step_pair(command(0.65),command()): return false
	for i in range(12):
		if not await step_pair(command(),command()): return false
	return true

func authored_sequence_case(seat: int) -> bool:
	if not await fresh_training() or not bind_trial(1290): return false
	await physics_frame
	if not await approach(): return false
	var actor = trial.actors[seat]
	var expected := ["jab_1"]
	# Recover the real named normal chain, not a new fighter taxonomy. Stop at
	# a special/armor/aerial boundary rather than substituting an attack.
	for i in range(4):
		var next := ""
		for window in actor.history_moves[expected.back()].get("cancel_windows",[]):
			var target := str(window.get("to",""))
			if actor.history_moves.has(target) and target not in expected and window.get("requires","") == "hit_confirm": next = target; break
		if next.is_empty(): break
		expected.append(next)
	var start: Dictionary = trial.capture()
	var fired := 0
	for i in range(160):
		var request := command()
		if fired == 0:
			request = action_input("attack_neutral",1 if seat == 0 else -1); fired += 1
		elif fired < expected.size() and actor._hitstop <= 0.0 and not bool(actor.current_input.attack) and actor.move_runner.can_cancel_to(expected[fired]):
			var source = source_actor(seat)
			check(source.move_runner.can_cancel_to(expected[fired]),"native_and_owned_named_window_eligibility_agree")
			request = action_input(str(actor.history_moves[expected[fired]].input_command),1 if seat == 0 else -1)
			fired += 1
		if not await seat_step(seat,request): return false
		if fired == expected.size(): break
	check(fired == expected.size() and actor.selected_move_id == expected.back(),"entire_admitted_authored_normal_sequence_executed")
	check(actor.authored_cancel_history.size() == expected.size() - 1,"each_authored_transition_has_real_body_confirmation_and_named_window")
	histories_agree(seat)
	if not await settle(): return false
	replay_exact(start,"authored_normal_sequence_" + actor.fighter_id)
	trial.free(); trial = null
	return true

func cancel_case(seat: int, kind: String) -> bool:
	if not await fresh_training() or not bind_trial(1300 + history_rows.size()): return false
	await physics_frame
	if kind != "whiff" and not await approach(): return false
	if kind == "shield":
		# Ordinary held blocking, aged beyond the fresh Perfect Guard window.
		for i in range(12):
			if not await seat_step(seat,command(),command(0.0,false,true)): return false
	var start: Dictionary = trial.capture()
	var actor = trial.actors[seat]
	var direction := 1 if seat == 0 else -1
	var target_id := "jab_2"
	var window_end := -1
	for window in actor.history_moves.jab_1.get("cancel_windows",[]):
		if window.get("to", "") == target_id: window_end = int(window.end)
	check(window_end > 0,"source_authors_jab_1_to_jab_2")
	var total := int(actor.history_moves.jab_1.startup_frames) + int(actor.history_moves.jab_1.active_frames) + int(actor.history_moves.jab_1.recovery_frames)
	if kind == "late" and window_end >= total - 1:
		history_rows.append({"label":"cancel_late","status":"NOT_APPLICABLE","reason":"No locked frame strictly beyond the source window before runner completion","fighter":actor.fighter_id})
		trial.free(); trial = null; return true
	var pressed := false; var requested := false
	for i in range(65):
		var attack := command()
		var defend := command(0.0,false,kind == "shield")
		if not pressed:
			attack = action_input("attack_neutral", direction); pressed = true
		elif kind == "perfect_guard" and actor.move_runner.phase == "startup" and actor.move_runner.frame_in_phase >= int(actor.move_runner.move_data.startup_frames) - 1:
			defend.shield = true
		if kind == "perfect_guard" and trial.actors[1-seat].shielding: defend.shield = true
		if pressed and not requested and actor.move_runner.total_frame > 0 and actor._hitstop <= 0.0:
			var eligible: bool = actor.move_runner.can_cancel_to(target_id)
			var late: bool = actor.move_runner.total_frame > window_end and not actor.state_machine.can_attack()
			var no_confirm: bool = kind in ["whiff","shield","perfect_guard"] and actor.move_runner.total_frame >= window_end - 2
			if (kind == "late" and late) or (kind in ["body","wrong_direction","heavy_chord"] and eligible) or no_confirm:
				attack = action_input("attack_down" if kind == "wrong_direction" else "attack_heavy" if kind == "heavy_chord" else "attack_neutral",direction)
				requested = true
		if requested and kind in ["whiff","shield","perfect_guard"]:
			# Hold the declined input through recovery: no invented input buffer.
			attack = action_input("attack_neutral",direction)
		if not await seat_step(seat,attack,defend): return false
		if kind == "body" and actor.attack_count >= 2: break
	check(requested,"bounded_real_input_reached_cancel_probe:" + kind)
	if kind == "body":
		check(actor.attack_count == 2 and actor.selected_move_id == target_id and actor.authored_cancel_history.size() == 1, "fresh_body_confirm_starts_only_authored_next_jab")
	else:
		check(actor.attack_count == 1 and actor.authored_cancel_history.is_empty(), "no_cancel_from_" + kind)
		if kind in ["shield","perfect_guard"]:
			check(not trial.events.is_empty() and trial.events[0].contact_result == ("parry" if kind == "perfect_guard" else "shield"), "actual_defense_outcome:" + kind)
		if kind == "whiff": check(not actor.move_runner.confirmed_body_hit,"whiff_never_confirms_cancel")
	histories_agree(seat)
	if not await settle(): return false
	replay_exact(start,"cancel_" + kind)
	trial.free(); trial = null
	return true

func guarded_input_case() -> bool:
	if not await fresh_training() or not bind_trial(1390): return false
	await physics_frame
	var start: Dictionary = trial.capture()
	var guarding := command(0.0,true,true)
	for i in range(6):
		if not await step_pair(guarding,command()): return false
	check(trial.actors[0].attack_count == 0 and not source_actor(0).move_runner.active, "held_guard_retains_action_ownership")
	check(not trial.actors[0].action_held.attack, "guard_does_not_consume_fallback_attack_read")
	if not await step_pair(command(0.0,true),command()): return false
	check(trial.actors[0].attack_count == 1 and source_actor(0).move_runner.current_move_id() == "jab_1", "guard_release_matches_production_held_attack_freshness")
	for i in range(45):
		if not await step_pair(command(0.0,true),command()): return false
	check(trial.actors[0].attack_count == 1 and source_actor(0).move_runner.activation_id == 1,"continued_hold_does_not_repeat_after_recovery")
	histories_agree(0)
	replay_exact(start,"guard_and_sampled_action_freshness")
	trial.free(); trial = null
	return true

func stale_damage_case() -> bool:
	# Source-level admission intentionally excludes Rook's armored forward tilt.
	if history_fighter == "rook-ironside": return true
	if not await fresh_training() or not bind_trial(1401): return false
	await physics_frame
	if not await approach(): return false
	var start: Dictionary = trial.capture()
	for i in range(2):
		if not await seat_step(0,action_input("attack_forward",1)) or not await settle(): return false
		histories_agree(0)
	check(history_native_contacts.size() == 2 and trial.events.size() == 2, "two_genuine_same_move_body_contacts_for_stale_damage")
	if history_native_contacts.size() == 2 and trial.events.size() == 2:
		for i in range(2):
			check(is_equal_approx(history_native_contacts[i].info.damage_applied,trial.events[i].damage_applied),"actual_stale_scaled_contact_damage_matches_production")
		check(trial.events[1].damage_applied < trial.events[0].damage_applied,"repeated_move_uses_real_stale_damage_rule")
	replay_exact(start,"stale_actual_damage")
	trial.free(); trial = null
	return true

func correction_history_case() -> void:
	var replay = resim_script.new()
	var seats := [{"seat_id":1,"role":"human","peer_id":1,"fighter_id":battle.fighter1.fighter_id},{"seat_id":2,"role":"human","peer_id":2,"fighter_id":battle.fighter2.fighter_id}]
	check(replay.bind(trial,seats),"bind_owned_history_fixture_not_independent_clients")
	check(replay.advance_confirmed(command(),action_input("attack_neutral",-1)),"confirmed_remote_first_jab")
	for i in range(35): check(replay.advance_confirmed(command(),command()),"finish_first_owned_jab")
	var checkpoint: Dictionary = trial.capture()
	var request_frame: int = trial.frame + 1
	var requested := action_input("attack_neutral",-1)
	check(replay.advance_with_prediction(0,command(),requested),"predict_second_remote_neutral")
	requested.up = true
	check(not replay.history.back().inputs[1].up,"caller_mutation_does_not_change_retained_action_input")
	for i in range(5): check(replay.advance_with_prediction(0,command(),command()),"bounded_prediction_after_second_action")
	check(trial.actors[1].selected_move_id == "jab_2" and trial.actors[1]._jab_chain == 2,"prediction_has_real_jab_history")
	var before: Dictionary = trial.capture()
	var rows: Array = replay.history.duplicate(true); var snaps: Dictionary = replay.snapshots.duplicate(true)
	var unsupported := action_input("attack_heavy",-1); unsupported.attack = false
	check(not replay.correct_remote_input(request_frame,1,unsupported,trial.epoch).ok and trial.capture() == before and replay.history == rows and replay.snapshots == snaps,"unsupported_special_correction_aborts_world_and_all_action_history")
	var replacement := action_input("attack_up",-1)
	var accepted: Dictionary = replay.correct_remote_input(request_frame,1,replacement,trial.epoch)
	check(accepted.ok and accepted.rolled_back and trial.actors[1].selected_move_id == "up_tilt" and trial.actors[1]._jab_chain == 1,"late_direction_correction_replaces_second_jab_without_advancing_chain")
	var corrected: Dictionary = trial.capture()
	check(replay.correct_remote_input(request_frame,1,replacement,trial.epoch).get("duplicate",false) and trial.capture() == corrected,"identical_confirmation_is_idempotent")
	check(not replay.correct_remote_input(request_frame,1,action_input("attack_down",-1),trial.epoch).ok and trial.capture() == corrected,"confirmed_action_history_is_immutable")
	check(trial.restore(checkpoint),"restore_before_corrected_action_history")
	check(trial.advance(command(),replacement),"execute_confirmed_alternative_direction")
	for i in range(5): check(trial.advance(command(),command()),"execute_confirmed_alternative_tail")
	check(trial.capture() == corrected,"corrected_history_matches_confirmed_input_reexecution")
	var bad: Dictionary = corrected.duplicate(true); bad.actors[1]._jab_chain = 3
	check(not trial.restore(bad) and trial.capture() == corrected,"invalid_chain_phase_cannot_partially_restore")
	check(not replay.shipping_backend_enabled(),"shipping_rollback_remains_disabled")
	history_rows.append({"label":"late_action_history_correction","checkpoint":checkpoint,"corrected":corrected,"reconciliation":accepted})
	trial.free(); trial = null

func unsupported_armor_case() -> void:
	# Real Rook manifest and source geometry, owned input execution only. Native
	# Rook armor is not disabled or activated to disguise unsupported parity.
	var replay = resim_script.new()
	check(replay.bind(trial,[{"seat_id":1,"role":"human","peer_id":1,"fighter_id":history_fighter},{"seat_id":2,"role":"human","peer_id":2,"fighter_id":history_opponent}]),"Rook_owned_history_binding")
	for i in range(2):
		check(replay.advance_confirmed(action_input("attack_neutral",1),command()),"Rook_supported_jab_history")
		for j in range(35): check(replay.advance_confirmed(command(),command()),"Rook_real_runner_recovery")
	var before: Dictionary = trial.capture()
	var retained: Array = replay.history.duplicate(true)
	var snapshots: Dictionary = replay.snapshots.duplicate(true)
	check(trial.actors[0]._jab_chain == 2 and trial.actors[0].selected_move_id == "jab_2","Rook_finisher_requested_at_authored_chain_position")
	check(not replay.advance_confirmed(action_input("attack_neutral",1),command()) and trial.capture() == before and replay.history == retained and replay.snapshots == snapshots,"armored_finisher_rejected_atomically_without_consuming_jab_chain")
	history_rows.append({"label":"Rook_armored_finisher_explicitly_unsupported","state":before,"scope":"owned world only; not native armor acceptance"})
	trial.free(); trial = null

func fresh_training() -> bool:
	keys([])
	for seat in range(2): set_pair_input(seat,command())
	var previous = current_scene
	var gs = root.get_node("GameState")
	gs.begin_training(); gs.p1_fighter_id = history_fighter; gs.p2_fighter_id = history_opponent
	gs.p1_body_variant = bodies[0]; gs.p2_body_variant = bodies[1]
	gs.training_dummy_mode = "idle"; gs.stage_id = "training-grid"
	root.get_node("SceneRouter").go("training_battle")
	for i in range(180):
		await process_frame
		if current_scene != previous and route_is("TrainingBattleScene.tscn"): break
	if current_scene == previous or not route_is("TrainingBattleScene.tscn"):
		check(false,"fresh_public_history_Training_scene"); return false
	battle = current_scene
	await frames(120)
	check(battle.fighter1.fighter_id == history_fighter and battle.fighter2.fighter_id == history_opponent,"requested_source_identity_not_substituted")
	return battle.fighter1.fighter_id == history_fighter and battle.fighter2.fighter_id == history_opponent

func finish() -> void:
	keys([])
	for seat in range(2): set_pair_input(seat,command())
	if is_instance_valid(trial): trial.free(); trial = null
	var result := {"PASS":failures.is_empty(),"checks":checks,"failures":failures,"fighter":history_fighter,"opponent":history_opponent,"source_catalogs":registry_rows,"history_rows":history_rows,"scope":"Public Training ordinary-input action history; declared idle opponent and isolated developer selection. No earned campaign, guaranteed-combo, active CPU, independent-client, native-art/audio/device or shipping rollback acceptance.","HUMAN":false,"RC2_READY":false,"V1_0_0_RELEASE_AUTHORIZED":false}
	var file := FileAccess.open(output.path_join("OWNED_CANONICAL_HISTORY.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(result,"  ")); file.close()
	print("OWNED_CANONICAL_HISTORY ","PASS" if failures.is_empty() else "FAIL"," checks=",checks.size()," failures=",failures)
	quit(0 if failures.is_empty() else 1)
