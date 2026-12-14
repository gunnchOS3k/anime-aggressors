extends SceneTree

## Drives Fighter._start_move_by_command and checks the pin reminder.
## The reminder changes only when MoveRunner reports that resolved move id.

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
	training._ensure_move_list_access()
	var pinned := {
		"move_id": "neutral_special_projectile",
		"display_name": "Neutral Special",
		"input_glyphs": {"compact": "Special"},
		"playable": true,
	}
	var other := {
		"move_id": "up_special_recovery",
		"display_name": "Recovery",
		"input_glyphs": {"compact": "Up+Special"},
		"playable": true,
	}
	check(_PinSuccess.pinned_prompt(pinned) != _PinSuccess.success_line(pinned), "prompt_distinct")
	training._on_training_pin(pinned)
	check(training._pin_reminder.text == _PinSuccess.pinned_prompt(pinned), "pin_sets_prompt")
	check(not training._pin_reminder.text.contains("SUCCESS"), "pin_is_not_success")

	fighter._start_move_by_command("special_up")
	check(fighter.move_runner.current_move_id() == "up_special_recovery", "resolver_started_other")
	check(training._pin_reminder.text == _PinSuccess.pinned_prompt(pinned), "mismatch_keeps_prompt")

	fighter._start_move_by_command("special_neutral")
	check(fighter.move_runner.current_move_id() == "neutral_special_projectile", "resolver_started_pin")
	check(training._pin_reminder.text == _PinSuccess.success_line(pinned), "match_sets_success")

	fighter._start_move_by_command("special_up")
	check(fighter.move_runner.current_move_id() == "up_special_recovery", "resolver_started_other_again")
	check(training._pin_reminder.text == _PinSuccess.success_line(pinned), "success_stays_pinned")

	training._on_training_pin(other)
	check(training._pin_reminder.text == _PinSuccess.pinned_prompt(other), "new_pin_restores_prompt")
	fighter._start_move_by_command("special_neutral")
	check(training._pin_reminder.text == _PinSuccess.pinned_prompt(other), "new_pin_ignores_other_move")
	fighter._start_move_by_command("special_up")
	check(fighter.move_runner.current_move_id() == "up_special_recovery", "resolver_started_new_pin")
	check(training._pin_reminder.text == _PinSuccess.success_line(other), "new_pin_matches")

	var blank := {"move_id": "", "display_name": "Blank", "input_glyphs": {"compact": ""}}
	training._on_training_pin(blank)
	fighter._start_move_by_command("special_neutral")
	check(training._pin_reminder.text == _PinSuccess.pinned_prompt(blank), "empty_pin_never_matches")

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
