extends "res://tests/integration/OwnedCanonicalHistory.gd"
## Public Training / real CharacterBody parity, not visual/client acceptance.
var armor_rows: Array = []
var armor_observations: Array = []
var rook_seat := 0
var first_difference := false
var armor_group := "all"

func run() -> void:
	await process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ordinary-output="): output = arg.trim_prefix("--ordinary-output=")
		if arg.begins_with("--armor-group="): armor_group = arg.trim_prefix("--armor-group=")
	if output.is_empty() or not OS.get_user_data_dir().get_file().begins_with("aa-native-"):
		push_error("Isolated public armor profile required"); quit(2); return
	if armor_group not in ["all","motion","contact","window","defense","correction","clock"]:
		push_error("Unknown bounded armor group"); quit(2); return
	trial_script = load("res://scripts/net/experimental/flat_combat_trial.gd")
	resim_script = load("res://scripts/net/experimental/flat_combat_resim.gd")
	check(trial_script != null and trial_script.can_instantiate(),"owned_combat_script_compiles")
	check(resim_script != null and resim_script.can_instantiate(),"owned_resim_script_compiles")
	if not failures.is_empty(): finish(); return
	var before := JSON.stringify(root.get_node("CampaignRuntime").progress)
	for pair in [["female","male"],["male","female"]]:
		bodies = pair
		for seat in range(2):
			choose_rook(seat)
			if armor_group in ["all","motion"]:
				for action in ["attack_forward","attack_dash"]:
					if not await armor_motion_case(action): finish(); return
			if armor_group in ["all","contact"]:
				for move_id in ["forward_tilt","dash_attack","jab_finisher"]:
					if not await armor_contact_case(move_id,true): finish(); return
					if not await armor_contact_case(move_id,false): finish(); return
	# Every authored frame, plus the closed bounds, not only post-recovery jab.
	bodies = ["male","female"]; choose_rook(0)
	if armor_group in ["all","window"]:
		for target_frame in range(7,15):
			if not await finisher_window_case(target_frame): finish(); return
	if armor_group in ["all","defense"]:
		if not await defense_case(false) or not await defense_case(true): finish(); return
	if armor_group in ["all","correction"]:
		if not await correction_case(): finish(); return
	if armor_group in ["all","clock"]:
		if not await clock_component_case(): finish(); return
	check(JSON.stringify(root.get_node("CampaignRuntime").progress) == before,"earned_Story_not_mutated_by_isolated_armor_tests")
	finish()

func choose_rook(seat: int) -> void:
	rook_seat = seat
	history_fighter = "rook-ironside" if seat == 0 else "juno-spark"
	history_opponent = "juno-spark" if seat == 0 else "rook-ironside"

func bind_trial(epoch_value: int) -> bool:
	trial = trial_script.new(); root.add_child(trial)
	var stage: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/stages/training-grid.json"))
	var ok: bool = trial.configure_from_live(battle.fighter1,battle.fighter2,stage,epoch_value,{},true,true,true)
	check(ok,"bind_actual_public_geometry_and_Rook_armor_contract")
	if not ok: return false
	check(trial.capture().schema == "flat_combat_trial/v5","armor_schema_v5")
	owned_inputs.clear(); history_native_contacts.clear(); armor_observations.clear(); first_difference = false
	for seat in range(2):
		var native = source_actor(seat); var owned = trial.actors[seat]
		native.hit_resolver.hit_confirmed.connect(func(a,d,info):
			history_native_contacts.append({"attacker":a.slot,"defender":d.slot,"info":info.duplicate(true)}))
		native.hit_landed.connect(func(info):
			if info.get("armor_block",false): armor_observations.append({"source":"production","info":info.duplicate(true),"state":native.state_machine.current_state,"velocity":native.velocity,"hitstop":native._hitstop,"damage":native.damage_percent,"stun":native.hitstun_remaining,"active":native.move_runner.active}))
		owned.hit_landed.connect(func(info):
			if info.get("armor_block",false): armor_observations.append({"source":"owned","info":info.duplicate(true),"state":owned.state_machine.current_state,"velocity":owned.velocity,"hitstop":owned._hitstop,"damage":owned.damage_percent,"stun":owned.hitstun_remaining,"active":owned.move_runner.active}))
	return true

func armor_parity() -> void:
	for seat in range(2):
		var n = source_actor(seat); var a = trial.actors[seat]
		if not first_difference and (n.move_runner.move_data != a.move_runner.move_data or n.combo_count != a.combo_count or not is_equal_approx(n.aura,a.aura)):
			first_difference = true
			armor_rows.append({"case":"first_difference","frame":trial.frame,"slot":seat+1,"native":{"move":n.move_runner.current_move_id(),"frame":n.move_runner.total_frame,"state":n.state_machine.current_state,"position":n.position,"velocity":n.velocity,"controls":n.controls_enabled,"cpu":n.is_cpu,"axis":n._read_axis(),"attack_held":Input.is_action_pressed("p%d_attack" % (seat+1)),"combo":n.combo_count,"aura":n.aura},"owned":a.capture(),"native_pair_roots":[battle.fighter1.position,battle.fighter2.position],"owned_pair_roots":[trial.actors[0].position,trial.actors[1].position]})
		check(source_actor(seat).armor_frames_remaining == trial.actors[seat].armor_frames_remaining,"exact_production_floating_armor_countdown_slot_%d" % (seat+1))
		histories_agree(seat)

func rook_step(request: Dictionary, opponent: Dictionary = {}) -> bool:
	var ok: bool = await seat_step(rook_seat,request,opponent)
	if ok: armor_parity()
	return ok

func prepare() -> bool:
	if not await fresh_training() or not bind_trial(2000 + armor_rows.size()): return false
	await physics_frame
	# Source actors become slot 2 AFTER _ready, which initializes facing. Use
	# genuine directional input to turn both actors toward one another; never
	# assign facing/positions to manufacture an incoming contact.
	if not await step_pair(command(0.5),command(-0.5)): return false
	for i in range(6):
		if not await step_pair(command(),command()): return false
	check(battle.fighter1.facing == 1 and battle.fighter2.facing == -1,"ordinary_input_establishes_opposing_facing")
	return true

func prepare_two_whiffed_jabs() -> bool:
	for i in range(2):
		if not await rook_step(action_input("attack_neutral",1 if rook_seat == 0 else -1)) or not await settle(): return false
	return true

func armor_motion_case(action: String) -> bool:
	if not await prepare(): return false
	var start: Dictionary = trial.capture()
	if not await rook_step(action_input(action,1 if rook_seat == 0 else -1)): return false
	var actor = trial.actors[rook_seat]
	var frames: int = int(actor.move_runner.move_data.armor_frames)
	check(actor.armor_frames_remaining == float(frames)/60.0,"authored_startup_armor_begins_on_move_start")
	var active: Dictionary = trial.capture()
	for i in range(42):
		if not await rook_step(command()): return false
	check(actor.armor_frames_remaining == 0.0,"armor_expires_via_production_tick_not_move_end")
	var end: Dictionary = trial.capture()
	check(trial.restore(active),"restore_live_remaining_armor")
	for row in owned_inputs:
		if row.frame > active.frame: check(trial.advance_owned(trial.epoch,row.frame,row.p1,row.p2),"replay_live_armor_tail")
	check(trial.capture() == end,"exact_replay_from_partially_elapsed_armor")
	for bad_value in [-0.01,1.0,NAN]:
		var bad: Dictionary = active.duplicate(true); bad.actors[rook_seat].armor_frames_remaining = bad_value
		check(not trial.restore(bad) and trial.capture() == end,"malformed_armor_restore_rejected_atomically")
	replay_exact(start,"armor_motion_" + action)
	armor_rows.append({"case":action,"body":actor.body_variant,"slot":rook_seat+1,"active":active,"end":end})
	trial.free(); trial = null
	return true

func armor_contact_case(move_id: String, during_armor: bool) -> bool:
	if not await prepare(): return false
	if move_id == "jab_finisher" and not await prepare_two_whiffed_jabs(): return false
	if not await approach(): return false
	var start: Dictionary = trial.capture()
	var action := "attack_neutral" if move_id == "jab_finisher" else "attack_forward" if move_id == "forward_tilt" else "attack_dash"
	var incoming_started := false
	var samples: Array = []
	for i in range(48):
		var own := action_input(action,1 if rook_seat == 0 else -1) if i == 0 else command()
		var incoming := command()
		# For expiry/interruption, schedule a genuine Juno startup so contact
		# arrives after armor. Never edit a timer, contact, position or stun.
		var actor = trial.actors[rook_seat]
		var lead := float(trial.actors[1-rook_seat].history_moves.jab_1.startup_frames) / 60.0
		if not incoming_started and ((during_armor and i == 0) or (not during_armor and i > 0 and actor.armor_frames_remaining <= lead)):
			incoming = action_input("attack_neutral",-1 if rook_seat == 0 else 1); incoming_started = true
		if not await rook_step(own,incoming): return false
		samples.append({"frame":trial.frame,"remaining":actor.armor_frames_remaining,"native_remaining":source_actor(rook_seat).armor_frames_remaining,"state":actor.state_machine.current_state})
	var events: Array = trial.events.filter(func(e):return e.get("attacker_id","") == "juno-spark")
	var native: Array = history_native_contacts.filter(func(e):return e.attacker == 2-rook_seat)
	check(incoming_started and events.size() == 1 and native.size() == 1,"one_incoming_contact_ledger_even_after_armor_expires")
	if events.size() == 1 and native.size() == 1:
		check(events[0].contact_result == ("armor" if during_armor else "hit") and native[0].info.contact_result == events[0].contact_result,"production_and_owned_armor_or_body_outcome")
		if during_armor:
			check(events[0].damage == 0.0 and events[0].hitstop_frames == 2,"armor_zero_damage_and_feedback_metadata")
			check(trial.actors[1-rook_seat].combo_count == 0 and not trial.actors[1-rook_seat].move_runner.confirmed_body_hit,"armor_does_not_grant_body_confirm_combo_or_cancel")
			check(armor_observations.size() == 2,"real_and_owned_armor_receive_observed")
			if armor_observations.size() == 2:
				var a: Dictionary = armor_observations[0].duplicate(true); var b: Dictionary = armor_observations[1].duplicate(true)
				a.erase("source"); b.erase("source"); a.erase("info"); b.erase("info")
				check(a == b and a.hitstop == 0.0 and a.damage == 0.0 and a.active,"armor_does_not_add_mechanical_hitstop_hurt_or_cancellation")
		else:
			check(trial.actors[rook_seat].damage_percent > 0.0 and not trial.actors[rook_seat].move_runner.active,"expired_armor_allows_real_body_damage_and_interruption")
			check(is_equal_approx(native[0].info.damage_applied,events[0].damage_applied),"post_armor_damage_unchanged_from_production")
	replay_exact(start,"contact_" + move_id + "_" + str(during_armor))
	armor_rows.append({"case":move_id,"during_armor":during_armor,"slot":rook_seat+1,"body":trial.actors[rook_seat].body_variant,"samples":samples,"receive":armor_observations.duplicate(true),"incoming":events})
	trial.free(); trial = null
	return true

func reach_second_jab_window(target_frame: int) -> bool:
	if not await approach(): return false
	var actor = trial.actors[rook_seat]
	var first := true; var second := false
	for i in range(110):
		var request := command()
		if first: request = action_input("attack_neutral",1 if rook_seat == 0 else -1); first = false
		elif not second and actor._hitstop <= 0.0 and actor.move_runner.can_cancel_to("jab_2"):
			request = action_input("attack_neutral",1 if rook_seat == 0 else -1); second = true
		if not await rook_step(request): return false
		if second and actor.move_runner.current_move_id() == "jab_2" and actor.move_runner.total_frame == 6:
			check(not actor.move_runner.can_cancel_to("jab_finisher"),"frame_6_before_authored_finisher_window")
		if second and actor.move_runner.current_move_id() == "jab_2" and actor.move_runner.total_frame == target_frame and actor._hitstop <= 0.0:
			check(actor.move_runner.confirmed_body_hit and source_actor(rook_seat).move_runner.confirmed_body_hit,"second_jab_has_real_body_confirm")
			return true
	check(false,"bounded_real_input_reaches_second_jab_window_%d" % target_frame)
	return false

func finisher_window_case(target_frame: int) -> bool:
	if not await prepare() or not await reach_second_jab_window(target_frame): return false
	var start: Dictionary = trial.capture()
	var actor = trial.actors[rook_seat]
	check(actor.move_runner.can_cancel_to("jab_finisher") and source_actor(rook_seat).move_runner.can_cancel_to("jab_finisher"),"authored_finisher_window_open_%d" % target_frame)
	if not await rook_step(action_input("attack_neutral",1)): return false
	check(actor.selected_move_id == "jab_finisher" and actor.attack_count == 3 and actor._jab_chain == 0,"hit_confirmed_finisher_owns_third_activation")
	check(actor.armor_frames_remaining == 4.0/60.0,"finisher_cancel_begins_exact_authored_armor")
	check(actor.authored_cancel_history.size() == 2 and actor.authored_cancel_history.back().move_frame == target_frame,"cancel_ledger_uses_actual_frame_%d" % target_frame)
	if not await settle(): return false
	replay_exact(start,"finisher_window_%d" % target_frame)
	armor_rows.append({"case":"finisher_window","move_frame":target_frame,"end":trial.capture()})
	trial.free(); trial = null
	return true

func defense_case(fresh_guard: bool) -> bool:
	if not await prepare() or not await approach(): return false
	if not fresh_guard:
		for i in range(12):
			if not await rook_step(command(),command(0.0,false,true)): return false
	for i in range(45):
		var guard := command(0.0,false,not fresh_guard)
		var actor = trial.actors[rook_seat]
		if fresh_guard and actor.move_runner.active and actor.move_runner.phase == "startup" and actor.move_runner.frame_in_phase >= int(actor.move_runner.move_data.startup_frames)-1: guard.shield = true
		if fresh_guard and trial.actors[1-rook_seat].shielding: guard.shield = true
		if not await rook_step(action_input("attack_forward",1) if i == 0 else command(),guard): return false
	check(trial.events.size() == 1 and trial.events[0].contact_result == ("parry" if fresh_guard else "shield"),"armored_attack_retains_Perfect_Guard_and_ordinary_block_counterplay")
	check(not trial.actors[rook_seat].move_runner.confirmed_body_hit,"defense_does_not_grant_body_cancel")
	armor_rows.append({"case":"defense","fresh":fresh_guard,"events":trial.events.duplicate(true)})
	trial.free(); trial = null
	return true

func correction_case() -> bool:
	if not await prepare() or not await reach_second_jab_window(7): return false
	var initial: Dictionary = trial.capture()
	var seats := [{"seat_id":1,"role":"human","peer_id":1,"fighter_id":history_fighter},{"seat_id":2,"role":"human","peer_id":2,"fighter_id":history_opponent}]
	for predicts_armor in [true,false]:
		check(trial.restore(initial),"restore_real_second_jab_confirm_before_correction")
		var replay = resim_script.new(); check(replay.bind(trial,seats),"bind_local_owned_armor_history")
		var neutral_jab := action_input("attack_neutral",1)
		var wrong := action_input("attack_up",1)
		var predicted: Dictionary = neutral_jab if predicts_armor else wrong
		var corrected: Dictionary = wrong if predicts_armor else neutral_jab
		var request_frame: int = trial.frame+1
		check(replay.advance_with_prediction(1,command(),predicted),"predict_finisher_or_declined_direction")
		check(replay.advance_with_prediction(1,command(),command()),"advance_live_armor_prediction")
		var result: Dictionary = replay.correct_remote_input(request_frame,0,corrected,trial.epoch)
		check(result.ok and result.rolled_back,"correct_input_through_actual_owned_world")
		check((trial.actors[0].armor_frames_remaining > 0.0) == (not predicts_armor),"correction_retires_or_restores_remaining_armor")
		check(trial.actors[0].attack_count == (2 if predicts_armor else 3) and trial.actors[0]._jab_chain == (2 if predicts_armor else 0),"corrected_activation_chain_stale_and_cancel_ownership")
		var end: Dictionary = trial.capture()
		check(replay.correct_remote_input(request_frame,0,corrected,trial.epoch).get("duplicate",false) and trial.capture() == end,"armor_confirmation_idempotent")
		check(not replay.correct_remote_input(request_frame,0,predicted,trial.epoch).ok and trial.capture() == end,"confirmed_armor_input_immutable")
		check(trial.restore(initial),"restore_for_confirmed_input_comparison")
		check(trial.advance(corrected,command()) and trial.advance(command(),command()) and trial.capture() == end,"armor_correction_matches_same_confirmed_input_reexecution")
		armor_rows.append({"case":"armor_correction","predicts_armor":predicts_armor,"result":result,"end":end})
	trial.free(); trial = null
	return true

func clock_component_case() -> bool:
	# Explicit trusted-state unit, not ordinary-play/contact evidence: the
	# authored startup armor expires before these normals can hit a guard.
	# A saved positive armor+hitstop combination still must replay correctly.
	if not await prepare() or not await rook_step(action_input("attack_forward",1)): return false
	var live: Dictionary = trial.capture()
	var actor = trial.actors[0]
	var remaining: float = actor.armor_frames_remaining
	actor.set_armor_frames(remaining * 0.5)
	source_actor(0).set_armor_frames(remaining * 0.5)
	check(actor.armor_frames_remaining == remaining and source_actor(0).armor_frames_remaining == remaining,"new_shorter_armor_does_not_shorten_existing_timer")
	var guard_script = load("res://scripts/combat/perfect_guard.gd")
	var frozen: Dictionary = live.duplicate(true)
	frozen.actors[0]._hitstop = float(guard_script.ATTACKER_STUN_FRAMES)/60.0
	check(trial.restore(frozen),"trusted_clock_fixture_restores_positive_armor_and_hitstop")
	var iterations := 0
	while actor._hitstop > 0.0 and iterations < 16:
		check(trial.advance(command(),command()),"advance_owned_frozen_clock")
		check(actor.armor_frames_remaining == remaining,"positive_hitstop_pauses_armor_countdown")
		iterations += 1
	check(actor._hitstop <= 0.0 and iterations > 0,"hitstop_expires_using_unrounded_production_arithmetic")
	check(trial.advance(command(),command()),"resume_after_hitstop")
	check(actor.armor_frames_remaining == maxf(0.0,remaining - 1.0/60.0),"armor_resumes_at_production_tick_after_freeze")
	check(trial.restore(live) and trial.capture() == live,"clock_unit_does_not_leave_seeded_state_installed")
	armor_rows.append({"case":"trusted_clock_component_only","ordinary_input_acceptance":false,"seeded_fields":["_hitstop"],"source_constant":"PerfectGuard.ATTACKER_STUN_FRAMES","frozen_steps":iterations,"live":live})
	trial.free(); trial = null
	return true

func finish() -> void:
	keys([])
	for seat in range(2): set_pair_input(seat,command())
	if is_instance_valid(trial): trial.free(); trial = null
	check(not armor_rows.is_empty(),"armor_coverage_completed_before_success")
	var data := {"PASS":failures.is_empty(),"group":armor_group,"checks":checks,"failures":failures,"armor_rows":armor_rows,"history_rows":history_rows,"scope":"Actual public Training CharacterBody/owned armor parity; declared idle opponents. Not original-art, strict-combo, independent-client, rendered/audio/device or shipping acceptance.","HUMAN":false,"RC2_READY":false,"V1_0_0_RELEASE_AUTHORIZED":false}
	var file := FileAccess.open(output.path_join("OWNED_ARMORED_ACTIONS.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(data,"  ")); file.close()
	print("OWNED_ARMORED_ACTIONS ","PASS" if failures.is_empty() else "FAIL"," checks=",checks.size()," failures=",failures)
	quit(0 if failures.is_empty() else 1)
