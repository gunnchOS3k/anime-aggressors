extends SceneTree
## Pending runtime: successful grab acquisition retires the grab MoveRunner while
## GRAB_HOLD owns the pair. Throws still start via execute_throw / move_runner.

const Data = preload("res://scripts/data/data_loader.gd")
const ThrowResolver = preload("res://scripts/combat/throw_resolver.gd")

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
	var owner = load("res://scenes/fighters/Fighter.tscn").instantiate()
	var victim = load("res://scenes/fighters/Fighter.tscn").instantiate()
	root.add_child(owner)
	root.add_child(victim)
	await process_frame
	owner.configure("ember-vale", 1, false, 99, Vector2(-40, 240))
	victim.configure("juno-spark", 2, false, 99, Vector2(-8, 240))
	owner.facing = 1
	victim.facing = -1
	owner.controls_enabled = false
	victim.controls_enabled = false
	owner.set_physics_process(false)
	victim.set_physics_process(false)

	var manifest: Dictionary = Data.load_moves(owner.fighter_id)
	var grab_move: Dictionary = Data.find_move(manifest, "grab")
	check(not grab_move.is_empty(), "grab_move_data")

	owner.move_runner.start_move(grab_move, owner)
	check(owner.move_runner.active and owner.move_runner.current_move_id() == "grab", "grab_runner_started")

	owner.grabbed_target = victim
	victim.grabbed_by = owner
	owner._grab_acquisition_activation = owner.move_runner.activation_id
	owner.state_machine.enter("grab_hold")
	victim.state_machine.enter("grab_hold")
	owner._cancel_grab_runner()

	check(not owner.move_runner.active, "grab_runner_retired_at_hold")
	check(owner.state_machine.current_state == "grab_hold", "hold_state_preserved")
	check(owner.grabbed_target == victim and victim.grabbed_by == owner, "pair_ownership_stable")
	check(not owner.hitbox.monitoring, "grab_hitbox_off_at_hold")

	owner.execute_throw()
	owner._hitstop = 0
	victim._hitstop = 0
	check(owner.move_runner.active, "throw_runner_started")
	check(owner.move_runner.current_move_id().begins_with("throw_"), "throw_move_active")
	check(owner.grabbed_target == null and victim.grabbed_by == null, "throw_released_pair")

	var throw_id: String = owner.move_runner.current_move_id()
	var frames: int = (
		int(owner.move_runner.move_data.get("startup_frames", 0))
		+ int(owner.move_runner.move_data.get("active_frames", 0))
		+ int(owner.move_runner.move_data.get("recovery_frames", 0))
		+ 2
	)
	for i in range(frames):
		owner.tick_combat_frame()

	check(not owner.move_runner.active, "throw_runner_completed")
	check(owner.state_machine.current_state == "idle", "throw_returns_to_idle")
	check(throw_id.begins_with("throw_"), "completed_throw_move_id")

	print("GRAB_HOLD_MOVE_COMPLETION ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	owner.queue_free()
	victim.queue_free()
	quit(0 if failures.is_empty() else 1)