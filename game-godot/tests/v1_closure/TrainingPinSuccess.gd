extends SceneTree

## Drives Fighter._start_move_by_command and checks the pin reminder.
## The reminder changes only when MoveRunner reports that resolved move id.
## Training reports the start and waits for confirmed contact on damaging moves;
## Versus move-list pins report success on start.

const _PinSuccess = preload("res://scripts/training/pin_success.gd")

var failures: Array = []


func _init() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)
		push_error(label)


func _run() -> void:
	create_timer(45).timeout.connect(func(): quit(2))
	await process_frame
	var fighter = load("res://scenes/fighters/Fighter.tscn").instantiate()
	root.add_child(fighter)
	await process_frame
	fighter.configure("ember-vale", 1, false, 99, Vector2.ZERO)
	fighter.controls_enabled = false
	fighter.set_physics_process(false)
	check(fighter.move_runner != null and fighter.move_runner.has_signal("move_started"), "move_runner_signal")

	var training = load("res://scripts/training/training_battle_scene.gd").new()
	training.fighter1 = fighter
	var training_hud := CanvasLayer.new()
	root.add_child(training_hud)
	training.hud = training_hud
	training._ensure_move_list_access()
	# Same connection TrainingBattleScene makes for each spawned actor.
	var practice_started: Callable = training._practice_move_started.bind(fighter)
	fighter.move_runner.move_started.connect(practice_started)
	var pinned := {
		"move_id": "neutral_special_projectile",
		"display_name": "Neutral Special",
		"input_glyphs": {"compact": "Special"},
		"damage": 8.0,
		"playable": true,
	}
	var other := {
		"move_id": "up_special_recovery",
		"display_name": "Recovery",
		"input_glyphs": {"compact": "Up+Special"},
		"damage": 0.0,
		"playable": true,
	}
	check(_PinSuccess.pinned_prompt(pinned) != _PinSuccess.success_line(pinned), "prompt_distinct")
	training._on_training_pin(pinned)
	var practice_prompt: String = training._pin_reminder.text
	check(practice_prompt.begins_with("PRACTICE: Neutral Special  Special"), "pin_sets_prompt")
	check(practice_prompt.contains("land a confirmed hit"), "damaging_pin_waits_for_contact")

	fighter._start_move_by_command("special_up")
	check(fighter.move_runner.current_move_id() == "up_special_recovery", "resolver_started_other")
	check(training._pin_reminder.text == practice_prompt, "mismatch_keeps_prompt")

	fighter._start_move_by_command("special_neutral")
	check(fighter.move_runner.current_move_id() == "neutral_special_projectile", "resolver_started_pin")
	check(training._pin_reminder.text == "MOVE STARTED: neutral_special_projectile · awaiting actual contact", "match_reports_start_not_hit")

	fighter._start_move_by_command("special_up")
	check(fighter.move_runner.current_move_id() == "up_special_recovery", "resolver_started_other_again")
	check(training._pin_reminder.text.begins_with("MOVE STARTED: neutral_special_projectile"), "start_stays_pinned")

	training._on_training_pin(other)
	var other_prompt: String = training._pin_reminder.text
	check(other_prompt.begins_with("PRACTICE: Recovery") and other_prompt.contains("perform the action"), "new_pin_restores_prompt")
	fighter._start_move_by_command("special_neutral")
	check(training._pin_reminder.text == other_prompt, "new_pin_ignores_other_move")
	fighter._start_move_by_command("special_up")
	check(fighter.move_runner.current_move_id() == "up_special_recovery", "resolver_started_new_pin")
	check(training._pin_reminder.text == "MOVE STARTED: up_special_recovery · action observed", "new_pin_matches")

	var blank := {"move_id": "", "display_name": "Blank", "input_glyphs": {"compact": ""}}
	training._on_training_pin(blank)
	var blank_prompt: String = training._pin_reminder.text
	fighter._start_move_by_command("special_neutral")
	check(training._pin_reminder.text == blank_prompt, "empty_pin_never_matches")
	fighter.move_runner.move_started.disconnect(practice_started)

	var battle = load("res://scripts/battle/battle_scene.gd").new()
	var hud := CanvasLayer.new()
	root.add_child(hud)
	battle.hud = hud
	battle.fighter1 = fighter
	battle._on_move_list_pin(pinned)
	check(battle._training_pin_label.text == _PinSuccess.try_prompt(pinned), "battle_pin_sets_prompt")
	fighter._start_move_by_command("special_up")
	check(battle._training_pin_label.text == _PinSuccess.try_prompt(pinned), "battle_mismatch_keeps_prompt")
	fighter._start_move_by_command("special_neutral")
	check(fighter.move_runner.current_move_id() == "neutral_special_projectile", "battle_resolver_started_pin")
	check(battle._training_pin_label.text == _PinSuccess.success_line(pinned), "battle_match_sets_success")
	fighter._start_move_by_command("special_up")
	check(battle._training_pin_label.text == _PinSuccess.success_line(pinned), "battle_success_stays_pinned")

	print("TRAINING_PIN_SUCCESS ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	fighter.queue_free()
	training.free()
	battle.free()
	quit(0 if failures.is_empty() else 1)
