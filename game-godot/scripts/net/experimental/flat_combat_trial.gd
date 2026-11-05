extends Node2D
## EXPERIMENTAL, NOT shipping enabled. Owned flat-platform ground/air movement
## and canonical jab -> body/shield/Perfect Guard or whiff. No CharacterBody,
## PhysicsServer, timers, audio, visual effects, Story writes or network grants.
## Both original advance and replay execute these SAME rules/components.
## Opt-in canonical_actions adds one grounded initiating normal per actor.
## It does not grant combos/cancels, armor, specials or shipping rollback.
## A separate action_history opt-in adds BASE grounded-normal history/cancels.
## Shipping, legacy v2 and initiating-only v3 contracts stay separate.

const Runner = preload("res://scripts/combat/move_runner.gd")
const Guard = preload("res://scripts/combat/perfect_guard.gd")
const Machine = preload("res://scripts/fighters/fighter_state_machine.gd")
const Outcome = preload("res://scripts/combat/combat_outcome.gd")
const MathRules = preload("res://scripts/combat/combat_math.gd")
const States = preload("res://scripts/fighters/fighter_states.gd")
const BodyMotion = preload("res://scripts/combat/body_hit_motion.gd")
const AuraIdentity = preload("res://scripts/combat/aura_identity.gd")
const AuraScaler = preload("res://scripts/combat/aura_scaler.gd")
const HitReaction = preload("res://scripts/combat/directional_hit_reaction.gd")
const Data = preload("res://scripts/data/data_loader.gd")
const LaunchPredictor = preload("res://scripts/combat/critical_launch_predictor.gd")
const ArmorRuntime = preload("res://scripts/combat/aura_special_runtime.gd")
const STEP := 1.0 / 60.0
const LIMIT := 4096
const GROUND_COMMANDS := ["attack_neutral", "attack_forward", "attack_up", "attack_down", "attack_dash", "attack_heavy"]
const HISTORY_FIELDS := ["_jab_chain", "_recent_move_ids", "action_held", "selected_move_id", "selected_aura", "authored_cancel_history"]
const ACTOR_FIELDS := ["position", "velocity", "grounded", "floor_normal", "facing", "shield_health", "shielding", "_shield_stun_limit", "_hitstop", "held", "current_input", "attack_count", "activation_contact", "whiffed", "hooks", "damage_percent", "aura", "combo_count", "hitstun_remaining", "_di_strength", "_last_knockback", "_last_hurt_reaction", "_last_hit_result", "air_jumps_left", "_jump_short_hop", "_was_airborne", "_fast_falling", "_air_dodge_used", "_pending_landing_from_attack"]
const SUPPORTED_STATES := ["idle", "walk", "run", "dash", "attack_startup", "attack_active", "attack_recovery", "shield_start", "shield_hold", "shield_hit", "shield_stun", "jump_squat", "jump", "double_jump", "fall", "fast_fall", "land", "hurt_light", "hurt_heavy", "hitstun", "launched", "tumble"]
const HURT := ["hurt_light", "hurt_heavy", "hitstun", "launched", "tumble"]

class TimingOnlyFeedback extends Node:
	var world
	# HitResolver normally lets CombatFeedback finalize hitstop before damage.
	# Retain that timing for the admitted normals, without firing any global
	# audio/VFX/telemetry during prediction or replay. Admission requires the
	# explicit positive authored feedback value (no guessed tier fallback).
	func apply_hit(_attacker: Node, _defender: Node, move: Dictionary, info: Dictionary) -> Dictionary:
		var result := info.duplicate(true)
		var frames := int(move.feedback.hitstop_frames)
		result["hitstop_frames"] = 2 if bool(info.get("perfect_guard", false)) or bool(info.get("armor_block", false)) else clampi(frames, 2, 4) if bool(info.get("blocked", false)) else frames
		result["feedback_tier"] = str(move.feedback.get("tier", "light"))
		if not bool(info.get("blocked", false)):
			var prediction: Dictionary = LaunchPredictor.evaluate({"position":_defender.global_position,"launch_velocity":info.get("launch",Vector2.ZERO),"blast_zones":world._blast_zones,"remaining_jumps":_defender.air_jumps_left,"recovery_ready":_defender.air_jumps_left > 0,"hitstun_sec":float(frames) / 60.0 + 0.18,"already_past_blast":false})
			# Critical feedback owns an additional timing/cooldown ledger in the
			# real scene. Do not silently omit it or invent terminal-world support.
			if str(prediction.get("tier", "SAFE")) in ["CRITICAL_RECOVERABLE", "NEAR_CERTAIN_KO"]:
				world.reject("Critical-launch feedback ledger remains outside the initiating-normal contract")
		return result

class TimelineResolver extends "res://scripts/combat/hit_resolver.gd":
	var world

	func _contact_contract(attacker: Node, defender: Node, move: Dictionary, info: Dictionary) -> Dictionary:
		# Retain the production contact metadata, replacing ONLY unstable
		# engine-instance/wall clocks with owned epoch/frame/event identity.
		var result: Dictionary = super._contact_contract(attacker, defender, move, info)
		result["combat_event_id"] = "flat:%d:%d:%d:%d:%d:%d" % [world.epoch, world.frame, attacker.slot, defender.slot, attacker.move_runner.activation_id, _contact_sequence]
		result["gameplay_frame"] = world.frame
		result["timestamp_usec"] = int(round(float(world.frame) * 1000000.0 / 60.0))
		result["timeline_epoch"] = world.epoch
		result["contact_world"] = attacker.attack_bounds().intersection(defender.hurt_bounds()).get_center()
		result["defender_airborne"] = not defender.grounded
		return result

	func _record_hit_telemetry(info: Dictionary) -> void:
		# A replay creates/replaces INTENTS, never global telemetry, audio,
		# progression or irreversible presentation. Native effect binding is
		# deliberately outside this isolated proof.
		world.record_contact_intent(info)

class Actor extends Node2D:
	var world
	var slot := 0
	var fighter_id := ""
	var body_variant := ""
	var data: Dictionary = {}
	var jab: Dictionary = {}
	var actions: Dictionary = {}
	# Immutable command registry is bound into the world contract. The selected
	# command itself is mutable state and therefore part of every snapshot.
	var selected_command := ""
	var manifest: Dictionary = {}
	var history_moves: Dictionary = {}
	var _jab_chain := 0
	var _recent_move_ids: Array = []
	var action_held := {"attack":false, "special":false}
	var selected_move_id := ""
	var selected_aura := 0.0
	var authored_cancel_history: Array = []
	var armor_frames_remaining := 0.0
	var body_rect := Rect2()
	var hurt_rect := Rect2()
	var run_speed := 0.0
	var dash_speed := 0.0
	var traction := 0.0
	var fall_speed := 0.0
	var jump_strength := 0.0
	var air_speed := 0.0
	var air_accel := 0.0
	var velocity := Vector2.ZERO
	var grounded := true
	var floor_normal := Vector2.UP
	var facing := 1
	var damage_percent := 0.0
	var aura := 0.0
	var combo_count := 0
	var invincible := false
	var controls_enabled := true
	var combat_closed := false
	var grabbed_by = null
	var grabbed_target = null
	var shielding := false
	var shield_health := 0.0
	var _shield_stun_limit := 0.25
	var _hitstop := 0.0
	var hitstun_remaining := 0.0
	var _di_strength := "medium"
	var _last_knockback := Vector2.ZERO
	var _last_hurt_reaction: Dictionary = {}
	var _last_hit_result: Dictionary = {}
	var air_jumps_left := 1
	var _jump_short_hop := false
	var _was_airborne := false
	var _fast_falling := false
	var _air_dodge_used := false
	var _pending_landing_from_attack := false
	var state_machine
	var move_runner
	var perfect_guard
	var held := {"axis":0.0, "attack":false, "shield":false}
	var current_input := {"axis":0.0, "attack":false, "shield":false, "jump":false, "up":false, "down":false}
	var attack_count := 0
	var activation_contact := false
	var whiffed := false
	var hooks: Dictionary = {}
	signal hit_landed(info: Dictionary)

	func setup(owner, index: int, source: Node, source_jab: Dictionary, source_actions: Dictionary) -> void:
		world = owner
		slot = index
		fighter_id = str(source.fighter_id)
		body_variant = str(source.model_3d.get_body_variant())
		data = source.data.duplicate(true)
		jab = source_jab.duplicate(true)
		actions = source_actions.duplicate(true)
		if world.action_history:
			manifest = source.move_manifest.duplicate(true)
			history_moves = world.armored_history_catalog(manifest, fighter_id, str(data.get("combatTag", ""))) if world.rook_armor else world.canonical_history_catalog(manifest, fighter_id, str(data.get("combatTag", "")))
		run_speed = float(source.get_run_speed())
		dash_speed = float(source.get_dash_speed())
		traction = float(source.get_traction())
		fall_speed = float(source.get_fall_speed()); jump_strength = float(source.get_jump_strength())
		air_speed = float(source.get_air_speed()); air_accel = float(source.get_air_accel())
		air_jumps_left = int(data.get("maxJumps", 2)) - 1
		held = current_input.duplicate(true)
		body_rect = local_source_rect(source, "CollisionShape2D")
		hurt_rect = local_source_rect(source, "Hurtbox/HurtShape")
		shield_health = float(data.get("shieldProfile", {}).get("maxHealth", 100.0))
		facing = 1 if slot == 1 else -1
		state_machine = Machine.new()
		add_child(state_machine)
		state_machine.setup(self)
		move_runner = Runner.new()
		add_child(move_runner)
		# Bind owner without starting a fabricated move or emitting a signal.
		move_runner._fighter_body = self
		move_runner.active_frames_tick.connect(_active)
		move_runner.phase_changed.connect(_phase)
		move_runner.move_ended.connect(_ended)
		perfect_guard = Guard.new()
		perfect_guard.setup(self)

	func local_source_rect(source: Node2D, path: String) -> Rect2:
		var shape: CollisionShape2D = source.get_node(path)
		return (source.global_transform.affine_inverse() * shape.global_transform) * shape.shape.get_rect()

	func is_on_floor() -> bool:
		return grounded

	func get_weight() -> float:
		return float(data.get("weight", 100.0))

	func get_damage_dealt_mult() -> float:
		return float(data.get("damageDealt_mult", data.get("damageDealtMult", 1.0)))

	func get_aura() -> float:
		return aura

	func get_effective_combat_aura() -> float:
		return aura

	func stale_repeat_count(move_id: String) -> int:
		# This bounded world accepts exactly ONE initiating action per actor. No stale
		# history is assumed in v2/v3. v4 records every real start, including a
		# whiff, BEFORE HitResolver queries the production eight-move history.
		if not world.action_history: return 0
		var repeats := 0
		for mid in _recent_move_ids:
			if str(mid) == move_id: repeats += 1
		return maxi(0, repeats - 1)

	func stamp_runtime_hook(hook: String) -> void:
		hooks[hook] = true

	func set_armor_frames(seconds: float) -> void:
		# Identical to Fighter: a new move does not shorten an existing timer.
		armor_frames_remaining = maxf(armor_frames_remaining, seconds)

	func body_bounds() -> Rect2:
		return Rect2(position + body_rect.position, body_rect.size)

	func hurt_bounds() -> Rect2:
		return Rect2(position + hurt_rect.position, hurt_rect.size)

	func attack_bounds() -> Rect2:
		var boxes: Array = move_runner.move_data.get("hitboxes", [])
		if boxes.is_empty(): return Rect2()
		var box: Dictionary = boxes[0]
		var size := Vector2(float(box.width), float(box.height))
		var center := position + Vector2(float(box.offset_x) * facing, float(box.offset_y))
		return Rect2(center - size * 0.5, size)

	func pre_step(input: Dictionary) -> void:
		# Raw press edges expire even during hitstop/hurt. Separately sampled
		# action_held follows Fighter's fallback reads (not read while guarding,
		# hurt or landing). Both clocks are required for held-input freshness.
		var raw_edges := {"attack":bool(input.attack) and not bool(current_input.attack), "special":bool(input.get("special",false)) and not bool(current_input.get("special",false))}
		current_input = input.duplicate(true)
		if _hitstop > 0.0:
			_hitstop -= STEP
			return
		if world.rook_armor: ArmorRuntime.tick_fighter(self, STEP)
		# Same ordering as Fighter: regen, state update/held decay, movement,
		# guard/action reads, then actual position integration.
		if not shielding and state_machine.current_state not in ["shield_hold", "shield_start", "shield_break", "shield_stun"]:
			shield_health = minf(float(data.get("shieldProfile", {}).get("maxHealth", 100.0)), shield_health + MathRules.SHIELD_REGEN_PER_SECOND * STEP)
		state_machine.update(STEP)
		if state_machine.current_state in HURT:
			velocity.y += fall_speed * STEP
			integrate_motion()
			track_landing()
			return
		apply_movement(input)
		var cancel_edges: Dictionary = {}
		if world.action_history and States.is_attack_state(state_machine.current_state) and move_runner.active:
			cancel_edges = sample_history_edges(raw_edges)
		var shield_edge := bool(input.shield) and not bool(held.shield)
		var grounded_guard := grounded and velocity.y >= 0.0
		var guard_allowed: bool = not (world.action_history and bool(input.shield) and bool(input.get("special",false)))
		var guard_step: Dictionary = Outcome.guard_transition(state_machine.current_state, bool(input.shield), shield_edge, grounded_guard, guard_allowed, not state_machine.can_attack())
		if str(guard_step.state) != state_machine.current_state:
			if bool(guard_step.begin_parry): perfect_guard.begin()
			shielding = str(guard_step.state) in ["shield_start", "shield_hold"]
			state_machine.enter(str(guard_step.state))
		var attack_edge := bool(input.attack) and not bool(held.attack)
		var special_edge := bool(input.get("special", false)) and not bool(held.get("special", false))
		held = input.duplicate(true)
		if world.action_history:
			handle_history_actions(raw_edges, cancel_edges)
			if not world.failure.is_empty(): return
		elif world.canonical_actions:
			var heavy_chord: bool = attack_edge and special_edge and grounded and state_machine.can_attack() and not shielding
			if (bool(input.shield) and bool(input.get("special", false))) or (special_edge and not heavy_chord):
				world.reject("Special/charge/form actions remain outside the grounded-normal contract")
				return
		if not world.action_history and world.canonical_actions and attack_edge and States.is_attack_state(state_machine.current_state):
			world.reject("Follow-up/cancel input requires a subsequent action-history lease")
			return
		if not world.action_history and attack_edge and state_machine.can_attack() and not shielding:
			if (not world.canonical_actions and slot != 1) or attack_count != 0 or not grounded:
				world.reject("Only one grounded initiating action per admitted actor is supported")
				return
			var move := jab
			if world.canonical_actions:
				selected_command = world.grounded_command(input, special_edge)
				if not actions.has(selected_command):
					world.reject("Canonical action requires unsupported mechanics: " + selected_command)
					return
				move = actions[selected_command]
			attack_count += 1
			activation_contact = false
			move_runner.start_move(move, self)
			state_machine.enter("attack_startup")
		if aura > 0.0: aura = AuraScaler.apply_charge_tick(aura, STEP, false, 1.0)
		integrate_motion()
		if not grounded and state_machine.current_state not in ["jump", "double_jump", "jump_squat", "attack_startup", "attack_active", "attack_recovery", "launched"] and velocity.y > 0:
			state_machine.enter("fall" if velocity.y < fall_speed * 0.02 else "fast_fall")
		track_landing()

	func sample_history_edges(raw_edges: Dictionary) -> Dictionary:
		var result: Dictionary = {}
		for button in ["attack", "special"]:
			var pressed := bool(current_input.get(button, false))
			result[button] = bool(raw_edges[button]) or (pressed and not bool(action_held[button]))
			action_held[button] = pressed
		return result

	func history_target(command: String) -> Dictionary:
		if command == "attack_neutral" and grounded:
			return Data.find_move(manifest, "jab_1" if _jab_chain == 0 else "jab_2" if _jab_chain == 1 else "jab_finisher")
		return Data.find_move_by_input(manifest, command, not grounded)

	func resolved_history_move(move_id: String, at_aura: float) -> Dictionary:
		return AuraIdentity.apply_to_scaled_move(AuraScaler.apply_to_move(Data.find_move(manifest, move_id), at_aura), fighter_id, at_aura, str(data.get("combatTag", "")))

	func handle_history_actions(raw_edges: Dictionary, cancel_edges: Dictionary) -> void:
		# Same eligibility/order as Fighter._handle_actions at BASE aura <25.
		# No buffered command, identity cancel, charge/form or grab route granted.
		if state_machine.current_state in ["shield_start", "shield_hold"]: return
		if not state_machine.can_attack():
			if not cancel_edges.is_empty(): try_history_cancel(cancel_edges)
			return
		if bool(current_input.shield) and bool(current_input.get("special",false)):
			world.reject("Charge/forms remain outside the action-history contract"); return
		var edges := sample_history_edges(raw_edges)
		if bool(edges.attack) and bool(edges.special) and grounded:
			start_history_command("attack_heavy"); return
		if bool(edges.attack):
			if not grounded:
				world.reject("Aerial action routing remains unsupported"); return
			start_history_command(world.grounded_command(current_input, false))
		if bool(edges.special):
			world.reject("Standalone specials remain outside the action-history contract")

	func start_history_command(command: String) -> bool:
		var raw := history_target(command)
		if raw.is_empty(): return false # Production lookup has no replacement fallback.
		var move_id := str(raw.get("move_id", ""))
		if not grounded or not history_moves.has(move_id) or AuraScaler.aura_level(aura) != 0:
			world.reject("Action requires unsupported mechanics: " + move_id); return false
		var move := resolved_history_move(move_id, aura)
		if command == "attack_neutral": _jab_chain = _jab_chain + 1 if _jab_chain < 2 else 0
		selected_command = command; selected_move_id = move_id; selected_aura = aura
		if world.rook_armor: ArmorRuntime.begin_move_armor(self, move)
		_recent_move_ids.append(move_id)
		if _recent_move_ids.size() > 8: _recent_move_ids.pop_front()
		attack_count += 1; activation_contact = false; whiffed = false
		move_runner.start_move(move, self)
		state_machine.enter("attack_startup")
		return true

	func try_history_cancel(edges: Dictionary) -> bool:
		if not controls_enabled or not States.is_attack_state(state_machine.current_state) or _hitstop > 0.0 or not move_runner.active: return false
		if int(bool(edges.attack)) + int(bool(edges.special)) != 1 or aura >= 100.0: return false
		if bool(edges.special) and bool(current_input.shield): return false
		if not grounded:
			world.reject("Airborne cancels remain outside the action-history contract"); return false
		var command: String = world.special_command(current_input) if bool(edges.special) else world.grounded_command(current_input, false)
		var target := history_target(command)
		if target.is_empty() or not move_runner.can_cancel_to(str(target.get("move_id", ""))): return false
		if not history_moves.has(str(target.move_id)):
			world.reject("Authored cancel target requires unsupported mechanics: " + str(target.move_id)); return false
		# A real production MoveRunner body-confirm and exact target/frame window
		# have accepted this input. Stable owned frame replaces Engine's clock.
		authored_cancel_history.append({"from":move_runner.current_move_id(),"to":str(target.move_id),"activation":move_runner.activation_id,"move_frame":move_runner.total_frame,"gameplay_frame":world.frame,"input_command":command,"confirmed_body_hit":move_runner.confirmed_body_hit})
		if authored_cancel_history.size() > 64: authored_cancel_history.pop_front()
		return start_history_command(command)

	func apply_movement(input: Dictionary) -> void:
		if state_machine.current_state == "jump_squat":
			velocity.x = move_toward(velocity.x, 0.0, run_speed * STEP * 4.0)
			if not bool(input.jump): _jump_short_hop = true
			return
		if state_machine.current_state == "land":
			if grounded: velocity.x = move_toward(velocity.x, 0.0, run_speed * STEP * 6.0)
			return
		var axis := float(input.axis)
		if not state_machine.can_move():
			if grounded: velocity.x = move_toward(velocity.x, 0.0, run_speed * STEP * 8.0)
			return
		if not grounded:
			_fast_falling = velocity.y > 80.0 and not bool(input.jump) and bool(input.down)
			velocity.y += fall_speed * (1.45 if _fast_falling else 1.0) * STEP
		else:
			air_jumps_left = int(data.get("maxJumps", 2)) - 1
			_air_dodge_used = false; _fast_falling = false
			if velocity.y > 0.0: velocity.y = 0.0
		if absf(axis) > 0.1:
			if grounded: facing = 1 if axis > 0.0 else -1
			var speed := dash_speed if absf(axis) > 0.75 else run_speed
			if grounded: state_machine.enter("dash" if absf(axis) > 0.75 else ("run" if absf(velocity.x) > speed * 0.5 else "walk"))
			velocity.x = move_toward(velocity.x, axis * (speed if grounded else air_speed), (traction if grounded else air_accel) * STEP)
		else:
			velocity.x = move_toward(velocity.x, 0.0, (traction if grounded else air_accel * 0.45) * STEP)
			if grounded and absf(velocity.x) < 10.0 and not States.is_attack_state(state_machine.current_state): state_machine.enter("idle")
		if bool(input.jump) and not bool(held.jump):
			if grounded:
				_jump_short_hop = false; state_machine.enter("jump_squat")
			elif air_jumps_left > 0:
				velocity.y = -jump_strength * 0.9; air_jumps_left -= 1
				state_machine.enter("double_jump")

	func complete_jump_squat() -> void:
		var short_hop := _jump_short_hop or not bool(current_input.jump)
		velocity.y = -MathRules.short_hop_velocity(jump_strength) if short_hop else -jump_strength
		_jump_short_hop = false
		state_machine.enter("jump")

	func apply_hitstun_di(_delta: float) -> void:
		var sy := -1.0 if bool(current_input.up) else 1.0 if bool(current_input.down) else 0.0
		velocity = MathRules.apply_di(velocity, float(current_input.axis), sy, _di_strength)

	func begin_landing(from_aerial: bool, from_fast_fall: bool = false) -> void:
		var authored: Dictionary = actions.get(selected_command, jab)
		if world.action_history and not selected_move_id.is_empty(): authored = resolved_history_move(selected_move_id, selected_aura)
		var override := float(authored.get("landing_lag", -1.0)) if attack_count > 0 else -1.0
		if override < 0.0 and _pending_landing_from_attack: override = MathRules.LANDING_LAG_AERIAL
		state_machine.landing_lag = MathRules.landing_lag_seconds(from_aerial, from_fast_fall, override)
		_pending_landing_from_attack = false
		state_machine.enter("land")

	func integrate_motion() -> void:
		var bottom := body_bounds().end.y
		var next := position + velocity * STEP
		if next.x + body_rect.position.x < world.platform.position.x or next.x + body_rect.end.x > world.platform.end.x:
			world.reject("Platform edges/ledges remain unsupported by this candidate")
			return
		# Rook's fractional body dimensions exposed float32 Vector2 rounding:
		# recomputing its bottom in scalar space could falsely unground a root
		# already snapped to this SAME flat plane. Compare representable roots;
		# no plane/shape/range change or larger tolerance. Legacy proofs retained.
		var floor_root := Vector2(0.0, world.platform.position.y - body_rect.end.y).y
		var crosses: bool = position.y <= floor_root and next.y >= floor_root if world.rook_armor else bottom <= world.platform.position.y + 0.00001 and next.y + body_rect.end.y >= world.platform.position.y
		if velocity.y >= 0.0 and crosses:
			next.y = world.platform.position.y - body_rect.end.y
			velocity.y = 0.0; grounded = true; floor_normal = Vector2.UP
		else:
			grounded = false; floor_normal = Vector2.ZERO
		position = next

	func track_landing() -> void:
		var airborne := not grounded
		if _was_airborne and not airborne:
			var from_attack := States.is_attack_state(state_machine.previous_state) or _pending_landing_from_attack
			var from_hurt: bool = state_machine.current_state in ["launched", "tumble", "hitstun", "fall", "fast_fall"]
			if from_hurt or from_attack or state_machine.current_state in ["fall", "fast_fall", "jump", "double_jump"]:
				begin_landing(true, _fast_falling)
		_was_airborne = airborne

	func combat_step() -> void:
		perfect_guard.tick()
		if _hitstop <= 0.0: move_runner.tick_sim_frame()

	func _active(_move: Dictionary) -> void:
		state_machine.enter("attack_active")
		world.resolve_active(self)

	func _phase(phase: String) -> void:
		if phase == "recovery" and state_machine.current_state == "attack_active":
			state_machine.enter("attack_recovery")
			if not activation_contact and not whiffed:
				whiffed = true
				world.record_whiff(self)

	func _ended(_move: String) -> void:
		# Matches Fighter's recovery ownership; no extra cancel windows.
		state_machine.enter("idle")

	func receive_hit(attacker: Node, info: Dictionary) -> void:
		if combat_closed or invincible or grabbed_by != null: return
		_last_hit_result = info.duplicate(true)
		_last_knockback = info.get("launch", Vector2.ZERO)
		if bool(info.get("armor_block", false)):
			if not world.rook_armor:
				world.reject("Armor contact requires the explicit armor contract"); return
			# Production returns before damage, state, velocity and hitstop writes.
			# Feedback's two frames are metadata, not mechanical armor hitstop.
			stamp_runtime_hook("passive_armor")
			hit_landed.emit(info)
			return
		if shielding or state_machine.current_state in ["shield_hold", "shield_hit"]:
			var result: Dictionary = Outcome.shield_contact(shield_health, float(info.get("shield_damage", 0.0)), false, int(info.get("shield_stun_frames", 0)))
			if result.state != "shield_hit":
				world.reject("Shield break is not implemented by this trial")
				return
			shield_health = float(result.shield_health)
			info.merge({"blocked":true, "perfect_guard":false, "parry_result":"fail", "damage_applied":0.0, "stocks_delta":0, "shield_event":str(result.event), "aura_bible":Outcome.bible_for(fighter_id)}, true)
			_hitstop = MathRules.frames_to_seconds(int(info.get("hitstop_frames", 3)))
			attacker._hitstop = _hitstop * 0.5
			_shield_stun_limit = Outcome.stun_seconds(int(result.shield_stun_frames), Outcome.SHIELD_STUN_FALLBACK_SECONDS)
			state_machine.enter("shield_hit")
			hit_landed.emit(info)
			return
		# Same production body policy; no second aura/damage scaling. This
		# bounded world owns no grabs, armor, transformations or native effects.
		move_runner.cancel()
		var gate := str(info.get("damage_zero_reason", ""))
		var outcome: Dictionary = Outcome.confirmed_body_damage(damage_percent, float(info.get("resolved_damage", info.get("damage", 0.0))), "hit" if gate.is_empty() else gate)
		damage_percent = float(outcome.meter_after)
		info.merge({"damage":float(outcome.damage_applied), "damage_applied":float(outcome.damage_applied), "defender_damage_after":damage_percent, "meter_changed":bool(outcome.meter_changed), "stocks_delta":0, "shield_event":str(outcome.event)}, true)
		var sy := -1.0 if bool(current_input.up) else 1.0 if bool(current_input.down) else 0.0
		var motion: Dictionary = BodyMotion.resolve(info.get("launch", Vector2.ZERO), float(outcome.damage_applied), float(current_input.axis), sy, int(info.get("hitstop_frames", 3)))
		_di_strength = motion.di_strength; velocity = motion.velocity
		_last_knockback = velocity; hitstun_remaining = motion.hitstun; _hitstop = motion.hitstop
		# Validate actual same-world attacker ownership, rather than pretending
		# a synthetic actor is a Fighter by adding a dummy configure() method.
		if attacker in world.actors and attacker != self and attacker.world == world:
			attacker._hitstop = _hitstop * 0.5
			attacker.combo_count += 1
			attacker.aura = minf(100.0, float(attacker.aura) + AuraIdentity.on_hit_aura_gain(attacker.fighter_id, str(attacker.data.get("combatTag", ""))))
		_last_hurt_reaction = HitReaction.resolve(fighter_id, velocity, info)
		_last_hurt_reaction["move_id"] = str(info.get("move_id", ""))
		state_machine.enter(str(motion.state))
		hit_landed.emit(info)

	func capture() -> Dictionary:
		var row: Dictionary = {"identity":{"instance":get_instance_id(), "slot":slot, "fighter":fighter_id, "body":body_variant}}
		for key in ACTOR_FIELDS:
			var value = get(key)
			row[key] = value.duplicate(true) if value is Dictionary or value is Array else value
		row["runner"] = move_runner.capture_component_state()
		row["guard"] = perfect_guard.capture_component_state()
		row["machine"] = state_machine.capture_component_state()
		if world.canonical_actions: row["selected_command"] = selected_command
		if world.action_history:
			for key in HISTORY_FIELDS:
				var value = get(key)
				row[key] = value.duplicate(true) if value is Dictionary or value is Array else value
		if world.rook_armor: row["armor_frames_remaining"] = armor_frames_remaining
		return row

	func valid_state(row: Dictionary) -> bool:
		var baseline := capture()
		if row.size() != baseline.size() or row.get("identity", {}) != baseline.identity: return false
		for key in baseline:
			if not row.has(key) or typeof(row[key]) != typeof(baseline[key]): return false
		if not world.finite_value(row): return false
		if world.rook_armor:
			var maximum_armor := 0.0
			for move in history_moves.values(): maximum_armor = maxf(maximum_armor, float(move.get("armor_frames",0)) / 60.0)
			if row.armor_frames_remaining < 0.0 or row.armor_frames_remaining > maximum_armor: return false
			if row.attack_count == 0 and row.armor_frames_remaining != 0.0: return false
		if row.floor_normal != (Vector2.UP if row.grounded else Vector2.ZERO): return false
		if row.damage_percent < 0.0 or row.aura < 0.0 or row.aura > 100.0: return false
		if row.combo_count < 0 or row.combo_count > (row.attack_count if world.action_history else 1): return false
		if row.hitstun_remaining < 0.0 or row.hitstun_remaining > 4.0 or row._di_strength not in ["light", "medium", "heavy", "launch", "super"]: return false
		if row.air_jumps_left < 0 or row.air_jumps_left >= int(data.get("maxJumps", 2)): return false
		if row.facing not in [-1, 1] or row.attack_count < 0 or row.attack_count > (LIMIT if world.action_history else 1) or (not world.canonical_actions and slot != 1 and row.attack_count != 0): return false
		var admitted: Dictionary = jab
		if world.action_history:
			if not valid_history_state(row): return false
			admitted = resolved_history_move(row.selected_move_id, row.selected_aura) if row.attack_count > 0 else {}
		elif world.canonical_actions:
			if row.attack_count == 0 and not row.selected_command.is_empty(): return false
			if row.attack_count == 1 and not actions.has(row.selected_command): return false
			admitted = actions.get(row.selected_command, {})
		var maximum_hitstop := 0.1
		if world.canonical_actions:
			for actor in world.actors:
				var catalog: Dictionary = actor.history_moves if world.action_history else actor.actions
				for move in catalog.values(): maximum_hitstop = maxf(maximum_hitstop, MathRules.frames_to_seconds(int(move.feedback.hitstop_frames)))
		if row.shield_health <= 0.0 or row.shield_health > float(data.get("shieldProfile", {}).get("maxHealth", 100.0)) or row._hitstop < -STEP or row._hitstop > maximum_hitstop: return false
		if row._shield_stun_limit <= 0.0 or row._shield_stun_limit > 0.25 or not world.valid_input(row.held) or not world.valid_input(row.current_input): return false
		var bottom: float = row.position.y + body_rect.end.y
		if world.rook_armor:
			var floor_root := Vector2(0.0, world.platform.position.y - body_rect.end.y).y
			if row.position.y > floor_root or (row.grounded and row.position.y != floor_root): return false
		else:
			if bottom > world.platform.position.y + 0.00001: return false
			if row.grounded and absf(bottom - world.platform.position.y) > 0.00001: return false
		if row.position.x + body_rect.position.x < world.platform.position.x or row.position.x + body_rect.end.x > world.platform.end.x: return false
		# Production validators execute on detached shadow COMPONENTS bound to
		# this same actor; they cannot mutate this actor or emit live callbacks.
		var runner_check = Runner.new()
		runner_check._fighter_body = self
		var runner_ok: bool = runner_check.restore_component_state(row.runner)
		runner_check.free()
		var guard_check = Guard.new()
		guard_check.setup(self)
		var guard_ok: bool = guard_check.restore_component_state(row.guard)
		var machine_check = Machine.new()
		machine_check.setup(self)
		var machine_ok: bool = machine_check.restore_component_state(row.machine)
		machine_check.free()
		if not runner_ok or not guard_ok or not machine_ok: return false
		if row.runner.activation_id != row.attack_count: return false
		# Nested fields are inspected only AFTER real component schema/type
		# validation, so malformed records cannot throw halfway through restore.
		if row.machine.current_state not in SUPPORTED_STATES or row.machine.previous_state not in SUPPORTED_STATES: return false
		if row.runner.active and row.runner.move_data != admitted: return false
		if not row.runner.move_data.is_empty() and row.runner.move_data != admitted: return false
		for key in row.runner.hit_targets:
			if key != str(world.actors[2 - slot].get_instance_id()) or typeof(row.runner.hit_targets[key]) != TYPE_BOOL or not row.runner.hit_targets[key]: return false
		return true

	func valid_history_state(row: Dictionary) -> bool:
		# Outer field types/finite values were checked before this function.
		# Validate all history and cancellation rows BEFORE component install.
		if row.aura >= 25.0 or row.selected_aura < 0.0 or row.selected_aura >= 25.0 or row._jab_chain not in [0, 1, 2]: return false
		if row.action_held.size() != 2 or not row.action_held.has_all(["attack", "special"]): return false
		if typeof(row.action_held.attack) != TYPE_BOOL or typeof(row.action_held.special) != TYPE_BOOL: return false
		if row._recent_move_ids.size() != mini(8, row.attack_count): return false
		for mid in row._recent_move_ids:
			if typeof(mid) != TYPE_STRING or not history_moves.has(mid): return false
		if row.attack_count == 0:
			if not row.selected_move_id.is_empty() or not row.selected_command.is_empty() or row.selected_aura != 0.0 or row._jab_chain != 0: return false
		else:
			if not history_moves.has(row.selected_move_id) or row._recent_move_ids.back() != row.selected_move_id: return false
			if row.selected_command != str(history_moves[row.selected_move_id].get("input_command", "")): return false
		if row.authored_cancel_history.size() > mini(64, maxi(0,row.attack_count - 1)): return false
		var last_frame := 0
		var last_activation := 0
		for entry in row.authored_cancel_history:
			if typeof(entry) != TYPE_DICTIONARY or entry.size() != 7 or not entry.has_all(["from","to","activation","move_frame","gameplay_frame","input_command","confirmed_body_hit"]): return false
			for key in ["from", "to", "input_command"]:
				if typeof(entry[key]) != TYPE_STRING: return false
			for key in ["activation", "move_frame", "gameplay_frame"]:
				if typeof(entry[key]) != TYPE_INT: return false
			if typeof(entry.confirmed_body_hit) != TYPE_BOOL or not entry.confirmed_body_hit: return false
			if not history_moves.has(entry.from) or not history_moves.has(entry.to): return false
			if entry.activation <= last_activation or entry.activation >= row.attack_count or entry.gameplay_frame <= last_frame: return false
			if str(history_moves[entry.to].get("input_command", "")) != entry.input_command: return false
			var authored := false
			for window in history_moves[entry.from].get("cancel_windows", []):
				if str(window.get("to", "")) == entry.to and str(window.get("requires", "")) == "hit_confirm" and entry.move_frame >= int(window.get("start", 0)) and entry.move_frame <= int(window.get("end", -1)): authored = true
			if not authored: return false
			last_frame = entry.gameplay_frame; last_activation = entry.activation
		return true

	func install_validated(row: Dictionary) -> void:
		# Called only after BOTH actors, events and world state validate. No
		# start_move, FSM enter, shield event or ownership transfer is emitted.
		for key in ACTOR_FIELDS:
			var value = row[key]
			set(key, value.duplicate(true) if value is Dictionary or value is Array else value)
		if world.canonical_actions: selected_command = row.selected_command
		if world.action_history:
			for key in HISTORY_FIELDS:
				var value = row[key]
				set(key, value.duplicate(true) if value is Dictionary or value is Array else value)
		if world.rook_armor: armor_frames_remaining = row.armor_frames_remaining
		var restored_runner: bool = move_runner.restore_component_state(row.runner)
		var restored_guard: bool = perfect_guard.restore_component_state(row.guard)
		var restored_machine: bool = state_machine.restore_component_state(row.machine)
		assert(restored_runner and restored_guard and restored_machine)

var actors: Array = []
var resolver
var epoch := 0
var frame := 0
var events: Array = []
var last_retired_events: Array = []
var failure := ""
var platform := Rect2()
var _contract := ""
var _rules_ratio := 1.0
var _advancing := false
var _ready_trial := false
var canonical_actions := false
var action_history := false
var rook_armor := false
var _blast_zones: Dictionary = {}
# Trusted local replay transaction. The ticket cannot supply replacement
# state; abort may reinstall ONLY the origin captured privately by this world.
var _replay_ticket: RefCounted
var _replay_origin: Dictionary = {}

func reject(reason: String) -> void:
	if failure.is_empty(): failure = reason

func configure_from_live(p: Node, d: Node, stage: Dictionary, epoch_value: int, resolved_jab: Dictionary = {}, enable_canonical_actions: bool = false, enable_action_history: bool = false, enable_rook_armor: bool = false) -> bool:
	var accepted := _configure_from_live_impl(p, d, stage, epoch_value, resolved_jab, enable_canonical_actions, enable_action_history, enable_rook_armor)
	if not accepted: reject("Source configuration is outside the isolated flat-jab trial contract")
	return accepted

func _configure_from_live_impl(p: Node, d: Node, stage: Dictionary, epoch_value: int, resolved_jab: Dictionary, enable_canonical_actions: bool, enable_action_history: bool, enable_rook_armor: bool) -> bool:
	if not is_inside_tree() or _ready_trial or epoch_value <= 0: return false
	if enable_action_history and not enable_canonical_actions: return false
	if enable_rook_armor and not enable_action_history: return false
	if stage.get("layoutType", "") != "flat" or not stage.get("sidePlatforms", []).is_empty() or stage.get("ledges", true): return false
	canonical_actions = enable_canonical_actions
	action_history = enable_action_history
	rook_armor = enable_rook_armor
	# An optional retained binding must be byte-for-byte the same resolved jab
	# obtained through ordinary source input. Callers cannot supply new values.
	var move: Dictionary = p.move_runner.move_data.duplicate(true) if resolved_jab.is_empty() else resolved_jab.duplicate(true)
	if canonical_actions and resolved_jab.is_empty():
		var raw: Dictionary = Data.find_move(p.move_manifest, "jab_1")
		move = AuraIdentity.apply_to_scaled_move(AuraScaler.apply_to_move(raw, 0.0), str(p.fighter_id), 0.0, str(p.data.get("combatTag", "")))
	if not resolved_jab.is_empty():
		if float(p.aura) != 0.0: return false
		var canonical: Dictionary = Data.find_move(p.move_manifest, "jab_1")
		var expected: Dictionary = AuraIdentity.apply_to_scaled_move(AuraScaler.apply_to_move(canonical, 0.0), str(p.fighter_id), 0.0, str(p.data.get("combatTag", "")))
		if move != expected: return false
	if move.get("move_id", "") != "jab_1" or move.get("move_type", "") != "melee" or move.has("projectile") or move.get("grounded_air", "") != "grounded" or move.get("_party_move", false) or move.get("form_override_applied", false): return false
	if float(p.aura) >= 25.0 or float(d.aura) >= 25.0 or bool(p.invincible) or bool(d.invincible): return false
	for source in [p, d]:
		# Live base IDs are character-owned (KAIA_BASE, JUNO_BASE, ...), not
		# the visual/canonical umbrella label "BASE".
		var base_id := str(source.get_forms_doc().get("default_form", ""))
		if source.get_current_form_id() != base_id or source.party_overdrive.state != "BASE": return false
		# Registry values are resolved at the genuine clean BASE boundary. No
		# higher aura/form values or used stale/combo history are approximated.
		if canonical_actions:
			if float(source.aura) != 0.0 or float(source.damage_percent) != 0.0 or source.combo_count != 0 or source.move_runner.active or not source._recent_move_ids.is_empty() or source._jab_chain != 0: return false
			if source.state_machine.current_state != "idle" or not source.is_on_floor() or not source.velocity.is_zero_approx() or source.shielding or not source.controls_enabled or source.combat_closed or source.grabbed_by != null or source.grabbed_target != null: return false
			var base_form: Dictionary = source.get_forms_doc().get("forms", {}).get(base_id, {})
			if base_form.is_empty() or not base_form.get("move_overrides", {}).is_empty(): return false
		if action_history:
			if not str(source._pending_attack_cmd).is_empty() or source.armor_frames_remaining > 0.0 or source.phase_cancel_remaining > 0.0 or source.dash_cancel_remaining > 0.0: return false
			if bool(source.get_meta("base_aura_single_pass_candidate",false)): return false
	# Production _update_hitbox_from_move uses the resolved box dimensions
	# directly; hitHurtProfile.hitboxScale is not applied by that method.
	# Retain the historical proof's fence, without inventing profile scaling.
	if not canonical_actions and float(p.data.get("hitHurtProfile", {}).get("hitboxScale", 1.0)) != 1.0: return false
	if not move.get("self_movement", {}).is_empty() or int(move.get("armor_frames", 0)) > 0: return false
	if move.get("hitboxes", []).size() != 1 or int(move.get("startup_frames", 0)) <= 0 or int(move.get("active_frames", 0)) <= 0: return false
	if stage.get("spawnPoints", []).size() != 2: return false
	var main: Dictionary = stage.get("mainPlatform", {})
	if not main.has_all(["x", "y", "width", "height"]) or float(main.width) <= 0.0: return false
	platform = Rect2(Vector2(float(main.x) - float(main.width) * 0.5, float(main.y)), Vector2(float(main.width), float(main.height)))
	_blast_zones = stage.get("blastZones", LaunchPredictor.DEFAULT_BLAST).duplicate(true)
	epoch = epoch_value
	_rules_ratio = float(GameState.damage_ratio)
	if not is_finite(_rules_ratio) or _rules_ratio <= 0.0: return false
	for i in range(2):
		var source: Node = p if i == 0 else d
		for path in ["CollisionShape2D", "Hurtbox/HurtShape"]:
			var shape = source.get_node_or_null(path)
			if shape == null or not shape.shape is RectangleShape2D: return false
		if not source.global_transform.is_finite(): return false
		var spawn: Dictionary = stage.spawnPoints[i]
		if not spawn.has_all(["x", "y"]): return false
	for i in range(2):
		var source: Node = p if i == 0 else d
		var registry := canonical_registry(source.move_manifest, str(source.fighter_id), str(source.data.get("combatTag", ""))) if canonical_actions else {}
		if canonical_actions and not registry.has("attack_neutral"): return false
		var actor = Actor.new()
		actor.name = "TrialActor%d" % (i + 1)
		add_child(actor)
		actor.setup(self, i + 1, source, move if i == 0 else {}, registry)
		var spawn: Dictionary = stage.spawnPoints[i]
		# Training owns different spawn roots from stage.spawnPoints. Bind the
		# actual scene's readonly source x, never invent a per-actor offset or
		# relocate the shipping character. Owned floor remains geometry based.
		actor.position = Vector2(float(source.global_position.x), platform.position.y - actor.body_rect.end.y)
		actors.append(actor)
	resolver = TimelineResolver.new()
	resolver.world = self
	add_child(resolver)
	if canonical_actions:
		resolver.combat_feedback = TimingOnlyFeedback.new()
		resolver.combat_feedback.world = self
		resolver.add_child(resolver.combat_feedback)
	_contract = digest({"stage":stage, "canonical_actions":canonical_actions, "action_history":action_history, "rook_armor":rook_armor, "actors":actors.map(func(actor): return {"fighter":actor.fighter_id, "body":actor.body_variant, "data":actor.data, "jab":actor.jab, "actions":actor.actions, "manifest":actor.manifest, "history_moves":actor.history_moves, "body_rect":actor.body_rect, "hurt_rect":actor.hurt_rect, "initial_root":actor.position, "run":actor.run_speed, "dash":actor.dash_speed, "traction":actor.traction, "fall_speed":actor.fall_speed, "jump":actor.jump_strength, "air_speed":actor.air_speed, "air_accel":actor.air_accel}), "rules_ratio":_rules_ratio})
	_ready_trial = true
	return true

func valid_input(input: Dictionary) -> bool:
	if input.size() not in [3, 6, 7] or not input.has_all(["axis", "attack", "shield"]): return false
	if input.size() == 7 and (not canonical_actions or not input.has("special")): return false
	if typeof(input.axis) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(input.axis)) or absf(float(input.axis)) > 1.0: return false
	for key in input:
		if key == "axis": continue
		if key not in ["attack", "shield", "jump", "up", "down", "special"] or typeof(input[key]) != TYPE_BOOL: return false
	return input.size() == 3 or input.has_all(["jump", "up", "down"])

func normalize_input(input: Dictionary) -> Dictionary:
	var result := {"axis":float(input.axis), "attack":bool(input.attack), "shield":bool(input.shield), "jump":false, "up":false, "down":false}
	for key in ["jump", "up", "down"]: result[key] = bool(input.get(key, false))
	if canonical_actions: result["special"] = bool(input.get("special", false))
	return result

static func grounded_command(input: Dictionary, fresh_special: bool) -> String:
	# Same grounded priority as Fighter._handle_actions/_resolve_attack_command.
	if fresh_special: return "attack_heavy"
	if absf(float(input.axis)) > 0.75: return "attack_dash"
	if bool(input.up): return "attack_up"
	if bool(input.down): return "attack_down"
	if absf(float(input.axis)) > 0.3: return "attack_forward"
	return "attack_neutral"

static func special_command(input: Dictionary) -> String:
	# Lookup only: a named legal special cancel must be rejected, never replaced
	# with a normal or a hardcoded universal special move ID.
	if bool(input.up): return "special_up"
	if bool(input.down): return "special_down"
	if absf(float(input.axis)) > 0.3: return "special_forward"
	return "special_neutral"

static func supported_ground_normal(move: Dictionary, allow_authored_armor: bool = false) -> bool:
	if move.get("grounded_air", "") != "grounded" or move.get("move_type", "") != "melee": return false
	if move.has("projectile") or move.get("_party_move", false) or move.get("form_override_applied", false): return false
	if not move.get("self_movement", {}).is_empty() or (int(move.get("armor_frames", 0)) > 0 and not allow_authored_armor) or move.get("hitboxes", []).size() != 1: return false
	if int(move.get("startup_frames", 0)) <= 0 or int(move.get("active_frames", 0)) <= 0 or int(move.get("recovery_frames", 0)) <= 0: return false
	return int(move.get("feedback", {}).get("hitstop_frames", 0)) > 0

static func canonical_registry(manifest: Dictionary, fighter: String, tag: String) -> Dictionary:
	var registry: Dictionary = {}
	for command in GROUND_COMMANDS:
		# Only the first neutral is admitted; no fabricated jab-chain selector.
		var raw: Dictionary = Data.find_move(manifest, "jab_1") if command == "attack_neutral" else Data.find_move_by_input(manifest, command, false)
		if raw.is_empty(): continue
		var move: Dictionary = AuraIdentity.apply_to_scaled_move(AuraScaler.apply_to_move(raw, 0.0), fighter, 0.0, tag)
		if move.get("input_command", "") != command or not supported_ground_normal(move): continue
		registry[command] = move.duplicate(true)
	return registry

static func canonical_history_catalog(manifest: Dictionary, fighter: String, tag: String) -> Dictionary:
	var catalog: Dictionary = {}
	for move in canonical_registry(manifest, fighter, tag).values(): catalog[str(move.move_id)] = move.duplicate(true)
	for move_id in ["jab_2", "jab_finisher"]:
		var raw: Dictionary = Data.find_move(manifest, move_id)
		if raw.is_empty(): continue
		var move: Dictionary = AuraIdentity.apply_to_scaled_move(AuraScaler.apply_to_move(raw, 0.0), fighter, 0.0, tag)
		if move.get("input_command", "") == "attack_neutral" and supported_ground_normal(move): catalog[move_id] = move
	return catalog

static func armored_history_catalog(manifest: Dictionary, fighter: String, tag: String) -> Dictionary:
	var catalog := canonical_history_catalog(manifest, fighter, tag)
	if fighter != "rook-ironside": return catalog
	for raw in manifest.get("moves", []):
		if str(raw.get("input_command", "")) not in GROUND_COMMANDS: continue
		var move: Dictionary = AuraIdentity.apply_to_scaled_move(AuraScaler.apply_to_move(raw, 0.0), fighter, 0.0, tag)
		if int(move.get("armor_frames",0)) > 0 and supported_ground_normal(move, true): catalog[str(move.move_id)] = move
	return catalog

func unsupported_overlap(first: Dictionary, second: Dictionary) -> bool:
	# Grounded neutral pushboxes are not approximated here. Hurt/airborne
	# crossing is allowed by production spacing and is not a failed fixture.
	if not first.grounded or not second.grounded: return false
	if first.machine.current_state in HURT or second.machine.current_state in HURT: return false
	return Rect2(first.position + actors[0].body_rect.position, actors[0].body_rect.size).intersects(Rect2(second.position + actors[1].body_rect.position, actors[1].body_rect.size))

func advance_owned(input_epoch: int, input_frame: int, p1: Dictionary, p2: Dictionary) -> bool:
	# Local source-owned input history, not an authorization to accept remote
	# combat state. Reject duplicates/gaps/foreign epochs BEFORE any mutation.
	if input_epoch != epoch or input_frame != frame + 1: return false
	return advance(p1, p2)

func advance(p1: Dictionary, p2: Dictionary) -> bool:
	if not _ready_trial or _advancing or not failure.is_empty() or frame >= LIMIT: return false
	if not valid_input(p1) or not valid_input(p2) or (not canonical_actions and bool(p2.attack)): return false
	if float(GameState.damage_ratio) != _rules_ratio: reject("Prematch damage rules changed"); return false
	_advancing = true
	frame += 1
	actors[0].pre_step(normalize_input(p1))
	actors[1].pre_step(normalize_input(p2))
	if unsupported_overlap(actors[0].capture(), actors[1].capture()): reject("Body-overlap/pushbox case is outside the bounded trial")
	if failure.is_empty():
		# Preserve the existing per-actor BattleSim order, including each
		# PerfectGuard tick before that actor's own runner, not a new rule.
		for actor in actors: actor.combat_step()
	for actor in actors:
		if actor.state_machine.current_state not in SUPPORTED_STATES: reject("Unsupported state")
		if action_history and AuraScaler.aura_level(actor.aura) != 0: reject("Aura-tier transitions remain outside the action-history contract")
	_advancing = false
	return failure.is_empty()

func resolve_active(attacker: Node) -> void:
	if not failure.is_empty(): return
	var defender = actors[2 - attacker.slot]
	if not attacker.attack_bounds().intersects(defender.hurt_bounds()): return
	var info: Dictionary = resolver.resolve(attacker, defender, attacker.move_runner.move_data, attacker.damage_percent)
	if not info.is_empty(): attacker.activation_contact = true

func record_contact_intent(info: Dictionary) -> void:
	if str(info.get("contact_result", "")) not in (["shield", "parry", "hit", "armor"] if rook_armor else ["shield", "parry", "hit"]):
		reject("Resolver produced an unsupported contact")
		return
	events.append(info.duplicate(true))

func record_whiff(actor: Node) -> void:
	events.append({"combat_event_id":"flat-whiff:%d:%d:%d:%d" % [epoch, frame, actor.slot, actor.move_runner.activation_id], "timeline_epoch":epoch, "gameplay_frame":frame, "contact_result":"whiff", "confirmed_contact":false, "attacker_id":actor.fighter_id, "move_id":actor.move_runner.current_move_id(), "damage_applied":0.0})

func capture() -> Dictionary:
	assert(_ready_trial and not _advancing)
	return {"schema":"flat_combat_trial/v5" if rook_armor else "flat_combat_trial/v4" if action_history else "flat_combat_trial/v3" if canonical_actions else "flat_combat_trial/v2", "world":get_instance_id(), "epoch":epoch, "frame":frame, "contract":_contract, "actors":actors.map(func(actor):return actor.capture()), "events":events.duplicate(true), "contact_sequence":resolver._contact_sequence, "resolver_logs":resolver.recent_logs(), "failure":failure}

func begin_replay_transaction() -> RefCounted:
	if not _ready_trial or _advancing or _replay_ticket != null or not failure.is_empty(): return null
	_replay_origin = {"state":capture(), "retired":last_retired_events.duplicate(true)}
	_replay_ticket = RefCounted.new()
	return _replay_ticket

func end_replay_transaction(ticket: RefCounted, commit: bool) -> bool:
	if ticket == null or ticket != _replay_ticket or _advancing: return false
	if not commit:
		if not _restore_record(_replay_origin.state, int(_replay_origin.state.frame)): return false
		last_retired_events = _replay_origin.retired.duplicate(true)
	_replay_ticket = null
	_replay_origin = {}
	return true

func restore(record: Dictionary) -> bool:
	return _restore_record(record, frame)

func _restore_record(record: Dictionary, maximum_frame: int) -> bool:
	if not _ready_trial or _advancing: return false
	var baseline := capture()
	if record.size() != baseline.size() or record.get("schema", "") != baseline.schema or record.get("world", 0) != get_instance_id() or record.get("epoch", 0) != epoch or record.get("contract", "") != _contract: return false
	for key in baseline:
		if not record.has(key) or typeof(record[key]) != typeof(baseline[key]): return false
	if not finite_value(record) or record.frame < 0 or record.frame > maximum_frame or record.frame > LIMIT or record.actors.size() != 2 or record.events.size() > LIMIT or record.contact_sequence < 0 or record.contact_sequence > LIMIT or record.resolver_logs.size() > 24 or not record.failure.is_empty(): return false
	var ids: Dictionary = {}
	for event in record.events:
		if typeof(event) != TYPE_DICTIONARY or event.get("timeline_epoch", -1) != epoch or typeof(event.get("gameplay_frame")) != TYPE_INT or event.gameplay_frame < 1 or event.gameplay_frame > record.frame or typeof(event.get("combat_event_id")) != TYPE_STRING or event.combat_event_id.is_empty() or ids.has(event.combat_event_id) or event.get("contact_result", "") not in (["shield", "parry", "hit", "whiff", "armor"] if rook_armor else ["shield", "parry", "hit", "whiff"]): return false
		if event.get("contact_result", "") == "armor":
			if not bool(event.get("armor_block",false)) or not bool(event.get("blocked",false)) or float(event.get("damage",-1.0)) != 0.0 or event.get("launch",Vector2.ONE) != Vector2.ZERO or float(event.get("shield_damage",-1.0)) != 0.0: return false
		ids[event.combat_event_id] = true
	for line in record.resolver_logs:
		if typeof(line) != TYPE_STRING: return false
	for i in range(2):
		if typeof(record.actors[i]) != TYPE_DICTIONARY or not actors[i].valid_state(record.actors[i]): return false
		if record.actors[i].guard.clock != record.frame: return false
		if action_history:
			if record.actors[i].attack_count > record.frame: return false
			for entry in record.actors[i].authored_cancel_history:
				if entry.gameplay_frame > record.frame: return false
	if unsupported_overlap(record.actors[0], record.actors[1]): return false
	# Every validation completed before touching live world/components. Retire
	# abandoned intents even if a replacement later reuses the SAME stable ID
	# with a different outcome (shield -> Perfect Guard, for example).
	last_retired_events = events.filter(func(event): return not record.events.any(func(old):return old == event)).duplicate(true)
	for i in range(2): actors[i].install_validated(record.actors[i])
	frame = record.frame
	events = record.events.duplicate(true)
	resolver._contact_sequence = record.contact_sequence
	resolver._logs = record.resolver_logs.duplicate(true)
	failure = ""
	return true

func finite_value(value: Variant, depth: int = 0) -> bool:
	if depth > 32: return false
	match typeof(value):
		TYPE_FLOAT: return is_finite(value)
		TYPE_VECTOR2: return is_finite(value.x) and is_finite(value.y)
		TYPE_RECT2: return finite_value(value.position, depth + 1) and finite_value(value.size, depth + 1)
		TYPE_ARRAY:
			for item in value:
				if not finite_value(item, depth + 1): return false
		TYPE_DICTIONARY:
			for key in value:
				if typeof(key) not in [TYPE_STRING, TYPE_INT] or not finite_value(value[key], depth + 1): return false
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING: pass
		_: return false
	return true

func digest(value: Variant) -> String:
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	hash_context.update(var_to_bytes(value))
	return hash_context.finish().hex_encode()

func portable_state_checksum() -> String:
	# Cross-process comparison only, NOT restore authority. Remove solely
	# engine allocation IDs; every gameplay value/contract/event remains.
	var state: Dictionary = capture()
	state.erase("world")
	for row in state.actors:
		row.identity.erase("instance")
		for component in ["runner","guard","machine"]: row[component].owner.erase("instance")
		var targets: Dictionary = {}
		for key in row.runner.hit_targets:
			var matched := false
			for actor in actors:
				if key == str(actor.get_instance_id()): targets[str(actor.slot)] = row.runner.hit_targets[key]; matched = true; break
			assert(matched)
		row.runner.hit_targets = targets
	return digest(state)
