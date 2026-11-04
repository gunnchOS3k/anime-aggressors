extends "res://tests/integration/BodyVerticalReplay.gd"
## Pending real-engine acceptance, using isolated public Training scenes.
## This is not an ENet/client-count, active-opponent, native art or shipping
## rollback test. No positions, damage, timings, unlocks or move grants change.
var bodies := ["female", "male"]
var action_rows: Array = []
var registry_rows: Array = []
var trial_script
var resim_script

func run() -> void:
	await process_frame # Production dependencies load AFTER the autoloads.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ordinary-output="): output = arg.trim_prefix("--ordinary-output=")
	if output.is_empty() or not OS.get_user_data_dir().get_file().begins_with("aa-native-"):
		push_error("Isolated canonical-action profile required"); quit(2); return
	trial_script = load("res://scripts/net/experimental/flat_combat_trial.gd")
	resim_script = load("res://scripts/net/experimental/flat_combat_resim.gd")
	var story_before := JSON.stringify(root.get_node("CampaignRuntime").progress)
	audit_source_registries()
	for presentations in [["female", "male"], ["male", "female"]]:
		bodies = presentations
		for seat in range(2):
			for action in trial_script.GROUND_COMMANDS:
				if not await native_action_case(seat, action): finish(); return
	# Heavy contact uses real approach and collision, not just routing at range.
	bodies = ["female", "male"]
	for seat in range(2):
		if not await heavy_contact_case(seat, false): finish(); return
		if not await heavy_contact_case(seat, true): finish(); return
	if await fresh_training(): await correction_cases()
	check(JSON.stringify(root.get_node("CampaignRuntime").progress) == story_before, "no_earned_Story_or_unlock_mutation")
	finish()

func audit_source_registries() -> void:
	# Source availability/capability only, distinct from the native Kaia/Juno
	# cases below. Rosamere remains Cursor-owned; no substitute manifest.
	var fighters := ["ember-vale", "rook-ironside", "juno-spark", "kaia-windrow", "nix-calder", "orion-vell", "vesper-nyx", "yin", "yang"]
	if FileAccess.file_exists("res://data/moves/rosamere.json"): fighters.append("rosamere")
	for fighter in fighters:
		var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/moves/%s.json" % fighter))
		var before := var_to_bytes(manifest)
		var registry: Dictionary = trial_script.canonical_registry(manifest, fighter, "")
		var admitted: Array = []; var excluded: Array = []
		for action in trial_script.GROUND_COMMANDS:
			if registry.has(action):
				admitted.append({"command":action, "move":registry[action]})
				check(registry[action].input_command == action, fighter + ":canonical_command_identity:" + action)
			else: excluded.append(action)
		check(var_to_bytes(manifest) == before, fighter + ":source_manifest_unmodified")
		check(registry.has("attack_neutral") and registry.attack_neutral.move_id == "jab_1", fighter + ":first_neutral_not_jab_chain_substitution")
		if fighter == "rook-ironside":
			check(not registry.has("attack_forward") and not registry.has("attack_dash"), "Rook_armored_normals_fail_closed_without_stripping_armor")
		registry_rows.append({"fighter":fighter,"admitted":admitted,"excluded":excluded,"scope":"source capability only"})
	var request := action_input("attack_up", 1)
	request.axis = 1.0
	check(trial_script.grounded_command(request, false) == "attack_dash", "production_dash_precedes_up")
	request.axis = 0.0; request.down = true
	check(trial_script.grounded_command(request, false) == "attack_up", "production_up_precedes_down")
	check(trial_script.grounded_command(request, true) == "attack_heavy", "fresh_heavy_chord_precedes_direction")

func bind_trial(epoch_value: int) -> bool:
	trial = trial_script.new(); root.add_child(trial)
	var stage: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/stages/training-grid.json"))
	var ok: bool = trial.configure_from_live(battle.fighter1, battle.fighter2, stage, epoch_value, {}, true)
	check(ok, "clean_public_BASE_geometry_and_manifest_binding")
	if ok: check(trial.capture().schema == "flat_combat_trial/v3", "canonical_snapshot_schema_v3")
	return ok

func native_action_case(seat: int, action: String) -> bool:
	if not await fresh_training() or not bind_trial(900 + action_rows.size()): return false
	await physics_frame
	var start: Dictionary = trial.capture()
	var request := action_input(action, 1 if seat == 0 else -1)
	var first: Dictionary = request if seat == 0 else command()
	var second: Dictionary = request if seat == 1 else command()
	if not await both_step(first, second): check(false, trial.failure); return false
	var actor = trial.actors[seat]
	var native = battle.fighter1 if seat == 0 else battle.fighter2
	check(actor.selected_command == action and actor.attack_count == 1, "owned_public_input_selects:" + action)
	check(native.move_runner.move_data == actor.move_runner.move_data and native.move_runner.active, "actual_public_Training_resolves_identical_move_values:" + action)
	check(native.facing == actor.facing and actor.facing == (1 if seat == 0 else -1), "both_source_facing_orientations:" + action)
	var selected: Dictionary = actor.move_runner.move_data.duplicate(true)
	var rows: Array = [{"frame":trial.frame,"p1":first.duplicate(true),"p2":second.duplicate(true)}]
	# Holding the original chord must not generate a second activation or
	# reinterpret a held Special as a fresh special attack.
	if not await both_step(first, second): check(false, trial.failure); return false
	rows.append({"frame":trial.frame,"p1":first.duplicate(true),"p2":second.duplicate(true)})
	var duration := int(selected.startup_frames) + int(selected.active_frames) + int(selected.recovery_frames) + 3
	for i in range(duration):
		rows.append({"frame":trial.frame + 1,"p1":command(),"p2":command()})
		if not await both_step(command(), command()): check(false, trial.failure); return false
	var end: Dictionary = trial.capture()
	check(actor.attack_count == 1 and not actor.move_runner.active and actor.state_machine.can_attack(), "held_input_then_natural_recovery:" + action)
	check(trial.events.size() == 1 and trial.events[0].contact_result == "whiff" and trial.events[0].move_id == selected.move_id, "one_authoritative_whiff_at_real_spawn_spacing:" + action)
	check(trial.restore(start), "restore_pre_action_whole_world:" + action)
	for row in rows:
		if not trial.advance_owned(trial.epoch, row.frame, row.p1, row.p2): break
	check(trial.capture() == end, "exact_selected_move_runner_whiff_and_recovery_replay:" + action)
	var invalid: Dictionary = end.duplicate(true)
	invalid.actors[seat].selected_command = "not_a_canonical_action"
	check(not trial.restore(invalid) and trial.capture() == end, "forged_selected_command_rejected_atomically")
	invalid = end.duplicate(true); invalid.schema = "flat_combat_trial/v2"
	check(not trial.restore(invalid) and trial.capture() == end, "old_schema_cannot_install_action_state")
	action_rows.append({"slot":seat + 1,"fighter":actor.fighter_id,"body":actor.body_variant,"facing":actor.facing,"command":action,"resolved_move":selected,"start":start,"end":end})
	trial.free(); trial = null
	return true

func heavy_contact_case(seat: int, guard: bool) -> bool:
	if not await fresh_training() or not bind_trial(1000 + action_rows.size()): return false
	await physics_frame
	# Same ordinary approach used by the preserved body-contact test. Never
	# reposition a fighter or edit collision to manufacture a contact.
	for i in range(180):
		if trial.actors[1].position.x - trial.actors[0].position.x < 61.0: break
		if not await both_step(command(0.65), command()): check(false, trial.failure); return false
	for i in range(12):
		if not await both_step(command(), command()): check(false, trial.failure); return false
	var native_hits: Array = []
	var native_attacker = battle.fighter1 if seat == 0 else battle.fighter2
	var native_defender = battle.fighter2 if seat == 0 else battle.fighter1
	native_attacker.hit_resolver.hit_confirmed.connect(func(a,d,info):
		native_hits.append({"attacker":a.fighter_id,"defender":d.fighter_id,"info":info.duplicate(true),"hitstop":d._hitstop}))
	var start: Dictionary = trial.capture()
	var rows: Array = []
	for i in range(52):
		var attacking := action_input("attack_heavy", 1 if seat == 0 else -1) if i < 2 else command()
		var defending := command(0.0, false, guard)
		var first: Dictionary = attacking if seat == 0 else defending
		var second: Dictionary = defending if seat == 0 else attacking
		rows.append({"frame":trial.frame + 1,"p1":first,"p2":second})
		if not await both_step(first, second): check(false, trial.failure); return false
	var end: Dictionary = trial.capture()
	check(native_hits.size() == 1 and trial.events.size() == 1, "one_real_heavy_contact_per_activation_slot_%d_guard_%s" % [seat + 1,str(guard)])
	if native_hits.size() == 1 and trial.events.size() == 1:
		var actual: Dictionary = native_hits[0].info
		var owned: Dictionary = trial.events[0]
		check(actual.move_id == "heavy_attack" and actual.contact_result == owned.contact_result and owned.contact_result == ("shield" if guard else "hit"), "actual_heavy_body_or_shield_authority")
		check(is_equal_approx(float(actual.damage_applied), float(owned.damage_applied)) and actual.actual_launch.is_equal_approx(owned.actual_launch) and actual.hitstop_frames == owned.hitstop_frames and actual.move_frame == owned.move_frame, "production_heavy_damage_launch_contact_frame_and_finalized_hitstop_parity")
		check(is_equal_approx(native_defender.damage_percent, trial.actors[1-seat].damage_percent) and is_equal_approx(native_defender.shield_health, trial.actors[1-seat].shield_health), "production_heavy_body_and_shield_meters_agree")
	check(trial.restore(start), "heavy_contact_snapshot_restores")
	for row in rows:
		if not trial.advance_owned(trial.epoch, row.frame, row.p1, row.p2): break
	check(trial.capture() == end, "heavy_contact_replays_without_duplicate_damage_or_intents")
	action_rows.append({"slot":seat + 1,"command":"attack_heavy","guard":guard,"native_contacts":native_hits,"start":start,"end":end})
	trial.free(); trial = null
	return true

func correction_cases() -> void:
	if not bind_trial(1101): return
	var replay = resim_script.new()
	var seats := [{"seat_id":1,"role":"human","peer_id":1,"fighter_id":battle.fighter1.fighter_id},{"seat_id":2,"role":"human","peer_id":2,"fighter_id":battle.fighter2.fighter_id}]
	check(replay.bind(trial, seats), "bind_two_declared_owned_seats_not_client_acceptance")
	var requested := action_input("attack_heavy", -1)
	check(replay.advance_with_prediction(0, command(), requested), "predict_remote_heavy_through_real_action_router")
	requested.up = true
	check(not replay.history[0].inputs[1].up, "caller_input_mutation_cannot_rewrite_retained_history")
	for i in range(6): check(replay.advance_with_prediction(0, command(), command()), "advance_bounded_predicted_history")
	var before: Dictionary = trial.capture()
	var history: Array = replay.history.duplicate(true)
	var snapshots: Dictionary = replay.snapshots.duplicate(true)
	var unsupported := action_input("attack_heavy", -1); unsupported.attack = false
	var rejected: Dictionary = replay.correct_remote_input(1, 1, unsupported, trial.epoch)
	check(not rejected.ok and trial.capture() == before and replay.history == history and replay.snapshots == snapshots, "unsupported_special_correction_aborts_entire_world_and_history")
	var replacement := action_input("attack_up", -1)
	var accepted: Dictionary = replay.correct_remote_input(1, 1, replacement, trial.epoch)
	check(accepted.ok and accepted.rolled_back and trial.actors[1].selected_command == "attack_up" and trial.actors[1].move_runner.current_move_id() == "up_tilt", "late_input_replaces_actual_remote_heavy_with_canonical_up_tilt")
	var corrected: Dictionary = trial.capture()
	check(replay.correct_remote_input(1, 1, replacement, trial.epoch).get("duplicate", false) and trial.capture() == corrected, "identical_confirmation_is_idempotent")
	check(not replay.correct_remote_input(1, 1, action_input("attack_down", -1), trial.epoch).ok and trial.capture() == corrected, "confirmed_action_cannot_be_rewritten")
	var oracle = trial_script.new(); root.add_child(oracle)
	var stage: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/stages/training-grid.json"))
	check(oracle.configure_from_live(battle.fighter1,battle.fighter2,stage,1101,{},true), "independent_clean_world_uses_same_source_registry")
	for i in range(7):
		check(oracle.advance(command(), replacement if i == 0 else command()), "independent_confirmed_action_history")
	check(oracle.portable_state_checksum() == trial.portable_state_checksum(), "corrected_world_matches_independent_confirmed_action_execution")
	# A second action is intentionally not approximated by stale/jab-chain zero.
	for i in range(40):
		if not replay.advance_confirmed(command(), command()): break
	before = trial.capture(); history = replay.history.duplicate(true)
	check(not replay.advance_confirmed(command(), action_input("attack_neutral", -1)) and trial.capture() == before and replay.history == history, "second_initiating_action_rejected_without_mutating_committed_world")
	check(not replay.shipping_backend_enabled(), "shipping_combat_backend_stays_disabled")
	var malicious := command(); malicious["move_id"] = "heavy_attack"
	check(not trial.valid_input(malicious), "inputs_cannot_grant_arbitrary_move_ids")
	check(not trial.valid_input({"axis":0.0,"attack":true,"shield":false,"jump":false,"up":false,"down":false,"special":1}), "non_boolean_chord_rejected_before_mutation")
	oracle.free(); trial.free(); trial = null

func action_input(action: String, direction: int) -> Dictionary:
	var input := command()
	input["special"] = action == "attack_heavy"
	input.attack = true
	input.axis = float(direction) * (1.0 if action == "attack_dash" else 0.5 if action == "attack_forward" else 0.0)
	input.up = action == "attack_up"; input.down = action == "attack_down"
	return input

func fresh_training() -> bool:
	keys([])
	for seat in range(2): set_pair_input(seat, command())
	var previous = current_scene
	var gs = root.get_node("GameState")
	gs.begin_training(); gs.p1_fighter_id = "kaia-windrow"; gs.p2_fighter_id = "juno-spark"
	gs.p1_body_variant = bodies[0]; gs.p2_body_variant = bodies[1]
	gs.training_dummy_mode = "idle"; gs.stage_id = "training-grid"
	root.get_node("SceneRouter").go("training_battle")
	for i in range(180):
		await process_frame
		if current_scene != previous and route_is("TrainingBattleScene.tscn"): break
	if not route_is("TrainingBattleScene.tscn") or current_scene == previous:
		check(false,"fresh_real_Training_scene"); return false
	battle = current_scene
	await frames(120)
	return true

func set_pair_input(index: int, input: Dictionary) -> void:
	super.set_pair_input(index, input)
	var old: Dictionary = pair_inputs[index]
	var strength := 1.0 if bool(input.get("special",false)) else 0.0
	if strength != float(old.get("special",0.0)):
		if strength > 0.0: Input.action_press("p%d_special" % (index + 1))
		else: Input.action_release("p%d_special" % (index + 1))
		old["special"] = strength
	pair_inputs[index] = old

func finish() -> void:
	keys([])
	for seat in range(2): set_pair_input(seat, command())
	if is_instance_valid(trial): trial.free(); trial = null
	var result := {"PASS":failures.is_empty(),"checks":checks,"failures":failures,"registry_rows":registry_rows,"action_rows":action_rows,"scope":"Source registries plus real public Kaia/Juno Training inputs in both bodies/facings; bounded owned-action correction. No active CPU, ENet/client-count, shipping rollback, art, audio, device or human acceptance.","HUMAN_ART_APPROVED":false,"RC2_READY":false,"V1_0_0_RELEASE_AUTHORIZED":false}
	var file := FileAccess.open(output.path_join("OWNED_CANONICAL_ACTIONS.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(result,"  ")); file.close()
	print("OWNED_CANONICAL_ACTIONS ","PASS" if failures.is_empty() else "FAIL"," checks=",checks.size()," failures=",failures)
	quit(0 if failures.is_empty() else 1)
