extends CharacterBody2D
class_name AAFighter
const _DataLoader = preload("res://scripts/data/data_loader.gd")
const _FighterStateMachine = preload("res://scripts/fighters/fighter_state_machine.gd")
const _FighterStates = preload("res://scripts/fighters/fighter_states.gd")
const _MoveRunner = preload("res://scripts/combat/move_runner.gd")
const _HitResolver = preload("res://scripts/combat/hit_resolver.gd")
const _ProjectileSpawner = preload("res://scripts/combat/projectile_spawner.gd")
const _CombatFeedback = preload("res://scripts/combat/combat_feedback.gd")
const _CpuController = preload("res://scripts/fighters/cpu_controller.gd")
const _FighterAnimator = preload("res://scripts/fighters/fighter_animator.gd")
const _ThrowResolver = preload("res://scripts/combat/throw_resolver.gd")
const _AuraScaler = preload("res://scripts/combat/aura_scaler.gd")
const _AuraIdentity = preload("res://scripts/combat/aura_identity.gd")
const _AuraSpecialRuntime = preload("res://scripts/combat/aura_special_runtime.gd")
const _CombatMath = preload("res://scripts/combat/combat_math.gd")
const _CombatOutcome = preload("res://scripts/combat/combat_outcome.gd")
const _BodyHitMotion = preload("res://scripts/combat/body_hit_motion.gd")
const _MoveResolver = preload("res://scripts/visual/runtime_move_resolver.gd")
const _PresentationContext = preload("res://scripts/visual/presentation_context.gd")
const _FighterDefinition = preload("res://scripts/combat/fighter_definition.gd")
const _FormDefinition = preload("res://scripts/combat/form_definition.gd")
const _TransformPipeline = preload("res://scripts/combat/transform_pipeline.gd")
const _AuraTierContract = preload("res://scripts/combat/aura_tier_contract.gd")
const _FacingContract = preload("res://scripts/combat/fighter_facing_contract.gd")
const _HitReaction = preload("res://scripts/combat/directional_hit_reaction.gd")
const _CosmicKit = preload("res://scripts/combat/cosmic_kit_runtime.gd")
const _PinkBloomSystems = preload("res://scripts/combat/pink_bloom_systems.gd")
const _RosamereFormPresentation = preload("res://scripts/visual/rosamere_form_presentation.gd")
var party_overdrive = preload("res://scripts/combat/party_overdrive.gd").new()
var perfect_guard = preload("res://scripts/combat/perfect_guard.gd").new()
var _form_audio_8c
var shield_break_8c = preload("res://scripts/combat/shield_break_8c.gd").new()
var _guard_presentation
var _cosmic_counter_activation := -1
var cosmic_kit_history: Array = []
var pink_bloom = null
var pink_bloom_history: Array = []

func try_absorb_projectile(shot, point: Vector2) -> bool:
	return _CosmicKit.absorb(self, shot, point)
const _SignaturePresentation = preload("res://scripts/visual/signature_move_presentation.gd")

signal damaged(amount: float, total: float)
signal koed()
signal respawned()
signal hit_landed(info: Dictionary)
signal grab_event(info: Dictionary)
signal shield_event(info: Dictionary)
signal state_changed(state: String)

const GRAVITY := 1800.0
const FAST_FALL_MULT := 1.45
const EDGE_MARGIN := 36.0
const _CombatSpace = preload("res://scripts/combat/combat_space_contract.gd")

@export var slot: int = 1
@export var fighter_id: String = "ember-vale"
@export var is_cpu: bool = false
@export var facing: int = 1
@export var dummy_mode: String = "idle"  # "cpu" is training-only; default idle so human P1 is not dual-driven
var attack_direction: int = 1
var _attack_facing_locked: bool = false
var _last_hurt_reaction: Dictionary = {}

var data: Dictionary = {}
var _model_presentation_data: Dictionary = {}
var move_manifest: Dictionary = {}
var damage_percent: float = 0.0
var stocks: int = 3
var aura: float = 0.0
var shield_health: float = 100.0
var _shield_stun_limit: float = 0.25
var air_jumps_left: int = 1
var invincible: bool = false
var shielding: bool = false
var controls_enabled: bool = true
var combat_closed: bool = false # Terminal match boundary, separate from pause/countdown.
var _input_edge_held: Dictionary = {}
# One optional remote control source; local/touch/CPU behavior remains unchanged.
var remote_controls

func _button_held(suffix: String) -> bool:
	if remote_controls != null: return remote_controls.held(suffix)
	return Input.is_action_pressed("p%d_%s" % [slot, suffix])

var _training_dummy_owned_actions: Dictionary = {}
var use_training_physics_clock := false
var _training_timeouts: Array = []
var use_network_physics_clock := false
var _network_clock := 0
var _network_deadline_id := 0
var _network_deadlines: Array = []
var spawn_point: Vector2 = Vector2.ZERO
var combo_count: int = 0
var authored_cancel_history: Array=[]
var hitstun_remaining: float = 0.0
var grabbed_target = null
var grabbed_by = null
var platform_half_width: float = 400.0
var platform_center_x: float = 0.0
var platform_surface_y: float = 280.0
var ledges_enabled: bool = true
var _ledge_anchor_l: Vector2 = Vector2(-400, 280)
var _ledge_anchor_r: Vector2 = Vector2(400, 280)

var state_machine
var move_runner
var hit_resolver
var projectile_spawner
var combat_feedback
var cpu
var animator

@onready var body: ColorRect = $Body
@onready var model_3d = $Model3D
@onready var hurtbox: Area2D = $Hurtbox
@onready var hitbox: Area2D = $Hitbox
@onready var label: Label = $NameLabel
@onready var hitbox_debug: ColorRect = $HitboxDebug
@onready var hurtbox_debug: ColorRect = $HurtboxDebug
@onready var aura_vfx: ColorRect = $AuraVfx
@onready var grab_range_debug: ColorRect = $GrabRangeDebug

var _hitstop: float = 0.0
var _spectral_charge_slot := -1
var _spectral_renderer: Node2D
var _current_move: Dictionary = {}
var _pending_attack_cmd: String = ""
var _last_state: String = ""
var _aura_sfx_hook: bool = false
var _elemental_audio: Node
var _last_hit_result: Dictionary = {}
var _last_knockback: Vector2 = Vector2.ZERO
var _last_shield_damage: float = 0.0
var _cpu_telegraph_remaining: float = 0.0
var _cpu_telegraph_cmd: String = ""
var _telegraph_pulse: Node2D = null
var _spectral_telegraph_slot := -1
var _base_modulate: Color = Color.WHITE
var _last_element_effect: String = ""
var _throw_direction: String = ""
var _grab_throw_latch: bool = false
var _grab_acquisition_activation := -1
var _releasing_grab := false
var _grab_whiff_activation := -1
var _grab_presentation: Node
var _jab_chain: int = 0
var _show_grab_range: bool = false
var _show_projectile_boxes: bool = false
var _jump_short_hop: bool = false
var _was_airborne: bool = false
var _fast_falling: bool = false
var _air_dodge_used: bool = false
var _dodge_cooldown: float = 0.0
var _ledge_side: int = 0
var _ledge_regrab_cooldown := 0.0
var _di_strength: String = "medium"
var _pending_landing_from_attack: bool = false
var armor_frames_remaining: float = 0.0
var phase_cancel_remaining: float = 0.0
var _batch_locomotion := false
var dash_cancel_remaining: float = 0.0
var _runtime_hooks_seen: Dictionary = {}
var grab_mash: float = 0.0
var _recent_move_ids: Array = []
var last_impact_readable: bool = false
var last_feedback_tier: String = ""
var _fighter_def: Dictionary = {}
var _forms_doc: Dictionary = {}
var _current_form_id: String = ""
var _transform_pipeline
var _transform_activations: int = 0
var _transform_sequence_active: bool = false
var _transform_match_closed: bool = false

func _ready() -> void:
	perfect_guard.setup(self)
	shield_break_8c.setup(self)
	_form_audio_8c=preload("res://scripts/audio/transformation_audio_8c.gd").new()
	add_child(_form_audio_8c);_form_audio_8c.setup(self)
	party_overdrive.setup(self)
	add_to_group("fighters")
	state_machine = _FighterStateMachine.new()
	add_child(state_machine)
	state_machine.setup(self)
	state_machine.state_changed.connect(_on_state_changed)
	move_runner = _MoveRunner.new()
	add_child(move_runner)
	move_runner.active_frames_tick.connect(_on_move_active)
	move_runner.move_ended.connect(_on_move_ended)
	move_runner.phase_changed.connect(_on_phase_changed)
	hit_resolver = _HitResolver.new()
	add_child(hit_resolver)
	projectile_spawner = _ProjectileSpawner.new()
	add_child(projectile_spawner)
	projectile_spawner.setup(self)
	combat_feedback = _CombatFeedback.new()
	add_child(combat_feedback)
	hit_resolver.combat_feedback = combat_feedback
	cpu = _CpuController.new()
	animator = _FighterAnimator.new()
	add_child(animator)
	_transform_pipeline = _TransformPipeline.new()
	_transform_pipeline.setup(self)
	_transform_pipeline.transform_completed.connect(_on_transform_completed)
	if body:
		animator.setup(self, body)
	facing = 1 if slot == 1 else -1
	_setup_shapes()
	if hitbox_debug:
		hitbox_debug.visible = false
		hitbox_debug.add_to_group("hitbox_debug")
	if hurtbox_debug:
		hurtbox_debug.visible = false
		hurtbox_debug.add_to_group("hurtbox_debug")
	if aura_vfx:
		aura_vfx.visible = false
	if grab_range_debug:
		grab_range_debug.visible = false
		grab_range_debug.size = Vector2(_CombatMath.GRAB_RANGE_PX, 36)
		grab_range_debug.color = Color(0.2, 0.8, 1.0, 0.25)
	var expression=preload("res://scripts/visual/combat_expression_director.gd").new()
	expression.name="CombatExpressionDirector";add_child(expression);expression.setup(self)
	_grab_presentation=preload("res://scripts/visual/elemental_grab_throw_presentation.gd").new()
	_grab_presentation.name="ElementalGrabThrow";add_child(_grab_presentation);_grab_presentation.setup(self)
	_guard_presentation=preload("res://scripts/visual/elemental_guard_8c.gd").new()
	_guard_presentation.setup(self)

func get_effective_combat_aura() -> float:
	return 0.0 if party_overdrive.active() else aura

func _party_element() -> Dictionary:
	return _DataLoader.find_move(move_manifest,"aura_burst").get("element_effect",{}).duplicate(true)

func get_aura() -> float:
	return aura

func get_aura_level() -> int:
	return _AuraScaler.aura_level(aura)


func get_aura_tier() -> int:
	return _AuraTierContract.tier_from_aura(aura)


func get_forms_doc() -> Dictionary:
	return _forms_doc


func get_current_form_id() -> String:
	return _current_form_id


func get_transform_activations() -> int:
	return _transform_activations


func attempt_transform() -> bool:
	if _transform_pipeline == null:
		return false
	return _transform_pipeline.attempt_transform()


func can_start_transform_sequence() -> bool:
	if _transform_match_closed or party_overdrive.state != "BASE": return false
	# Playable cosmic advancement is separate from authored Story boss context.
	if fighter_id in ["yin", "yang"] and get_meta("story_cosmic_contract", false): return false
	return controls_enabled and stocks > 0 and grabbed_by == null and grabbed_target == null and state_machine != null and state_machine.can_attack() and not move_runner.active


func tick_transform_pipeline(delta: float, game_paused: bool = false) -> void:
	if _transform_pipeline != null:
		_transform_pipeline.tick(delta, game_paused)


func apply_form(form_id: String) -> void:
	if _forms_doc.is_empty():
		return
	var entry: Dictionary = _FormDefinition.form_entry(_forms_doc, form_id)
	if entry.is_empty():
		return
	var previous := _current_form_id
	_current_form_id = form_id
	if pink_bloom != null:
		pink_bloom.set_form(form_id, true)
	if model_3d != null and model_3d.has_method("set_form_id"):
		model_3d.set_form_id(form_id, entry)
	var idle_clip := str(entry.get("transformed_idle_clip", entry.get("idle_clip", "idle")))
	if model_3d != null and model_3d.has_method("play_clip"):
		model_3d.play_clip(idle_clip)
	if fighter_id == "rosamere" and previous != form_id:
		if not previous.is_empty():
			_RosamereFormPresentation.emit_petals(self, form_id)
			var rose_sfx = preload("res://scripts/audio/v1_candidate_sfx.gd")
			rose_sfx.play_event("rosamere", "rosamere.form." + previous.to_lower() + ".out", self)
			rose_sfx.play_event("rosamere", "rosamere.form." + form_id.to_lower() + ".in", self)
			set_meta("rosamere_form_audio_frame", Engine.get_process_frames())
		var presentation: Dictionary = entry.get("presentation", {})
		set_meta("rosamere_presentation", presentation)
		set_meta("rosamere_last_transition", {
			"from": previous,
			"to": form_id,
			"clip": idle_clip,
			"deterministic": true,
			"final_art_approved": false,
		})


func on_transform_sequence_start(_from: String, _to: String) -> void:
	_transform_sequence_active = true
	state_machine.enter(_FighterStates.AURA_BURST_STARTUP)
	if model_3d != null and model_3d.has_method("begin_form_sequence") and model_3d.begin_form_sequence(_to):
		_form_audio_8c.begin(_to,1 if _FormDefinition.form_entry(_forms_doc,_to).ladder_step in ["AWAKENED_BUILD","COSMIC_SURGE"] else 2)
		return
	preload("res://scripts/audio/v1_candidate_sfx.gd").play_event(fighter_id,"transform",self)
	if model_3d != null and model_3d.has_method("play_clip"):
		var target: Dictionary = _FormDefinition.form_entry(_forms_doc, _to)
		model_3d.play_clip(str(target.get("transform_in_clip", "aura_charge")))


func on_transform_sequence_tick(progress: float) -> void:
	_form_audio_8c.sample(progress)
	if model_3d != null and model_3d.has_method("set_transform_progress"):
		model_3d.set_transform_progress(progress)


func _on_transform_completed(_fid: String, _form_id: String) -> void:
	_form_audio_8c.complete()
	if model_3d != null:model_3d.end_form_sequence()
	_transform_sequence_active = false
	_transform_activations += 1
	state_machine.enter(_FighterStates.IDLE)
	aura = maxf(0.0, aura - 25.0)


func on_transform_sequence_cancelled(_reason: String) -> void:
	_form_audio_8c.cancel()
	if model_3d != null:model_3d.end_form_sequence()
	_transform_sequence_active = false
	if model_3d != null and model_3d.has_method("set_transform_progress"):
		model_3d.set_transform_progress(0.0)
	# The interrupting hurt/grab/KO state retains authority. No idle transition,
	# aura refund or successful-transformation cost may be issued by cancellation.
	_set_aura_vfx(false)


func reset_legacy_transformation(reason: String) -> void:
	if _transform_pipeline != null: _transform_pipeline.cancel(reason)
	_transform_sequence_active = false
	var base_form := _FormDefinition.default_form_id(_forms_doc)
	if not base_form.is_empty() and _current_form_id != base_form: apply_form(base_form)
	if model_3d != null and model_3d.has_method("set_transform_progress"):
		model_3d.set_transform_progress(0.0)


func close_transformation_for_match_end() -> void:
	if is_instance_valid(_form_audio_8c):_form_audio_8c.clear()
	shield_break_8c.reset("match_end")
	if _guard_presentation != null:_guard_presentation.clear("match_end")
	_cancel_grab_acting_presentation("match_end")
	_release_grab_links("match_end")
	if _grab_presentation!=null:_grab_presentation.clear("match_end")
	party_overdrive.reset("match_end")
	perfect_guard.reset()
	_transform_match_closed = true
	if _transform_pipeline != null: _transform_pipeline.cancel("match_end")


func close_combat_for_match_end(won: bool = false) -> void:
	if combat_closed: return
	combat_closed = true
	_training_timeouts.clear()
	_network_deadlines.clear()
	controls_enabled = false
	_pending_attack_cmd = ""
	if cpu != null and (is_cpu or dummy_mode == "cpu"): cpu.clear_simulated_inputs()
	close_transformation_for_match_end()
	if move_runner != null: move_runner.cancel()
	if hitbox != null: hitbox.set_deferred("monitoring", false)
	if projectile_spawner != null: projectile_spawner.clear_all()
	_set_aura_vfx(false)
	_hitstop = 0.0
	if model_3d != null and model_3d.get_animation_controller() != null:
		model_3d.get_animation_controller().presentation_frozen = false
	_current_move.clear()
	if state_machine != null and state_machine.current_state != _FighterStates.KO:
		state_machine.enter(_FighterStates.VICTORY if won else _FighterStates.DEFEAT)

func configure(id: String, player_slot: int, cpu_flag: bool, stock_count: int, spawn: Vector2) -> void:
	clear_training_dummy_inputs()
	_network_deadlines.clear()
	_network_clock = 0
	_network_deadline_id = 0
	combat_closed = false
	if is_instance_valid(_form_audio_8c):_form_audio_8c.clear()
	shield_break_8c.reset("character_change")
	if _guard_presentation != null:_guard_presentation.clear("character_change")
	_release_grab_links("character_change")
	if _grab_presentation!=null:_grab_presentation.clear("character_change")
	party_overdrive.reset("character_change")
	perfect_guard.reset()
	if _transform_pipeline != null: _transform_pipeline.cancel("fighter_reconfigured")
	_transform_match_closed = false
	_cosmic_counter_activation = -1
	cosmic_kit_history.clear()
	pink_bloom_history.clear()
	pink_bloom = null
	if has_meta("story_cosmic_contract"):
		remove_meta("story_cosmic_contract")
	fighter_id = id
	slot = player_slot
	# _ready faces the scene default. Slot is assigned here, after that.
	facing = 1 if slot == 1 else -1
	# Story and team encounters may have more actors than the two local defaults.
	# CPU control uses the same action names as human slots.
	for suffix in ["left", "right", "up", "down", "jump", "attack", "special", "shield", "grab", "dodge", "taunt"]:
		var action := "p%d_%s" % [slot, suffix]
		if not InputMap.has_action(action): InputMap.add_action(action)
	is_cpu = cpu_flag
	# Human-controlled slots must not inherit the training "cpu" dummy default,
	# or CpuController keeps synthesizing pN_shield/attack on top of real input
	# (production local-versus P1 was dual-driven and could trap in shield_hold).
	if not cpu_flag and dummy_mode == "cpu":
		dummy_mode = "idle"
	stocks = stock_count
	spawn_point = spawn
	data = _DataLoader.load_fighter(id)
	move_manifest = _DataLoader.load_moves(id)
	_fighter_def = _FighterDefinition.build(id, data)
	_forms_doc = _fighter_def.get("forms_doc", {})
	_current_form_id = str(_fighter_def.get("default_form_id", ""))
	if fighter_id == "rosamere":
		pink_bloom = _PinkBloomSystems.new()
		pink_bloom.reset(maxi(1, slot))
		if not _current_form_id.is_empty():
			pink_bloom.set_form(_current_form_id, true)
		_RosamereFormPresentation.apply_to_fighter(self, _current_form_id if not _current_form_id.is_empty() else "FAMILIAR_ROSE", "")
	if model_3d != null and model_3d.has_method("set_form_id") and not _current_form_id.is_empty():
		model_3d.set_form_id(_current_form_id, _FormDefinition.form_entry(_forms_doc, _current_form_id))
	if model_3d != null and model_3d.has_method("set_presentation_context"):
		model_3d.set_presentation_context(_PresentationContext.battle_context_for_slot(slot, cpu_flag))
	var model_data := data.duplicate()
	var gs_variant = get_node_or_null("/root/GameState")
	var variant := "male"
	if gs_variant != null:
		variant = str(gs_variant.p1_body_variant if player_slot == 1 else gs_variant.p2_body_variant)
	model_data["body_variant"] = "female" if variant == "female" else "male"
	var campaign_runtime = get_node_or_null("/root/CampaignRuntime")
	if gs_variant != null and gs_variant.mode != "story" and gs_variant.mode != "ova" and campaign_runtime != null:
		var skin: String = gs_variant.p1_story_skin if player_slot == 1 else gs_variant.p2_story_skin
		if skin == "PRISMATIC_GRAY" and id in campaign_runtime.progress.get("gray_routes", []):
			model_data["collectible_review_form"] = "PRISMATIC_GRAY"
	data = model_data
	_model_presentation_data = data
	var model_loaded: bool = model_3d != null and model_3d.configure(data)
	if model_3d != null and model_3d.has_method("set_presentation_context"):
		# Fresh battle context after configure — never keep a mutated select instance.
		model_3d.set_presentation_context(_PresentationContext.battle_context_for_slot(slot, cpu_flag))
	if body:
		# CP2: keep ColorRect hidden unless ensure_visible_presentation proves model failed.
		body.visible = false
	if model_3d:
		model_3d.set_facing(facing)
	if animator:
		animator.set_proxy_visible(false)
	ensure_visible_presentation()
	shield_health = float(data.get("shieldProfile", {}).get("maxHealth", 100))
	var gs = get_node_or_null("/root/GameState")
	var cpu_seed: int = 0
	var cpu_level: int = 2
	if gs != null:
		if "match_seed" in gs:
			cpu_seed = int(gs.match_seed)
		if is_cpu and "cpu_level" in gs:
			cpu_level = int(gs.cpu_level)
	cpu.setup(self, cpu_level, cpu_seed)
	_setup_shapes()
	if body and data.has("color"):
		body.color = Color(data.get("color"))
	if label:
		_apply_slot_combat_label()
	if aura_vfx and data.has("auraColor"):
		aura_vfx.color = Color(data.get("auraColor"))
		aura_vfx.color.a = 0.35


func is_model_loaded() -> bool:
	return model_3d != null and model_3d.is_model_loaded()


## Wave016/017/020: never leave nameplate visible with no fighter body representation.
## Invariant: FIGHTER_LOGIC_ACTIVE && FIGHTER_EXPECTED_VISIBLE -> VISIBLE_RENDERABLE_FIGHTER_BODY_REQUIRED
## CP2: prefer canonical Model3D heal/recreate; ColorRect Body is legacy and counted.
func ensure_visible_presentation() -> void:
	var model_ok := is_model_loaded()
	if model_ok and model_3d != null and model_3d.has_method("is_visible_renderable_body"):
		if not model_3d.is_visible_renderable_body():
			if model_3d.has_method("heal_visibility_if_needed"):
				model_3d.heal_visibility_if_needed()
			model_ok = model_3d.is_visible_renderable_body() if model_3d.has_method("is_visible_renderable_body") else is_model_loaded()
	# OWNER-REG-014: attempt final-screen heal without immediately demoting to ColorRect.
	# SubViewport may need a frame before opaque pixels exist; ColorRect only after scene-tree fail.
	if model_ok and model_3d != null and model_3d.has_method("heal_final_screen_visibility_if_needed"):
		if model_3d.has_method("is_final_screen_visible_body") and not model_3d.is_final_screen_visible_body():
			model_3d.heal_final_screen_visibility_if_needed()
	# Retry canonical configure once before any ColorRect fallback.
	if not model_ok and model_3d != null and not data.is_empty():
		if model_3d.has_method("configure"):
			model_3d.configure(_model_presentation_data if not _model_presentation_data.is_empty() else data)
		if model_3d.has_method("heal_visibility_if_needed"):
			model_3d.heal_visibility_if_needed()
		if model_3d.has_method("heal_final_screen_visibility_if_needed"):
			model_3d.heal_final_screen_visibility_if_needed()
		model_ok = is_model_loaded()
		if model_ok and model_3d.has_method("is_visible_renderable_body"):
			model_ok = model_3d.is_visible_renderable_body()
		if model_ok:
			var _AssetResolver = load("res://scripts/visual/fighter_asset_resolver.gd")
			if _AssetResolver:
				_AssetResolver.note_canonical_recovery()
	var body_ok := body != null and body.visible
	if not model_ok and body != null:
		body.visible = true
		body_ok = true
		if animator and animator.has_method("set_proxy_visible"):
			animator.set_proxy_visible(true)
		var _AR = load("res://scripts/visual/fighter_asset_resolver.gd")
		if _AR:
			_AR.note_legacy_fallback()
	if label:
		_apply_slot_combat_label()
		label.visible = model_ok or body_ok
	if model_ok and body != null:
		body.visible = false
		if animator and animator.has_method("set_proxy_visible"):
			animator.set_proxy_visible(false)
	if label and label.visible and not model_ok and not body_ok:
		label.visible = false


func get_final_screen_visibility_witness() -> Dictionary:
	if model_3d != null and model_3d.has_method("get_final_screen_visibility_witness"):
		var w: Dictionary = model_3d.get_final_screen_visibility_witness()
		w["fighter_slot"] = slot
		w["fighter_global_position"] = {"x": global_position.x, "y": global_position.y}
		w["legacy_colorrect_visible"] = body != null and body.visible
		return w
	return {
		"SCENE_TREE_VISIBLE": false,
		"FINAL_SCREEN_VISIBLE": false,
		"invisible_failure_class": "MODEL3D_MISSING",
	}


func get_battle_presentation_trace() -> Dictionary:
	var trace := {
		"selected_fighter_id": fighter_id,
		"battle_requested_fighter_id": fighter_id,
		"battle_model_instance_id": str(model_3d.get_instance_id()) if model_3d else "",
		"battle_visible_mesh_count": 0,
		"fallback_used": body != null and body.visible,
	}
	if model_3d != null and model_3d.has_method("get_presentation_trace"):
		var p: Dictionary = model_3d.get_presentation_trace()
		trace["battle_representation_id"] = str(p.get("representation_id", ""))
		trace["battle_model_asset"] = str(p.get("path", ""))
		trace["select_representation_id"] = str(p.get("representation_id", ""))
	if model_3d != null and model_3d.has_method("is_visible_renderable_body") and model_3d.is_visible_renderable_body():
		trace["battle_visible_mesh_count"] = 1
	elif body != null and body.visible:
		trace["battle_visible_mesh_count"] = 0 # ColorRect is not a renderable mesh success for CP2
	return trace


func _apply_slot_combat_label() -> void:
	if label == null:
		return
	var tag := "P%d" % slot
	if is_cpu:
		tag = "CPU" if slot != 1 else "P1"
	label.text = tag
	label.add_theme_font_size_override("font_size", 11)
	label.modulate = Color(1, 1, 1, 0.72)


func assert_visible_body_invariant() -> Dictionary:
	var logic_active := stocks > 0 and visible
	var expected := logic_active and is_inside_tree()
	var model_ok := is_model_loaded()
	if model_ok and model_3d != null and model_3d.has_method("is_visible_renderable_body"):
		model_ok = model_3d.is_visible_renderable_body()
	var body_ok := body != null and body.visible and body.modulate.a > 0.05
	var body_count := 0
	if model_ok:
		body_count += 1
	if body_ok:
		body_count += 1
	# Documented dual: ColorRect body is emergency fallback only when model fails —
	# ensure_visible_presentation hides body when model_ok, so count should be 1.
	if model_ok and body != null and body.visible:
		# Self-heal duplicate (model + ColorRect both showing).
		body.visible = false
		body_ok = false
		body_count = 1
	var ok := (not expected) or model_ok or body_ok
	var name_only := label != null and label.visible and not model_ok and not body_ok
	var zero_body := expected and not model_ok and not body_ok
	return {
		"FIGHTER_LOGIC_ACTIVE": logic_active,
		"FIGHTER_EXPECTED_VISIBLE": expected,
		"VISIBLE_RENDERABLE_FIGHTER_BODY": model_ok or body_ok,
		"VISIBLE_BODY_COUNT": body_count if expected else 0,
		"VISIBLE_BODY_ZERO": zero_body,
		"VISIBLE_BODY_DUPLICATE": body_count > 1,
		"NAMEPLATE_ONLY_GHOST": name_only,
		"PASS": ok and not name_only and not zero_body,
	}


## Test harness hook — forces airborne resolution without inventing player controls.
var _force_airborne_test: bool = false

var _wave017_vis_accum: float = 0.0
var _wave017_ghost_events: int = 0

func force_airborne_for_test(airborne: bool) -> void:
	_force_airborne_test = airborne


func get_weight() -> float:
	return float(data.get("weight", 100))

func get_damage_dealt_mult() -> float:
	return float(data.get("damageDealt_mult", data.get("damageDealtMult", 1.0)))

func get_run_speed() -> float:
	return float(data.get("runSpeed", 280))

func get_dash_speed() -> float:
	return float(data.get("dashSpeed", 420))

func get_air_speed() -> float:
	var base := float(data.get("airSpeed", 220))
	var bonus: float = _AuraIdentity.air_drift_bonus(fighter_id, get_effective_combat_aura(), str(data.get("combatTag", "")))
	return base * (1.0 + bonus)

func get_air_accel() -> float:
	var from_data := float(data.get("airAccel", 0.0))
	if from_data > 1.0:
		return from_data
	return _AuraIdentity.air_accel(fighter_id, str(data.get("combatTag", "")))

func get_traction() -> float:
	var from_data := float(data.get("groundTraction", 0.0))
	if from_data > 1.0:
		return from_data
	return _AuraIdentity.ground_traction(fighter_id, str(data.get("combatTag", "")))

func get_charge_move_mult() -> float:
	return _AuraIdentity.charge_move_mult(fighter_id, str(data.get("combatTag", "")))

func get_jump_strength() -> float:
	return float(data.get("jumpStrength", 620))

func get_fall_speed() -> float:
	return float(data.get("fallSpeed", 1800))

func tick_combat_frame() -> void:
	if combat_closed: return
	perfect_guard.tick()
	party_overdrive.tick()
	if pink_bloom != null:
		pink_bloom.advance_frame()
	if model_3d != null and model_3d.get_animation_controller() != null:
		model_3d.get_animation_controller().presentation_frozen = _hitstop > 0.0
	if _hitstop > 0.0:
		return
	# Present the next authoritative move frame before its collision callbacks.
	if model_3d != null and move_runner.active:
		var before_controller = model_3d.get_animation_controller()
		if before_controller != null: before_controller.synchronize_move(move_runner.total_frame+1,move_runner.move_data)
	move_runner.tick_sim_frame()
	projectile_spawner.tick_all()
	_sync_attack_phase_state()
	if model_3d != null and move_runner.active:
		var controller = model_3d.get_animation_controller()
		if controller != null: controller.synchronize_move(move_runner.total_frame,move_runner.move_data)
	if move_runner != null and move_runner.is_active_phase():
		_poll_hitbox_overlaps()

func _physics_process(delta: float) -> void:
	if combat_closed: return
	if use_training_physics_clock: _tick_training_timeouts(delta)
	elif use_network_physics_clock: _tick_network_deadlines()
	shield_break_8c.observe_guard(_read_shield())
	if _guard_presentation != null:_guard_presentation.tick(delta)
	_wave017_vis_accum += delta
	if _wave017_vis_accum >= 0.25:
		_wave017_vis_accum = 0.0
		var inv := assert_visible_body_invariant()
		if not bool(inv.get("PASS", true)):
			_wave017_ghost_events += 1
			ensure_visible_presentation()

	_ledge_regrab_cooldown = maxf(0.0, _ledge_regrab_cooldown - delta)
	_tick_cpu_telegraph(delta)
	if _hitstop > 0.0:
		_hitstop -= delta
		return
	if _dodge_cooldown > 0.0:
		_dodge_cooldown = maxf(0.0, _dodge_cooldown - delta)
	_AuraSpecialRuntime.tick_fighter(self, delta)
	if _transform_pipeline != null:
		var paused := get_tree().paused if get_tree() != null else false
		_transform_pipeline.tick(delta, paused)
	_tick_shield_regen(delta)
	# Kaia air-drift stamp (runtime, not data-only).
	if not is_on_floor() and _AuraIdentity.air_drift_bonus(fighter_id, get_effective_combat_aura(), str(data.get("combatTag", ""))) > 0.0:
		stamp_runtime_hook("air_drift")
	# A stale pair must never restore a hold over the interrupting hurt/KO state.
	if grabbed_target != null and (not is_instance_valid(grabbed_target) or grabbed_target.grabbed_by != self):
		_release_grab_links("invalid_target")
	if grabbed_by != null and (not is_instance_valid(grabbed_by) or grabbed_by.grabbed_target != self):
		_release_grab_links("invalid_owner")
	# A hanging CPU must produce recovery input before the ledge state reads it.
	if state_machine.current_state == _FighterStates.LEDGE_HANG and is_cpu and controls_enabled:
		cpu.tick(delta, _find_opponent())
	state_machine.update(delta)
	if grabbed_by != null:
		global_position = grabbed_by.global_position + Vector2(24 * grabbed_by.facing, -8)
		velocity = Vector2.ZERO
		return
	if state_machine.current_state == _FighterStates.LEDGE_HANG:
		return
	if state_machine.current_state in [_FighterStates.HITSTUN, _FighterStates.LAUNCHED, _FighterStates.TUMBLE, _FighterStates.HURT_LIGHT, _FighterStates.HURT_HEAVY]:
		if dummy_mode in ["di_in", "di_out"]:
			_dummy_apply_di()
		velocity.y += get_fall_speed() * delta
		move_and_slide()
		_check_ledge_grab()
		_check_edge()
		_track_landing()
		return
	if is_cpu or dummy_mode == "cpu":
		if controls_enabled:
			cpu.tick(delta, _find_opponent())
		elif cpu != null and cpu.has_method("clear_simulated_inputs"):
			cpu.clear_simulated_inputs()
	elif dummy_mode != "idle":
		_dummy_tick(delta)
	if controls_enabled:
		_apply_movement(delta)
		# Handle attack/special BEFORE idle aura decay so a full meter (100)
		# can still trigger aura_burst on the same frame it would otherwise decay.
		_handle_actions()
	else:
		if is_on_floor():
			velocity.x = move_toward(velocity.x, 0.0, get_run_speed() * delta * 8.0)
	_tick_idle_aura_decay(delta)
	move_and_slide()
	_sync_motion_state()
	_check_ledge_grab()
	_check_edge()
	_track_landing()
	_play_current_animation(state_machine.current_state)
	if not _batch_locomotion:sync_locomotion_presentation()

func sync_locomotion_presentation() -> void:
	# Bound battles sample gait/support after shared body spacing, so blocked
	# approach motion does not advance the feet as if the root walked through.
	if model_3d != null and model_3d.get_animation_controller() != null:
		model_3d.get_animation_controller().synchronize_locomotion(global_position,model_3d,is_on_floor())

func _apply_movement(delta: float) -> void:
	if state_machine.current_state == _FighterStates.JUMP_SQUAT:
		velocity.x = move_toward(velocity.x, 0.0, get_run_speed() * delta * 4.0)
		if not _read_jump_held():
			_jump_short_hop = true
		return
	if state_machine.current_state in [_FighterStates.LAND, _FighterStates.AIR_DODGE, _FighterStates.DODGE_ACTIVE, _FighterStates.DODGE_RECOVERY]:
		if not is_on_floor() and state_machine.current_state == _FighterStates.AIR_DODGE:
			velocity.y += get_fall_speed() * 0.35 * delta
		elif is_on_floor():
			velocity.x = move_toward(velocity.x, 0.0, get_run_speed() * delta * 6.0)
		return
	if not state_machine.can_move():
		if party_overdrive.owns_motion() and not is_on_floor():velocity.y += get_fall_speed() * delta
		if is_on_floor():
			velocity.x = move_toward(velocity.x, 0.0, get_run_speed() * delta * 8.0)
		return
	var axis: float = _read_axis()
	# Held charge owns its presentation state. Locomotion still applies, but
	# entering idle/walk/fall each frame would stop and restart its audio/emitter.
	var charging: bool = state_machine.current_state in [_FighterStates.AURA_CHARGE, _FighterStates.AURA_READY]
	if not is_on_floor():
		_fast_falling = velocity.y > 80 and not _read_jump_held() and _read_down()
		var ff: float = FAST_FALL_MULT if _fast_falling else 1.0
		velocity.y += get_fall_speed() * ff * delta
	else:
		air_jumps_left = int(data.get("maxJumps", 2)) - 1
		_air_dodge_used = false
		_fast_falling = false
		if velocity.y > 0:
			velocity.y = 0.0
	if absf(axis) > 0.1:
		# Grounded facing follows stick unless an attack locked presentation facing.
		# Airborne facing stays put so back-airs remain reachable.
		if is_on_floor() and not _attack_facing_locked:
			facing = 1 if axis > 0 else -1
		var spd: float = get_run_speed()
		if absf(axis) > 0.75 and is_on_floor():
			spd = get_dash_speed()
			if not charging: state_machine.enter(_FighterStates.DASH)
		else:
			if is_on_floor() and not charging:
				state_machine.enter(_FighterStates.RUN if absf(velocity.x) > spd * 0.5 else _FighterStates.WALK)
		if state_machine.current_state == _FighterStates.AURA_CHARGE:
			spd *= get_charge_move_mult()
		var target_x: float = axis * (spd if is_on_floor() else get_air_speed())
		if is_on_floor():
			velocity.x = move_toward(velocity.x, target_x, get_traction() * delta)
		else:
			velocity.x = move_toward(velocity.x, target_x, get_air_accel() * delta)
		if body:
			body.scale.x = absf(body.scale.x) * facing
		if model_3d:
			model_3d.set_facing(facing)
	else:
		var stop: float = get_traction() if is_on_floor() else get_air_accel() * 0.45
		velocity.x = move_toward(velocity.x, 0.0, stop * delta)
		if is_on_floor() and not charging and not _FighterStates.is_attack_state(state_machine.current_state):
			if absf(velocity.x) < 10.0:
				state_machine.enter(_FighterStates.IDLE)
	if _read_jump_pressed():
		if is_on_floor() and state_machine.current_state != _FighterStates.JUMP_SQUAT:
			_jump_short_hop = false
			state_machine.enter(_FighterStates.JUMP_SQUAT)
		elif air_jumps_left > 0 and not is_on_floor():
			velocity.y = -get_jump_strength() * 0.9
			air_jumps_left -= 1
			state_machine.enter(_FighterStates.DOUBLE_JUMP)

func _handle_actions() -> void:
	var guard_held:bool=_read_shield()
	var guard_pressed:bool=guard_held and not bool(_input_edge_held.get("guard_button",false))
	_input_edge_held["guard_button"]=guard_held
	# Existing normalized taunt edge. Hardware/PartyLink mapping belongs elsewhere.
	if _input_edge("taunt") and party_overdrive.action():return
	# These routes share press edges. Sample once so a declined identity cancel
	# cannot consume touch/fallback edges before the exact authored resolver.
	var cancel_edges: Dictionary = {}
	if _FighterStates.is_attack_state(state_machine.current_state) and move_runner != null and move_runner.active:
		# Direction is part of this edge sample. A later stick read can miss a
		# one-frame down chord and fall through to the neutral jab chain.
		cancel_edges = {
			"axis": _read_axis(),
			"up": _read_up(),
			"down": _read_down(),
			"attack": _read_attack_pressed(),
			"special": _read_special_pressed(),
			"grab": _read_grab_pressed(),
		}
		if phase_cancel_remaining > 0.0: cancel_edges["dodge"] = _read_dodge_pressed()
	# Vesper phase cancel / Juno dash cancel — interrupt recovery when windows are live.
	if _try_identity_cancel(cancel_edges):
		return
	if state_machine.current_state == _FighterStates.GRAB_HOLD:
		_throw_direction = _ThrowResolver.read_throw_direction(self)
		if grab_range_debug:
			grab_range_debug.visible = _show_grab_range
		return
	# is_on_floor() still describes the previous slide on the jump-impulse
	# frame. Ground guard cannot replace an ascending jump, or its movement
	# lock would preserve that impulse indefinitely instead of applying gravity.
	var grounded_guard := is_on_floor() and velocity.y >= 0.0
	# Release an invalid guard before its action-lock gate. Air dodge remains
	# separate; the existing guard policy only permits shielding on the ground.
	var guard_step := _CombatOutcome.guard_transition(
		state_machine.current_state,
		guard_held,
		guard_pressed,
		grounded_guard,
		shield_break_8c.guard_allowed() and not is_aura_input_held(),
		not state_machine.can_attack()
	)
	var guard_state := str(guard_step.get("state", state_machine.current_state))
	if guard_state != state_machine.current_state:
		if bool(guard_step.get("begin_parry", false)):
			perfect_guard.begin()
		shielding = guard_state in [_FighterStates.SHIELD_START, _FighterStates.SHIELD_HOLD]
		state_machine.enter(guard_state)
		var guard_event := str(guard_step.get("event", ""))
		if guard_event != "":
			shield_event.emit({"event": guard_event, "state": guard_state, "damage_applied": 0.0, "stocks_delta": 0})
	if guard_state in [_FighterStates.SHIELD_START, _FighterStates.SHIELD_HOLD]:
		return
	if not state_machine.can_attack():
		_try_authored_attack_cancel(cancel_edges)
		return
	if _pending_attack_cmd != "":
		_start_move_by_command(_pending_attack_cmd)
		_pending_attack_cmd = ""
		return
	if _read_transform_input() and _transform_pipeline != null and _transform_pipeline.can_attempt_transform():
		if _transform_pipeline.attempt_transform():
			return
	if is_aura_input_held() and not party_overdrive.active():
		tick_aura_charge(get_physics_process_delta_time())
		if aura < 100.0:
			state_machine.enter(_FighterStates.AURA_CHARGE)
			_set_aura_vfx(true)
		else:
			state_machine.enter(_FighterStates.AURA_READY)
			_set_aura_vfx(true)
		# Jump cancels charge (platform-fighter interrupt, not locked).
		if _read_jump_pressed() and is_on_floor() and state_machine.current_state != _FighterStates.JUMP_SQUAT:
			if _elemental_audio != null: _elemental_audio.cancel_charge()
			_set_aura_vfx(false)
			_jump_short_hop = false
			state_machine.enter(_FighterStates.JUMP_SQUAT)
			return
	elif state_machine.current_state in [_FighterStates.AURA_CHARGE, _FighterStates.AURA_READY]:
		state_machine.enter(_FighterStates.IDLE)
		_set_aura_vfx(false)
	if _read_aura_burst() and aura >= 100.0 and not party_overdrive.active():
		_start_move_by_command("aura_burst")
		return
	if _read_dodge_pressed():
		_start_dodge()
	if _read_grab_pressed():
		_start_move("grab")
	var attack_pressed := _read_attack_pressed()
	var special_pressed := _read_special_pressed()
	if attack_pressed and special_pressed and is_on_floor() and not is_aura_input_held() and aura < 100.0:
		_start_move_by_command("attack_heavy")
		return
	if attack_pressed:
		if aura >= 100.0 and not party_overdrive.active():
			_start_move_by_command("aura_burst")
			return
		var cmd: String = _resolve_attack_command()
		_start_move_by_command(cmd)
	if special_pressed and not is_aura_input_held():
		_start_move_by_command(_resolve_special_command())

func _start_move(move_id: String) -> void:
	var m: Dictionary = _DataLoader.find_move(move_manifest, move_id)
	if not m.is_empty():
		_start_move_dict(m)

func _try_authored_attack_cancel(edges: Dictionary = {}) -> bool:
	# Existing explicit manifest links only; no new frame windows or hitstun.
	# Public press edges remain required. Shield/whiff/stale projectiles cannot
	# grant a body-hit cancel, and controls/hurt/landing retain their authority.
	if not controls_enabled or not _FighterStates.is_attack_state(state_machine.current_state) or _hitstop>0 or move_runner==null or not move_runner.active:return false
	var attack_pressed: bool = bool(edges.attack) if edges.has("attack") else _read_attack_pressed()
	var special_pressed: bool = bool(edges.special) if edges.has("special") else _read_special_pressed()
	# Exclusive public inputs preserve heavy/charge/full-meter chord ownership.
	var grab_pressed: bool = bool(edges.grab) if edges.has("grab") else _read_grab_pressed()
	# A released Attack can still report just_pressed on the next sample, after
	# the down chord is gone. That edge is not this sample's direction.
	if attack_pressed and remote_controls == null and not _button_held("attack"):
		attack_pressed = false
	if int(attack_pressed) + int(special_pressed) + int(grab_pressed) != 1 or aura>=100 or (special_pressed and is_aura_input_held()):return false
	if grab_pressed and not is_on_floor(): return false
	var axis := float(edges.axis) if edges.has("axis") else _read_axis()
	var up := bool(edges.up) if edges.has("up") else _read_up()
	var down := bool(edges.down) if edges.has("down") else _read_down()
	var command := "grab" if grab_pressed else _resolve_special_command() if special_pressed else _resolve_attack_command_from(axis, up, down)
	var target: Dictionary={}
	if command=="attack_neutral" and is_on_floor():
		target=_DataLoader.find_move(move_manifest,"jab_2" if _jab_chain==1 else "jab_finisher" if _jab_chain==2 else "jab_1")
	else:
		target=_DataLoader.find_move_by_input(move_manifest,command,not is_on_floor())
	if target.is_empty() or not move_runner.can_cancel_to(str(target.get("move_id",""))):return false
	authored_cancel_history.append({"from":move_runner.current_move_id(),"to":str(target.move_id),"activation":move_runner.activation_id,"move_frame":move_runner.total_frame,"gameplay_frame":Engine.get_physics_frames(),"input_command":command,"confirmed_body_hit":move_runner.confirmed_body_hit})
	if authored_cancel_history.size()>64:authored_cancel_history.pop_front()
	_start_move_by_command(command)
	return true


func training_play_move(move_id: String, aura_amount: float = -1.0, facing_override: int = 0) -> Dictionary:
	if aura_amount >= 0.0:
		aura = aura_amount
	if facing_override != 0:
		facing = facing_override
	_start_move(move_id)
	return {
		"move_id": move_id,
		"active": _current_move.get("move_id", ""),
		"aura": aura,
		"facing": facing,
	}

func _resolve_attack_command() -> String:
	return _resolve_attack_command_from(_read_axis(), _read_up(), _read_down())

func _resolve_attack_command_from(axis: float, up: bool, down: bool) -> String:
	if not is_on_floor():
		if up: return "attack_air_up"
		if down: return "attack_air_down"
		# Facing-relative aerial: stick with facing = forward air; opposite = back air.
		# Matches docs/CONTROLS.md back aerial without inventing a new button.
		if absf(axis) > 0.3:
			var stick_forward := (axis > 0.0 and facing > 0) or (axis < 0.0 and facing < 0)
			return "attack_air_forward" if stick_forward else "attack_air_back"
		return "attack_air_neutral"
	if absf(axis) > 0.75 and is_on_floor():
		return "attack_dash"
	if up: return "attack_up"
	if down: return "attack_down"
	if absf(axis) > 0.3: return "attack_forward"
	# Grounded simultaneous Attack + Special resolves heavy before these tilt inputs.
	if _jab_chain == 0: return "attack_neutral"
	if _jab_chain == 1: return "attack_neutral"
	return "attack_neutral"

func _resolve_special_command() -> String:
	var up: bool = _read_up()
	var down: bool = _read_down()
	var axis: float = _read_axis()
	if up: return "special_up"
	if down: return "special_down"
	if absf(axis) > 0.3: return "special_forward"
	return "special_neutral"

func is_aura_input_held() -> bool:
	if remote_controls != null: return _button_held("special") and _button_held("shield")
	if not InputMap.has_action("p%d_special" % slot) or not InputMap.has_action("p%d_shield" % slot):
		return false # Cinematic/story actors can exist beyond the two human input channels.
	var tim = get_node_or_null("/root/TouchInputManager")
	if tim != null and tim.has_method("is_aura_charge_touch") and tim.is_aura_charge_touch(slot):
		return true
	return Input.is_action_pressed("p%d_special" % slot) and Input.is_action_pressed("p%d_shield" % slot)

func queue_attack_command(cmd: String) -> void:
	if combat_closed: return
	var rec = get_node_or_null("/root/RuntimeFlightRecorder")
	if rec and rec.has_method("record_action"):
		rec.record_action(fighter_id, cmd, "Fighter.queue_attack_command", {})
	_pending_attack_cmd = cmd

## GAME-RC-003 — short visible CPU wind-up flash before the queued attack commits.
func begin_cpu_telegraph(cmd: String, duration: float = 0.2) -> void:
	_cpu_telegraph_cmd = cmd
	_cpu_telegraph_remaining = maxf(_cpu_telegraph_remaining, duration)
	_ensure_telegraph_pulse()
	if _telegraph_pulse != null:
		_telegraph_pulse.visible = true
		var renderer = preload("res://scripts/visual/spectral_feedback_renderer.gd").obtain(self)
		if renderer != null and _spectral_telegraph_slot < 0:
			_spectral_renderer=renderer
			_spectral_telegraph_slot=renderer.emit_effect(fighter_id,12,global_position+Vector2(0,-24),Vector2(facing,0),84,-1.0,"",self)

func _ensure_telegraph_pulse() -> void:
	if _telegraph_pulse != null:
		return
	_telegraph_pulse = Node2D.new()
	_telegraph_pulse.name = "CpuTelegraphPulse"
	_telegraph_pulse.visible = false
	add_child(_telegraph_pulse)


func _tick_cpu_telegraph(delta: float) -> void:
	if _cpu_telegraph_remaining <= 0.0:
		if _telegraph_pulse != null:
			_telegraph_pulse.visible = false
		if is_instance_valid(_spectral_renderer) and _spectral_telegraph_slot>=0:
			_spectral_renderer.stop_slot(_spectral_telegraph_slot);_spectral_telegraph_slot=-1
		return
	_cpu_telegraph_remaining = maxf(0.0, _cpu_telegraph_remaining - delta)
	if _telegraph_pulse != null: _telegraph_pulse.visible=_cpu_telegraph_remaining>0.0
	if is_instance_valid(_spectral_renderer) and _spectral_telegraph_slot>=0:
		_spectral_renderer.update_slot(_spectral_telegraph_slot,global_position+Vector2(0,-24),Vector2(facing,0),84,clampf(1.0-_cpu_telegraph_remaining/.2,0,1))

func _start_move_by_command(cmd: String) -> void:
	var m: Dictionary = {}
	var airborne := (not is_on_floor()) or _force_airborne_test
	if cmd == "aura_burst":
		# Direct lookup — input_command routing can miss burst when airborne flag races.
		m = _DataLoader.find_move(move_manifest, "aura_burst")
	elif cmd == "attack_neutral" and not airborne:
		match _jab_chain:
			0: m = _DataLoader.find_move(move_manifest, "jab_1")
			1: m = _DataLoader.find_move(move_manifest, "jab_2")
			_: m = _DataLoader.find_move(move_manifest, "jab_finisher")
		if not m.is_empty():
			if _jab_chain < 2:
				_jab_chain += 1
			else:
				_jab_chain = 0
	else:
		m = _DataLoader.find_move_by_input(move_manifest, cmd, airborne)
	if m.is_empty():
		return
	_start_move_dict(m)

func _start_move_dict(m: Dictionary) -> void:
	# Recovery may permit a new public command before the old runner ends.
	# Retire that activation's melee shape before the next owner takes over.
	hitbox.monitoring = false
	var startup_event := "super_startup" if str(m.get("move_id", "")) == "aura_burst" else "whiff"
	if not bool(m.get("_party_ultimate",false)):
		preload("res://scripts/audio/v1_candidate_sfx.gd").play_event(fighter_id, startup_event, self)
	var base_move := m
	if party_overdrive.active():
		base_move = party_overdrive.overlay(m)
	elif not _current_form_id.is_empty() and not _forms_doc.is_empty():
		var form_entry: Dictionary = _FormDefinition.form_entry(_forms_doc, _current_form_id)
		base_move = _FormDefinition.apply_move_override(m, form_entry, str(m.get("move_id", "")))
	## Convergence Unbound only — min cooldowns / full supers / instant resources.
	## Never applied in Versus/Story/ranked (trial modifiers cleared on those entries).
	if str(GameState.mode) == "trials" and bool(GameState.trial_live_combat) and str(GameState.trial_mode_id) == "convergence_unbound":
		base_move = base_move.duplicate(true)
		var cd_mult: float = float(GameState.trial_cooldown_mult)
		if cd_mult > 0.0 and cd_mult < 1.0:
			base_move["recovery_frames"] = maxi(1, int(round(float(base_move.get("recovery_frames", 12)) * cd_mult)))
			base_move["startup_frames"] = maxi(1, int(round(float(base_move.get("startup_frames", 4)) * maxf(cd_mult, 0.35))))
		if bool(GameState.trial_full_supers) and str(base_move.get("move_id", "")) == "aura_burst":
			base_move["unbound_full_super"] = true
		if bool(GameState.trial_instant_resources):
			aura = 100.0
	if party_overdrive.active():
		_current_move = base_move.duplicate(true)
	else:
		_current_move = _AuraScaler.apply_to_move(base_move, aura)
		_current_move = _AuraIdentity.apply_to_scaled_move(
			_current_move, fighter_id, aura, str(data.get("combatTag", ""))
		)
	# Only literal form overlays opt into resolved-melee ownership. BASE and
	# projectile resolution retain their existing accepted behavior. The resolver
	# must not apply aura/identity a second time to these already resolved moves.
	if bool(_current_move.get("form_override_applied", false)):
		_current_move["_resolved_form_melee_scaling"] = true
	# Explicit per-battle experiment; never a saved setting or implicit BASE retune.
	if bool(get_meta("base_aura_single_pass_candidate", false)):
		_current_move["_resolved_melee_scaling"] = true
	# Canonical clip alias for routing E2E / presentation identity (move_id may differ).
	# Neutral special cast clip follows aura tier (tap/medium/full) — no new buttons.
	var mid0 := str(_current_move.get("move_id", m.get("move_id", "")))
	if mid0 == "neutral_special_projectile" or str(m.get("move_type", "")) == "projectile":
		var tier_clip := _MoveResolver.projectile_clip_for_aura(get_aura_level())
		_current_move["visual_move_id"] = tier_clip
		_current_move["projectile_tier"] = tier_clip
	elif mid0 == "aura_burst":
		_current_move["visual_move_id"] = _MoveResolver.canonical_clip_for_move_id("aura_burst")
	elif not mid0.is_empty() and not _current_move.has("visual_move_id"):
		var canon_clip := _MoveResolver.canonical_clip_for_move_id(mid0)
		if not canon_clip.is_empty():
			_current_move["visual_move_id"] = canon_clip
	var lock := _FacingContract.lock_attack_direction(
		_FacingContract.logical_facing_from_int(facing), _current_move
	)
	attack_direction = int(lock.get("attack_direction", facing))
	_attack_facing_locked = bool(lock.get("locked", true))
	if model_3d and model_3d.has_method("set_attack_facing_lock"):
		model_3d.set_attack_facing_lock(lock)
	_AuraSpecialRuntime.begin_move_armor(self, _current_move)
	record_move_use(str(_current_move.get("move_id", "")))
	if bool(_current_move.get("dash_cancel_enabled", false)):
		stamp_runtime_hook("dash_cancel")
	if int(_current_move.get("phase_cancel_frames", 0)) > 0:
		stamp_runtime_hook("phase_cancel")
	if _AuraIdentity.charge_rate_mult(fighter_id, str(data.get("combatTag", ""))) != 1.0:
		stamp_runtime_hook("charge_rate")
	var scaled_boxes: Array = _current_move.get("hitboxes", [])
	var base_boxes: Array = m.get("hitboxes", [])
	if not scaled_boxes.is_empty() and not base_boxes.is_empty():
		if int(scaled_boxes[0].get("width", 40)) > int(base_boxes[0].get("width", 40)):
			stamp_runtime_hook("hitbox_extend")
	move_runner.start_move(_current_move, self)
	var mid = str(m.get("move_id", ""))
	var mt = str(m.get("move_type", "melee"))
	_activate_pink_bloom_for_move(_current_move if not _current_move.is_empty() else m)
	if bool(m.get("_party_ultimate",false)):
		state_machine.enter("ultimate_startup")
	elif mid == "grab" or mt == "grab":
		state_machine.enter(_FighterStates.GRAB_STARTUP)
	elif mt == "throw" or mid.begins_with("throw_"):
		state_machine.enter(_FighterStates.THROW_STARTUP)
	elif mid == "aura_burst" or mt == "burst":
		aura = 0.0
		_set_aura_vfx(false)
		state_machine.enter(_FighterStates.AURA_BURST_STARTUP)
	elif mt == "projectile" or str(m.get("input_command", "")).begins_with("special"):
		state_machine.enter(_FighterStates.SPECIAL_STARTUP)
	else:
		state_machine.enter(_FighterStates.ATTACK_STARTUP)


func _activate_pink_bloom_for_move(move: Dictionary) -> void:
	## Wire Pink systems through ordinary combat controls / Training without stealing grab/burst IDs.
	if pink_bloom == null or fighter_id != "rosamere":
		return
	var mid := str(move.get("move_id", ""))
	var system_id := str(move.get("pink_system", ""))
	if system_id.is_empty():
		match mid:
			"bloom_seed":
				system_id = "BloomSeed"
			"petal_constellation":
				system_id = "PetalConstellation"
			"first_dawn":
				system_id = "FirstDawn"
			"gentle_reversal":
				system_id = "GentleReversal"
			"aura_charge":
				system_id = "OriginationScript"
			"aura_burst":
				system_id = _pink_super_or_permission_for_form()
			"grab":
				system_id = "QuietEmbrace"
			_:
				system_id = ""
	if system_id.is_empty():
		return
	var payload := {
		"move_id": mid,
		"form_id": _current_form_id,
		"training_display_name": str(move.get("training_display_name", mid)),
		"ordinary_combat_control": bool(move.get("ordinary_combat_control", true)),
	}
	var activated: Dictionary = pink_bloom.activate(system_id, slot, payload)
	if bool(activated.get("ok", false)):
		pink_bloom_history.append(activated.get("effect", {}))
		if pink_bloom_history.size() > 64:
			pink_bloom_history.pop_front()
		stamp_runtime_hook("pink_bloom:" + system_id)
		## Training practice feedback: expose last Pink activation on the actor.
		set_meta("rosamere_last_pink_activation", {
			"system_id": system_id,
			"move_id": mid,
			"event_id": str(activated.get("effect", {}).get("event_id", "")),
			"form_id": _current_form_id,
		})


func _pink_super_or_permission_for_form() -> String:
	## Ordinary aura_burst remains the control; form selects which authored super/system fires.
	match _current_form_id:
		"EVERLASTING_ORIGIN":
			return "mythic_everything_again"
		"FIRST_BLOOM":
			return "the_first_permission"
		_:
			return "FirstPermission"


func get_pink_bloom_snapshot() -> Dictionary:
	if pink_bloom == null:
		return {}
	return pink_bloom.capture()

func _start_dodge() -> void:
	if _dodge_cooldown > 0.0:
		return
	var axis_x: float = _read_axis()
	var axis_y: float = 0.0
	if _read_up():
		axis_y = -1.0
	elif _read_down():
		axis_y = 1.0
	var dir_x: float = axis_x if absf(axis_x) > 0.25 else float(facing)
	if not is_on_floor():
		if _air_dodge_used:
			return
		_air_dodge_used = true
		_dodge_cooldown = 0.35
		state_machine.dodge_recovery = _CombatMath.AIR_DODGE_RECOVERY
		state_machine.dodge_invuln = _CombatMath.AIR_DODGE_INVULN
		state_machine.enter(_FighterStates.AIR_DODGE)
		velocity.x = dir_x * get_dash_speed() * 0.95
		velocity.y = axis_y * get_dash_speed() * (0.75 if axis_y < 0.0 else 0.45)
		invincible = _CombatMath.AIR_DODGE_INVULN > 0.0
		return
	_dodge_cooldown = 0.28
	state_machine.dodge_recovery = _CombatMath.GROUND_DODGE_RECOVERY
	state_machine.dodge_invuln = _CombatMath.GROUND_DODGE_INVULN
	state_machine.enter(_FighterStates.DODGE_START)
	state_machine.enter(_FighterStates.DODGE_ACTIVE)
	invincible = _CombatMath.GROUND_DODGE_INVULN > 0.0
	facing = 1 if dir_x >= 0.0 else -1
	velocity.x = dir_x * get_dash_speed() * 1.15
	velocity.y = 0.0
	state_machine.enter(_FighterStates.DODGE_RECOVERY)

func complete_jump_squat() -> void:
	var short_hop := _jump_short_hop or not _read_jump_held()
	var strength := get_jump_strength()
	velocity.y = -_CombatMath.short_hop_velocity(strength) if short_hop else -strength
	_jump_short_hop = false
	state_machine.enter(_FighterStates.JUMP)

func apply_hitstun_di(_delta: float) -> void:
	var sx := _read_axis()
	var sy := 0.0
	if _read_up():
		sy = -1.0
	elif _read_down():
		sy = 1.0
	velocity = _CombatMath.apply_di(velocity, sx, sy, _di_strength)

func begin_landing(from_aerial: bool, from_fast_fall: bool = false) -> void:
	var override := -1.0
	if _current_move.has("landing_lag"):
		override = float(_current_move.get("landing_lag"))
	elif _pending_landing_from_attack:
		override = _CombatMath.LANDING_LAG_AERIAL
	state_machine.landing_lag = _CombatMath.landing_lag_seconds(from_aerial, from_fast_fall, override)
	_pending_landing_from_attack = false
	state_machine.enter(_FighterStates.LAND)

func _track_landing() -> void:
	if party_overdrive.owns_motion():
		_was_airborne=not is_on_floor()
		return
	var airborne := not is_on_floor()
	if _was_airborne and not airborne:
		var from_attack := _FighterStates.is_attack_state(state_machine.previous_state) or _pending_landing_from_attack
		var from_hurt: bool = state_machine.current_state in [_FighterStates.LAUNCHED, _FighterStates.TUMBLE, _FighterStates.HITSTUN, _FighterStates.FALL, _FighterStates.FAST_FALL, _FighterStates.AIR_DODGE]
		if from_hurt or from_attack or state_machine.current_state in [_FighterStates.FALL, _FighterStates.FAST_FALL, _FighterStates.JUMP, _FighterStates.DOUBLE_JUMP]:
			begin_landing(true, _fast_falling)
	_was_airborne = airborne

func _check_ledge_grab() -> void:
	if party_overdrive.owns_motion():return
	if _ledge_regrab_cooldown > 0.0: return
	if not ledges_enabled:
		return
	if is_on_floor() or invincible:
		return
	if state_machine.current_state in [
		_FighterStates.LEDGE_HANG, _FighterStates.LEDGE_GETUP,
		_FighterStates.KO, _FighterStates.RESPAWN,
	]:
		return
	# Rising fighters do not magnet onto ledges.
	var rising_too_fast := velocity.y < -_CombatSpace.LEDGE_SNAP_MAX_SPEED_UP
	var candidates: Array = [
		{"side": -1, "anchor": _ledge_anchor_l},
		{"side": 1, "anchor": _ledge_anchor_r},
	]
	for c in candidates:
		var side: int = int(c.side)
		var anchor: Vector2 = c.anchor
		if not _CombatSpace.in_ledge_grab_window(global_position, anchor, rising_too_fast):
			continue
		if _ledge_occupied(side):
			continue
		# Prefer grabs when moving toward stage or nearly still horizontally.
		var toward_stage := signf(platform_center_x - global_position.x)
		if absf(velocity.x) > 80.0 and signf(velocity.x) == -toward_stage:
			continue
		# Ledge acquisition interrupts the old airborne move. Its later active
		# tick must not overwrite LEDGE_HANG/GETUP and strand ledge invincibility.
		if move_runner.active: move_runner.cancel()
		hitbox.monitoring = false
		_ledge_side = side
		global_position = _CombatSpace.ledge_hang_position(anchor.x, platform_surface_y, side)
		velocity = Vector2.ZERO
		facing = -_ledge_side
		state_machine.enter(_FighterStates.LEDGE_HANG)
		return


func _ledge_occupied(side: int) -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	for node in tree.get_nodes_in_group("fighters"):
		if node == self or node == null or not is_instance_valid(node):
			continue
		if not ("state_machine" in node) or node.state_machine == null:
			continue
		if str(node.state_machine.current_state) != _FighterStates.LEDGE_HANG:
			continue
		if node.has_method("get_ledge_side"):
			if int(node.get_ledge_side()) == side:
				return true
		elif int(node.get("_ledge_side")) == side:
			return true
	return false


func tick_ledge_hang(_delta: float) -> void:
	velocity = Vector2.ZERO
	global_position = _CombatSpace.ledge_hang_position(
		_ledge_anchor_l.x if _ledge_side < 0 else _ledge_anchor_r.x,
		platform_surface_y,
		_ledge_side
	)
	if _read_jump_pressed() or _read_up():
		_ledge_regrab_cooldown = 0.4
		velocity.y = -get_jump_strength() * 0.85
		velocity.x = float(-_ledge_side) * get_air_speed() * 0.35
		invincible = false
		state_machine.enter(_FighterStates.JUMP)
		return
	if _read_attack_pressed() or _read_dodge_pressed() or (_ledge_side < 0 and _read_axis() > 0.4) or (_ledge_side > 0 and _read_axis() < -0.4):
		# Getup starts inside the existing42px snap window. Use the same regrab
		# lock as a ledge drop so its first falling tick can land on the stage
		# instead of immediately undoing the completed getup.
		_ledge_regrab_cooldown = 0.4
		global_position.x += float(-_ledge_side) * 28.0
		global_position.y = platform_surface_y - 8.0
		state_machine.enter(_FighterStates.LEDGE_GETUP)
		return
	if _read_down() or state_machine.state_time > 2.5:
		_ledge_regrab_cooldown = 0.4
		invincible = false
		global_position.y += 6.0
		state_machine.enter(_FighterStates.FALL)


func configure_stage_geometry(main: Dictionary, anchors: Array = [], enable_ledges: bool = true) -> void:
	platform_center_x = float(main.get("x", 0))
	platform_half_width = float(main.get("width", 800)) / 2.0
	platform_surface_y = float(main.get("y", 280))
	ledges_enabled = enable_ledges
	_ledge_anchor_l = Vector2(platform_center_x - platform_half_width, platform_surface_y)
	_ledge_anchor_r = Vector2(platform_center_x + platform_half_width, platform_surface_y)
	for a in anchors:
		if not (a is Dictionary):
			continue
		var ax := float(a.get("x", 0))
		var ay := float(a.get("y", platform_surface_y))
		var aid := str(a.get("id", ""))
		if aid == "left" or ax < platform_center_x:
			_ledge_anchor_l = Vector2(ax, ay)
		else:
			_ledge_anchor_r = Vector2(ax, ay)


func get_ledge_side() -> int:
	return _ledge_side


func is_offstage() -> bool:
	if is_on_floor():
		return false
	return absf(global_position.x - platform_center_x) > platform_half_width + 8.0


func nearest_ledge_anchor() -> Vector2:
	var dl := absf(global_position.x - _ledge_anchor_l.x)
	var dr := absf(global_position.x - _ledge_anchor_r.x)
	return _ledge_anchor_l if dl <= dr else _ledge_anchor_r


func stage_center_x() -> float:
	return platform_center_x

func _on_move_active(move: Dictionary) -> void:
	if combat_closed: return
	if party_overdrive.on_active(move):return
	var mid = str(move.get("move_id", ""))
	var mt = str(move.get("move_type", "melee"))
	if _CosmicKit.on_active(self, move): return
	if move_runner.frame_in_phase == 1 and mt not in ["projectile","grab","throw"] and not move.has("projectile"):
		var renderer = preload("res://scripts/visual/spectral_feedback_renderer.gd").obtain(self)
		if renderer != null: renderer.emit_effect(fighter_id,6,hitbox.global_position,Vector2(facing,0),58,.13)
	# Release and contact are separate: a legitimate missed burst still sounds.
	if move_runner.frame_in_phase == 1 and (mid == "aura_burst" or mt == "burst"):
		if _elemental_audio != null: _elemental_audio.play("signature_release")
		var release_renderer = preload("res://scripts/visual/spectral_feedback_renderer.gd").obtain(self)
		if release_renderer != null: release_renderer.emit_effect(fighter_id,9,global_position+Vector2(0,-24),Vector2(facing,0),160,.24)
	if mid == "grab" or mt == "grab":
		# A successful acquisition consumes this activation, not just this frame.
		if grabbed_by != null or _grab_acquisition_activation == move_runner.activation_id:return
		state_machine.enter(_FighterStates.GRAB_ACTIVE)
		_try_grab_connect()
		return
	if mt == "throw" or mid.begins_with("throw_"):
		state_machine.enter(_FighterStates.THROW_RELEASE)
		# execute_throw owns the grabbed-target release. A throw has no melee
		# overlap owner and must never reactivate the previous grab shape.
		hitbox.monitoring = false
		return
	if mt == "projectile" or move.has("projectile"):
		if move_runner.frame_in_phase == 1:
			projectile_spawner.spawn_from_move(_current_move, get_effective_combat_aura())
		state_machine.enter(_FighterStates.SPECIAL_ACTIVE)
		return
	var sm: Dictionary = move.get("self_movement", {})
	if move_runner.frame_in_phase == 1 and sm is Dictionary and (sm.get("x", 0) != 0 or sm.get("y", 0) != 0):
		velocity += Vector2(float(sm.get("x", 0)) * facing, float(sm.get("y", 0)))
	hitbox.monitoring = true
	_update_hitbox_from_move(move)
	var contact_generation: int = move_runner.contact_generation
	var contact_activation: int = move_runner.activation_id
	var contact_move: String = move_runner.current_move_id()
	var contact_frame: int = move_runner.total_frame
	var contact_engine_frame: int = Engine.get_physics_frames()
	_poll_hitbox_overlaps()
	call_deferred("_poll_owned_hitbox_overlaps", contact_generation,
		contact_activation, contact_move, contact_frame, contact_engine_frame)
	if mt == "burst" or mid == "aura_burst":
		state_machine.enter(_FighterStates.AURA_BURST_ACTIVE)
	elif str(move.get("input_command", "")).begins_with("special") or mt in ["field", "trap", "movement"]:
		state_machine.enter(_FighterStates.SPECIAL_ACTIVE)
	else:
		state_machine.enter(_FighterStates.ATTACK_ACTIVE)


func _poll_owned_hitbox_overlaps(generation: int, activation: int, move_id: String, move_frame: int, engine_frame: int) -> bool:
	# The deferred request owns only its exact live activation/frame. In
	# particular a component restore may reuse activation/frame IDs, but must
	# never resurrect a queued callback from the discarded timeline.
	if combat_closed or move_runner == null or not move_runner.is_active_phase(): return false
	if generation != move_runner.contact_generation or activation != move_runner.activation_id or move_id != move_runner.current_move_id(): return false
	if move_frame != move_runner.total_frame or engine_frame != Engine.get_physics_frames(): return false
	if hitbox == null or not hitbox.monitoring: return false
	_poll_hitbox_overlaps()
	return true


func _poll_hitbox_overlaps() -> void:
	## Active-frame overlap poll: Area2D.area_entered can miss if the hurtbox
	## was already overlapping when monitoring flipped on.
	if combat_closed or hitbox == null or not hitbox.monitoring:
		return
	if move_runner == null or not move_runner.is_active_phase():
		return
	var move: Dictionary = _current_move
	if move.is_empty():
		move = _DataLoader.find_move(move_manifest, move_runner.current_move_id())
	if move.is_empty() or move.has("projectile") or str(move.get("move_type", "")) in ["projectile", "grab", "throw"] or str(move.get("move_id", "")) == "grab" or str(move.get("move_id", "")).begins_with("throw_"):
		return
	for area in hitbox.get_overlapping_areas():
		if area == null or area == hurtbox:
			continue
		if str(area.name) != "Hurtbox":
			continue
		var defender: Node = area.get_parent()
		if defender == null or defender == self:
			continue
		if not defender.has_method("receive_hit"):
			continue
		hit_resolver.resolve(self, defender, move, damage_percent)


func _try_grab_connect() -> void:
	if grabbed_by != null or _transform_match_closed or bool(get_meta("story_released",false)):return
	if is_instance_valid(grabbed_target):return
	var opp = _find_opponent()
	if not is_instance_valid(opp) or not opp.has_method("configure"):
		state_machine.enter(_FighterStates.GRAB_WHIFF)
		_emit_grab_whiff("no_target")
		return
	if opp.invincible or opp.grabbed_by != null or bool(opp.get_meta("story_cosmic_contract", false)):
		state_machine.enter(_FighterStates.GRAB_WHIFF)
		_emit_grab_whiff("invuln")
		return
	var dist = absf(opp.global_position.x - global_position.x)
	if dist > _CombatMath.GRAB_RANGE_PX:
		state_machine.enter(_FighterStates.GRAB_WHIFF)
		_emit_grab_whiff("range")
		return
	if not _grab_overlaps_target_height(opp):
		state_machine.enter(_FighterStates.GRAB_WHIFF)
		_emit_grab_whiff("height")
		return
	# Acquiring a holder releases its previous victim first; a pair cannot cycle.
	opp._release_grab_links("grabbed")
	grabbed_target = opp
	opp.grabbed_by = self
	opp.grab_mash = 0.0
	grab_mash = 0.0
	_grab_throw_latch = false
	_throw_direction = ""
	_grab_acquisition_activation = move_runner.activation_id
	_input_edge_held["attack"] = false
	# Preserve the acquisition press until a real release. Clearing its edge here
	# would reacquire automatically after the timed throw while Grab stays held.
	state_machine.enter(_FighterStates.GRAB_HOLD)
	opp.state_machine.enter(_FighterStates.GRAB_HOLD)
	# Enter hold before cancellation so normal/ultimate move-ended callbacks
	# cannot return the victim to idle or later emit its old hitbox/projectile.
	opp.move_runner.cancel()
	opp.hitbox.monitoring = false
	# Retire the grab startup runner once hold owns the pair. Hold timing and
	# throws stay on tick_grab_hold / execute_throw, not the old grab move.
	_cancel_grab_runner()
	hitbox.monitoring = false
	grab_event.emit({"result": "success", "target": opp.fighter_id})


func _grab_overlaps_target_height(target: Node) -> bool:
	# Preserve the established horizontal grab range. Vertical reach comes from
	# the resolved authored grab box and the live target hurt shape, not an
	# unlimited column that can pull a recovering airborne fighter to the hand.
	var boxes: Array = _current_move.get("hitboxes", [])
	var hurt_shape := target.get_node_or_null("Hurtbox/HurtShape") as CollisionShape2D
	if boxes.is_empty() or hurt_shape == null or hurt_shape.shape == null: return false
	return _CombatSpace.grab_height_overlaps(global_transform, boxes, hurt_shape.global_transform, hurt_shape.shape.get_rect())

func execute_throw() -> void:
	if not is_instance_valid(grabbed_target) or grabbed_target.grabbed_by != self or _transform_match_closed:
		_release_grab_links("invalid_release")
		return
	var target = grabbed_target
	grabbed_target = null
	target.grabbed_by = null
	var direction: String = _ThrowResolver.read_throw_direction(self)
	_throw_direction = direction
	state_machine.enter(_FighterStates.THROW_STARTUP)
	var throw_move: Dictionary = _ThrowResolver.resolve_throw(self, target, move_manifest, direction)
	_ThrowResolver.apply_victim_offset(self, target, throw_move)
	if party_overdrive.active():throw_move=party_overdrive.overlay(throw_move)
	_start_move_dict(throw_move)
	# THROW_STARTUP was entered while _current_move still described the grab.
	# Re-entering the same state emits no callback. Show the resolved release
	# pose now, before frame-zero contact/hitstop, not at the end-of-frame update.
	_play_current_animation(state_machine.current_state)
	hitbox.monitoring = false
	target.state_machine.enter(_FighterStates.HITSTUN)
	var contact: Dictionary=hit_resolver.resolve(self, target, throw_move, damage_percent)
	grab_event.emit({"result":"throw" if not contact.is_empty() else "released","reason":"throw_release","target":target.fighter_id,"target_instance":target.get_instance_id(),"direction":direction,"contact":contact})

func _emit_grab_whiff(reason: String) -> void:
	if move_runner==null or _grab_whiff_activation==move_runner.activation_id:return
	_grab_whiff_activation=move_runner.activation_id
	var playback: Dictionary = preload("res://scripts/audio/v1_candidate_sfx.gd").play_event(fighter_id, "whiff", self)
	grab_event.emit({"result":"whiff","reason":reason,"playback":playback})

func _update_hitbox_from_move(move: Dictionary) -> void:
	var boxes: Array = move.get("hitboxes", [])
	if boxes.is_empty():
		return
	var hb: Dictionary = boxes[0]
	var w: float = float(hb.get("width", 40))
	var h: float = float(hb.get("height", 32))
	hitbox.position = Vector2(float(hb.get("offset_x", 36)) * float(facing), float(hb.get("offset_y", -8)))
	var cs := hitbox.get_node_or_null("HitShape") as CollisionShape2D
	if cs:
		cs.position = Vector2.ZERO
		var rect := cs.shape as RectangleShape2D
		if rect == null:
			rect = RectangleShape2D.new()
			cs.shape = rect
		rect.size = Vector2(w, h)
	if hitbox_debug:
		hitbox_debug.size = Vector2(w, h)
		hitbox_debug.position = hitbox.position - hitbox_debug.size / 2.0

func set_armor_frames(seconds: float) -> void:
	armor_frames_remaining = maxf(armor_frames_remaining, seconds)


func enable_dash_cancel(seconds: float) -> void:
	dash_cancel_remaining = maxf(dash_cancel_remaining, seconds)
	stamp_runtime_hook("dash_cancel")


func enable_phase_cancel(seconds: float) -> void:
	phase_cancel_remaining = maxf(phase_cancel_remaining, seconds)
	# Brief phase invuln on Vesper cancel window.
	invincible = true
	stamp_runtime_hook("phase_cancel")
	stamp_runtime_hook("phase_invuln")
	_gameplay_timeout(minf(seconds, 0.12), _on_gameplay_deadline.bind("phase_cancel"), "phase_cancel")


func tick_aura_charge(delta: float) -> void:
	var charge_mult: float = _AuraIdentity.charge_rate_mult(fighter_id, str(data.get("combatTag", "")))
	var before := aura
	aura = _AuraScaler.apply_charge_tick(aura, delta, true, charge_mult)
	stamp_runtime_hook("charge_rate")
	if aura > before:
		_set_aura_vfx(true)


func _tick_idle_aura_decay(delta: float) -> void:
	if is_aura_input_held():
		return
	if state_machine != null and str(state_machine.current_state).begins_with("aura_burst"):
		return
	if aura <= 0.0:
		return
	aura = _AuraScaler.apply_charge_tick(aura, delta, false, 1.0)


func _tick_shield_regen(delta: float) -> void:
	if shielding or state_machine == null:
		return
	if state_machine.current_state in [_FighterStates.SHIELD_HOLD, _FighterStates.SHIELD_START, _FighterStates.SHIELD_BREAK, _FighterStates.SHIELD_STUN]:
		return
	var mx: float = float(data.get("shieldProfile", {}).get("maxHealth", 100))
	if shield_health >= mx:
		return
	shield_health = minf(mx, shield_health + _CombatMath.SHIELD_REGEN_PER_SECOND * delta)


func tick_grab_hold(_delta: float) -> void:
	if grabbed_by != null:return # Held victim is not a grab owner and cannot return itself to neutral.
	if not is_instance_valid(grabbed_target) or _transform_match_closed:
		_release_grab_links("hold_closed")
		state_machine.enter(_FighterStates.IDLE)
		return
	_throw_direction = _ThrowResolver.read_throw_direction(self)
	var attack_now := _button_held("attack")
	if not attack_now:
		_input_edge_held["attack"] = false
		_grab_throw_latch = false
	elif attack_now and not _grab_throw_latch:
		_grab_throw_latch = true
		_input_edge_held["attack"] = true
		execute_throw()
		return
	if grabbed_target.has_method("tick_grab_mash"):
		grabbed_target.tick_grab_mash(_delta)
	if float(grabbed_target.grab_mash) >= _CombatMath.GRAB_MASH_ESCAPE:
		grabbed_target._break_grab_mash()
		return
	if state_machine.state_time > 2.0:
		execute_throw()


func tick_grab_mash(_delta: float) -> void:
	if grabbed_by == null:
		return
	if _read_attack_pressed() or _read_jump_pressed() or _read_grab_pressed():
		grab_mash = minf(_CombatMath.GRAB_MASH_ESCAPE, grab_mash + _CombatMath.GRAB_MASH_PER_PRESS)


func _break_grab_mash() -> void:
	if not is_instance_valid(grabbed_by):return
	_release_grab_links("mash_escape")
	velocity.x = -float(facing) * 180.0
	# Acting observes the real victim escape after ownership cleanup. It never
	# adds a state, control lock, timer or damage owner.
	if model_3d != null:
		var controller = model_3d.get_animation_controller()
		if controller != null and controller.has_method("begin_grab_escape"):controller.begin_grab_escape()


func _release_grab_links(reason: String) -> void:
	# Existing pair ownership, torn down once and reciprocally. No hit, damage,
	# invulnerability or throw-release may be synthesized by interruption.
	var victim = grabbed_target
	var owner = grabbed_by
	grabbed_target = null
	grabbed_by = null
	grab_mash = 0.0
	_grab_throw_latch = false
	if is_instance_valid(victim) and victim.grabbed_by == self:
		victim.grabbed_by = null
		victim.grab_mash = 0.0
		if victim.is_inside_tree() and victim.model_3d.is_inside_tree() and victim.state_machine.current_state == _FighterStates.GRAB_HOLD:
			victim.state_machine.enter(_FighterStates.IDLE if victim.is_on_floor() else _FighterStates.FALL)
		grab_event.emit({"result":"mash_escape" if reason=="mash_escape" else "released","reason":reason,"target":victim.fighter_id})
	if is_instance_valid(owner) and owner.grabbed_target == self:
		owner.grabbed_target = null
		owner._grab_throw_latch = false
		owner._cancel_grab_runner()
		if owner.hitbox != null:owner.hitbox.monitoring=false
		if owner.is_inside_tree() and owner.model_3d.is_inside_tree() and owner.state_machine.current_state == _FighterStates.GRAB_HOLD:owner.state_machine.enter(_FighterStates.GRAB_WHIFF)
		owner.grab_event.emit({"result":"mash_escape" if reason=="mash_escape" else "released","reason":reason,"target":fighter_id})
	if is_instance_valid(victim) or is_instance_valid(owner):
		_cancel_grab_runner()
		if hitbox != null:hitbox.monitoring=false
		if reason!="scene_exit" and is_inside_tree() and state_machine != null and state_machine.current_state==_FighterStates.GRAB_HOLD:
			state_machine.enter(_FighterStates.IDLE if is_on_floor() else _FighterStates.FALL)


func _cancel_grab_runner() -> void:
	if move_runner == null or move_runner.current_move_id()!="grab":return
	_releasing_grab=true
	move_runner.cancel()
	_releasing_grab=false


func _exit_tree() -> void:
	combat_closed = true
	_network_deadlines.clear()
	clear_training_dummy_inputs()
	if cpu != null and (is_cpu or dummy_mode == "cpu"): cpu.clear_simulated_inputs()
	if _guard_presentation!=null:_guard_presentation.clear("actor_exit")
	if is_instance_valid(_form_audio_8c):_form_audio_8c.clear()
	_release_grab_links("scene_exit")


func try_tech() -> bool:
	if not is_on_floor():
		return false
	if not _read_dodge_pressed() and not _read_shield():
		return false
	invincible = true
	velocity = Vector2.ZERO
	state_machine.landing_lag = 0.04
	state_machine.enter(_FighterStates.LAND)
	_gameplay_timeout(_CombatMath.TECH_WINDOW_SEC, _on_gameplay_deadline.bind("tech"), "tech")
	stamp_runtime_hook("tech")
	return true


func record_move_use(move_id: String) -> int:
	_recent_move_ids.append(move_id)
	if _recent_move_ids.size() > 8:
		_recent_move_ids.pop_front()
	var repeats := 0
	for mid in _recent_move_ids:
		if str(mid) == move_id:
			repeats += 1
	return maxi(0, repeats - 1)


func stale_repeat_count(move_id: String) -> int:
	var repeats := 0
	for mid in _recent_move_ids:
		if str(mid) == move_id:
			repeats += 1
	return maxi(0, repeats - 1)


func stamp_runtime_hook(hook: String) -> void:
	_runtime_hooks_seen[hook] = true


func runtime_hooks_seen() -> Array:
	return _runtime_hooks_seen.keys()


func _try_identity_cancel(edges: Dictionary = {}) -> bool:
	if not _FighterStates.is_attack_state(state_machine.current_state):
		return false
	var phase_dodge := false
	var phase_special := false
	if phase_cancel_remaining > 0.0:
		phase_dodge = bool(edges.dodge) if edges.has("dodge") else _read_dodge_pressed()
		phase_special = bool(edges.special) if edges.has("special") else _read_special_pressed()
	if phase_cancel_remaining > 0.0 and (phase_dodge or phase_special):
		move_runner.cancel()
		hitbox.monitoring = false
		phase_cancel_remaining = 0.0
		stamp_runtime_hook("phase_cancel")
		if phase_dodge:
			_start_dodge()
		else:
			state_machine.enter(_FighterStates.IDLE)
			_start_move_by_command(_resolve_special_command())
		return true
	if dash_cancel_remaining > 0.0 and absf(_read_axis()) > 0.75 and is_on_floor():
		# Juno's explicit finisher -> dash_attack must retain its fresh Attack.
		# Axis-only, defended/expired and wrong-input routes keep the existing
		# identity dash behavior; this grants no new authored window or hitstun.
		if _try_authored_attack_cancel(edges):
			dash_cancel_remaining = 0.0
			stamp_runtime_hook("dash_cancel")
			velocity.x = _read_axis() * get_dash_speed()
			return true
		move_runner.cancel()
		hitbox.monitoring = false
		dash_cancel_remaining = 0.0
		stamp_runtime_hook("dash_cancel")
		state_machine.enter(_FighterStates.DASH)
		velocity.x = _read_axis() * get_dash_speed()
		return true
	return false


func receive_hit(attacker: Node, info: Dictionary) -> void:
	if combat_closed or invincible or grabbed_by != null:
		return
	if str(info.get("move_id", "")) == "grab":
		return
	## Trials shared combat: knockback mult only here.
	## damage_ratio is applied once in HitResolver.resolve — never re-multiply.
	if str(GameState.mode) == "trials" and bool(GameState.trial_live_combat):
		var _tr_kb := float(GameState.trial_knockback_mult)
		if not is_equal_approx(_tr_kb, 1.0) and info.has("launch") and typeof(info["launch"]) == TYPE_VECTOR2:
			info["launch"] = info["launch"] * _tr_kb
		## Resonance: player-owned hits on the authored dummy feed damage→bat→distance.
		if str(GameState.trial_mode_id) == "resonance_trial" and slot == 2:
			var Bridge = load("res://scripts/trials/shared_combat_bridge.gd")
			if Bridge != null:
				var dmg_live: float = float(info.get("resolved_damage", info.get("damage", 0.0)))
				Bridge.notify_live_hit(dmg_live, int(sign(float(info.get("launch", Vector2(1, 0)).x))))
	_last_hit_result = info.duplicate(true)
	_last_knockback = info.get("launch", Vector2.ZERO)
	_last_shield_damage = float(info.get("shield_damage", 0.0))
	_last_element_effect = str(info.get("element", info.get("element_effect", "")))
	if info.get("armor_block", false):
		stamp_runtime_hook("passive_armor")
		hit_landed.emit(info)
		return
	if state_machine.current_state == _FighterStates.SHIELD_HOLD or state_machine.current_state == _FighterStates.SHIELD_HIT or shielding:
		var sdmg: float = float(info.get("shield_damage", info.get("damage", 0.0) * 0.8))
		var contact: Dictionary = _CombatOutcome.shield_contact(shield_health, sdmg, false, int(info.get("shield_stun_frames", 0)))
		shield_health = float(contact.get("shield_health", shield_health))
		info["blocked"] = contact.get("state") != "parry"
		info["perfect_guard"] = contact.get("parry_result") == "success"
		info["parry_result"] = contact.get("parry_result", "fail")
		info["shield_event"] = contact.get("event", "shield_hit")
		info["damage_applied"] = 0.0
		info["stocks_delta"] = 0
		info["aura_bible"] = _CombatOutcome.bible_for(fighter_id)
		_hitstop = _CombatMath.frames_to_seconds(int(info.get("hitstop_frames", 3)))
		if attacker != null and "_hitstop" in attacker:
			attacker._hitstop = _hitstop * 0.5
		if str(contact.get("state")) == "shield_break":
			shielding = false
			state_machine.enter(_FighterStates.SHIELD_BREAK)
			shield_health = 0.0
		elif str(contact.get("state")) == "parry":
			state_machine.enter(_FighterStates.SHIELD_HOLD)
		else:
			_shield_stun_limit = _CombatOutcome.stun_seconds(int(contact.get("shield_stun_frames", 0)), _CombatOutcome.SHIELD_STUN_FALLBACK_SECONDS)
			state_machine.enter(_FighterStates.SHIELD_HIT)
		hit_landed.emit(info)
		if has_signal("shield_event"):
			shield_event.emit(contact)
		return
	# Confirmed body impact interrupts the prior move; its later callbacks must not
	# overwrite hurt/hitstun or activate another hitbox during victim recovery.
	_release_grab_links("body_hit")
	party_overdrive.interrupt()
	if _transform_pipeline != null: _transform_pipeline.cancel("body_hit")
	if move_runner != null: move_runner.cancel()
	hitbox.monitoring = false
	var dmg: float = float(info.get("resolved_damage", info.get("damage", 0.0)))
	var gate := str(info.get("damage_zero_reason", ""))
	if gate == "":
		gate = "hit"
	var outcome: Dictionary = _CombatOutcome.confirmed_body_damage(damage_percent, dmg, gate)
	if state_machine.current_state == _FighterStates.AURA_CHARGE:
		aura = maxf(0.0, aura - _CombatMath.AURA_HIT_INTERRUPT_LOSS)
		_set_aura_vfx(false)
	damage_percent = float(outcome.get("meter_after", damage_percent))
	info["damage"] = float(outcome.get("damage_applied", dmg))
	info["damage_applied"] = float(outcome.get("damage_applied", 0.0))
	info["defender_damage_after"] = damage_percent
	info["meter_changed"] = bool(outcome.get("meter_changed", false))
	info["stocks_delta"] = 0
	info["shield_event"] = str(outcome.get("event", "hit_damage_applied"))
	dmg = float(info["damage_applied"])
	damaged.emit(dmg, damage_percent)
	var launch: Vector2 = info.get("launch", Vector2.ZERO)
	# Initial DI snapshot at hit confirm.
	var sx := _read_axis()
	var sy := -1.0 if _read_up() else (1.0 if _read_down() else 0.0)
	var motion := _BodyHitMotion.resolve(launch, dmg, sx, sy, int(info.get("hitstop_frames", 3)))
	_di_strength = motion.di_strength
	launch = motion.velocity
	velocity = launch
	_last_knockback = launch
	hitstun_remaining = motion.hitstun
	_hitstop = motion.hitstop
	if attacker != null and attacker.has_method("configure"):
		attacker._hitstop = _hitstop * 0.5
		attacker.combo_count += 1
		if "aura" in attacker and "fighter_id" in attacker:
			var gain: float = _AuraIdentity.on_hit_aura_gain(
				str(attacker.fighter_id),
				str(attacker.data.get("combatTag", "")) if "data" in attacker else ""
			)
			attacker.aura = minf(100.0, float(attacker.aura) + gain)
	# Presentation-only: readable hurt pose family before launch clip. CombatMath velocity already applied.
	_last_hurt_reaction = _HitReaction.resolve(fighter_id, launch, info)
	_last_hurt_reaction["move_id"] = str(info.get("move_id", ""))
	if model_3d and model_3d.has_method("apply_hurt_reaction"):
		model_3d.apply_hurt_reaction(_last_hurt_reaction)
	state_machine.enter(motion.state)
	hit_landed.emit(info)
	# Hit telemetry is recorded by HitResolver.resolve (single source of truth).

func reset_fighter() -> void:
	_network_deadlines.clear()
	if use_training_physics_clock:
		# A practice reset owns a new respawn. Earlier respawn/tech/phase
		# deadlines must not expire its immunity or overwrite its later state.
		_training_timeouts.clear()
	if is_instance_valid(_form_audio_8c):_form_audio_8c.clear()
	shield_break_8c.reset("respawn")
	if _guard_presentation != null:_guard_presentation.clear("respawn")
	_release_grab_links("respawn")
	if _grab_presentation!=null:_grab_presentation.clear("respawn")
	party_overdrive.reset("respawn")
	perfect_guard.reset()
	reset_legacy_transformation("respawn")
	var trail = get_node_or_null("LaunchTrail")
	if trail != null: trail.clear()
	damage_percent = 0.0
	aura = 0.0
	combo_count = 0
	grabbed_target = null
	grabbed_by = null
	shield_health = float(data.get("shieldProfile", {}).get("maxHealth", 100))
	velocity = Vector2.ZERO
	global_position = spawn_point
	invincible = true
	state_machine.enter(_FighterStates.RESPAWN)
	ensure_visible_presentation()
	_gameplay_timeout(1.2, _on_gameplay_deadline.bind("respawn"), "respawn")


func _gameplay_timeout(seconds: float, callback: Callable, kind: String = "") -> void:
	if use_training_physics_clock:
		_training_timeouts.append({"remaining": seconds, "callback": callback})
	elif use_network_physics_clock:
		assert(kind in ["phase_cancel", "tech", "respawn"])
		_network_deadline_id += 1
		_network_deadlines.append({"id":_network_deadline_id, "kind":kind, "due":_network_clock + maxi(1, int(ceil(seconds * 60.0 - 0.000001)))})
	else:
		# Preserve existing match behavior outside training/tutorial scenes.
		get_tree().create_timer(seconds).timeout.connect(callback, CONNECT_ONE_SHOT)

func _on_gameplay_deadline(kind: String) -> void:
	match kind:
		"phase_cancel":
			if phase_cancel_remaining <= 0.0: invincible = false
		"tech": invincible = false
		"respawn":
			if combat_closed: return
			invincible = false
			state_machine.enter(_FighterStates.IDLE)
			ensure_visible_presentation()
			respawned.emit()

func _tick_network_deadlines() -> void:
	_network_clock += 1
	var due: Array = []
	for row in _network_deadlines:
		if int(row.due) <= _network_clock: due.append(row)
	# Remove before dispatch, so an expired event has exactly one owner even
	# if its existing handler clears/schedules other deadlines synchronously.
	for row in due: _network_deadlines.erase(row)
	for row in due:
		if not combat_closed: _on_gameplay_deadline(str(row.kind))

func capture_network_deadlines() -> Dictionary:
	return {"schema":"fighter_network_deadlines/v1", "owner":{"instance":get_instance_id(), "fighter":fighter_id}, "clock":_network_clock, "next_id":_network_deadline_id, "pending":_network_deadlines.duplicate(true)}

func restore_network_deadlines(record: Dictionary) -> bool:
	# Trusted LOCAL component restore, never a network packet. The caller must
	# separately restore actor/physics/round/event state before resimulation.
	if not use_network_physics_clock or record.size() != 5 or record.get("schema", "") != "fighter_network_deadlines/v1" or record.get("owner", {}) != {"instance":get_instance_id(), "fighter":fighter_id}: return false
	if typeof(record.get("clock")) != TYPE_INT or typeof(record.get("next_id")) != TYPE_INT or typeof(record.get("pending")) != TYPE_ARRAY or record.clock < 0 or record.next_id < 0 or record.pending.size() > 64: return false
	var seen: Dictionary = {}
	var previous_id := 0
	for row in record.pending:
		if typeof(row) != TYPE_DICTIONARY or row.size() != 3 or not row.has_all(["id", "kind", "due"]): return false
		if typeof(row.id) != TYPE_INT or row.id <= 0 or row.id > record.next_id or seen.has(row.id) or typeof(row.kind) != TYPE_STRING or row.kind not in ["phase_cancel", "tech", "respawn"] or typeof(row.due) != TYPE_INT or row.due <= record.clock or row.due > record.clock + 72: return false
		if row.id <= previous_id or row.due > record.clock + (72 if row.kind == "respawn" else 8): return false
		seen[row.id] = true
		previous_id = row.id
	_network_clock = record.clock
	_network_deadline_id = record.next_id
	_network_deadlines = record.pending.duplicate(true)
	return true


func _tick_training_timeouts(delta: float) -> void:
	var due: Array[Callable] = []
	for timer in _training_timeouts.duplicate():
		timer.remaining = float(timer.remaining) - delta
		if float(timer.remaining) <= 0.000001:
			_training_timeouts.erase(timer)
			due.append(timer.callback)
	for callback in due:
		if not combat_closed and callback.is_valid(): callback.call()

func lose_stock() -> void:
	if combat_closed: return
	_release_grab_links("stock_loss")
	if _grab_presentation!=null:_grab_presentation.clear("stock_loss")
	party_overdrive.reset("stock_loss")
	perfect_guard.reset()
	# Called only by authentic battle stock loss; danger predictions are never a final result.
	reset_legacy_transformation("stock_loss")
	var renderer = preload("res://scripts/visual/spectral_feedback_renderer.gd").obtain(self)
	if renderer != null:
		var canvas_to_world := get_viewport().get_canvas_transform().affine_inverse()
		var screen := get_viewport().get_canvas_transform()*global_position
		screen=screen.clamp(Vector2(60,120),get_viewport_rect().size-Vector2(60,80))
		renderer.emit_effect(str(_last_hit_result.get("attacker_id",fighter_id)),7,canvas_to_world*screen,velocity.normalized(),160,.35,"ko:"+str(get_instance_id())+":"+str(stocks))
	var trail = get_node_or_null("LaunchTrail")
	if trail != null: trail.clear()
	preload("res://scripts/audio/v1_candidate_sfx.gd").play_event(fighter_id, "ko", self)
	stocks -= 1
	state_machine.enter(_FighterStates.KO)
	ensure_visible_presentation()
	koed.emit()
	var telem = get_node_or_null("/root/MatchTelemetry")
	if telem:
		if telem.has_method("record_ko"):
			telem.record_ko(fighter_id, stocks)
		if telem.has_method("record_stock_loss"):
			telem.record_stock_loss(fighter_id, stocks)
	if stocks > 0:
		reset_fighter()

func reset_damage() -> void:
	damage_percent = 0.0
	combo_count = 0

func reset_training_practice() -> bool:
	var gs = get_node_or_null("/root/GameState")
	if gs == null or str(gs.mode) not in ["training", "tutorial"] or combat_closed:
		return false
	clear_training_dummy_inputs()
	if cpu != null and is_cpu: cpu.clear_simulated_inputs()
	_pending_attack_cmd = ""
	# A practice reset owns a fresh authored input sequence. Retaining jab_1's
	# chain cursor made the next neutral practice attack unexpectedly jab_2.
	_jab_chain = 0
	authored_cancel_history.clear()
	_hitstop = 0.0
	if model_3d != null and model_3d.get_animation_controller() != null:
		model_3d.get_animation_controller().presentation_frozen = false
	move_runner.cancel()
	projectile_spawner.clear_all()
	# Reuse the existing respawn authority, including its visible 1.2s immunity.
	# This practice control cannot reopen a terminal competitive actor.
	reset_fighter()
	return true

func reset_position() -> void:
	if is_instance_valid(_form_audio_8c):_form_audio_8c.clear()
	shield_break_8c.reset("position_reset")
	if _guard_presentation != null:_guard_presentation.clear("position_reset")
	_cancel_grab_acting_presentation("position_reset")
	_release_grab_links("position_reset")
	if _grab_presentation!=null:_grab_presentation.clear("position_reset")
	global_position = spawn_point
	velocity = Vector2.ZERO
	grabbed_target = null
	grabbed_by = null

func fill_aura() -> void:
	aura = 100.0
	state_machine.enter(_FighterStates.AURA_READY)

func clear_aura() -> void:
	aura = 0.0
	_set_aura_vfx(false)
	if state_machine.current_state in [_FighterStates.AURA_CHARGE, _FighterStates.AURA_READY]:
		state_machine.enter(_FighterStates.IDLE)

func set_debug_hitboxes(v: bool) -> void:
	if hitbox_debug:
		hitbox_debug.visible = v

func set_debug_hurtboxes(v: bool) -> void:
	if hurtbox_debug:
		hurtbox_debug.visible = v

func set_debug_visible(v: bool) -> void:
	set_debug_hitboxes(v)
	set_debug_hurtboxes(v)

func set_debug_projectiles(v: bool) -> void:
	_show_projectile_boxes = v
	projectile_spawner.set_debug_visible(v)

func set_debug_grab_range(v: bool) -> void:
	_show_grab_range = v
	if grab_range_debug:
		grab_range_debug.visible = v and state_machine.current_state == _FighterStates.GRAB_HOLD

func debug_combat_summary() -> Dictionary:
	return {
		"aura_level": get_aura_level(),
		"projectile_count": projectile_spawner.count(),
		"throw_direction": _throw_direction,
		"last_hit_result": _last_hit_result.get("move_id", "—"),
		"hitstop_frames": int(_hitstop / _CombatMath.frames_to_seconds(1)) if _hitstop > 0 else 0,
		"knockback_vector": _last_knockback,
		"shield_damage": _last_shield_damage,
		"element_effect": _last_element_effect,
		"combo_count": combo_count,
		"cancel_window": move_runner.in_cancel_window if move_runner else false,
		"stale_window": _recent_move_ids.duplicate(),
		"impact_readable": last_impact_readable,
		"feedback_tier": last_feedback_tier,
		"grab_mash": grab_mash,
	}

func _on_move_ended(_move_id: String) -> void:
	var party_state_owned:bool=party_overdrive._resetting and _move_id.begins_with("party_ultimate:")
	party_overdrive.move_ended(_move_id)
	_attack_facing_locked = false
	if model_3d and model_3d.has_method("clear_attack_facing_lock"):
		model_3d.clear_attack_facing_lock()
	hitbox.monitoring = false
	if party_state_owned or _releasing_grab:return # External grab/hurt/KO owns its state; cancellation cannot overwrite it.
	var s: String = str(state_machine.current_state) if state_machine else ""
	if s == _FighterStates.GRAB_HOLD:
		return
	if not is_on_floor() and s in [_FighterStates.ATTACK_ACTIVE, _FighterStates.ATTACK_STARTUP, _FighterStates.SPECIAL_ACTIVE, _FighterStates.SPECIAL_STARTUP]:
		_pending_landing_from_attack = true
	if s in [_FighterStates.GRAB_ACTIVE, _FighterStates.GRAB_STARTUP] and grabbed_target == null:
		state_machine.enter(_FighterStates.GRAB_WHIFF)
	elif s in [_FighterStates.ATTACK_ACTIVE, _FighterStates.ATTACK_STARTUP]:
		state_machine.enter(_FighterStates.ATTACK_RECOVERY)
	elif s in [_FighterStates.SPECIAL_ACTIVE, _FighterStates.SPECIAL_STARTUP]:
		state_machine.enter(_FighterStates.SPECIAL_RECOVERY)
	elif s in [_FighterStates.AURA_BURST_ACTIVE, _FighterStates.AURA_BURST_STARTUP]:
		state_machine.enter(_FighterStates.AURA_BURST_RECOVERY)
	elif s in [_FighterStates.THROW_RELEASE, _FighterStates.THROW_STARTUP]:
		state_machine.enter(_FighterStates.IDLE)
	else:
		state_machine.enter(_FighterStates.IDLE)

func _on_phase_changed(phase: String) -> void:
	if party_overdrive.on_phase(phase):return
	match phase:
		"startup":
			pass
		"active":
			pass
		"recovery":
			if state_machine.current_state == _FighterStates.ATTACK_ACTIVE:
				state_machine.enter(_FighterStates.ATTACK_RECOVERY)
			elif state_machine.current_state == _FighterStates.SPECIAL_ACTIVE:
				state_machine.enter(_FighterStates.SPECIAL_RECOVERY)

func _sync_attack_phase_state() -> void:
	if not move_runner.active:
		return
	match move_runner.phase:
		"startup":
			if state_machine.current_state in [_FighterStates.ATTACK_STARTUP, _FighterStates.SPECIAL_STARTUP, _FighterStates.AURA_BURST_STARTUP, _FighterStates.GRAB_STARTUP, _FighterStates.THROW_STARTUP]:
				pass
		"active":
			pass
		"recovery":
			if state_machine.current_state in [_FighterStates.ATTACK_ACTIVE, _FighterStates.SPECIAL_ACTIVE, _FighterStates.AURA_BURST_ACTIVE]:
				pass

func _sync_motion_state() -> void:
	if shield_break_8c.holds_lock():return # Opt-in candidate keeps its existing state during platform loss.
	if party_overdrive.owns_motion():return
	if not is_on_floor() and state_machine.current_state not in [
		_FighterStates.JUMP, _FighterStates.DOUBLE_JUMP, _FighterStates.ATTACK_STARTUP,
		_FighterStates.ATTACK_ACTIVE, _FighterStates.ATTACK_RECOVERY,
		_FighterStates.SPECIAL_STARTUP, _FighterStates.SPECIAL_ACTIVE, _FighterStates.SPECIAL_RECOVERY,
		_FighterStates.AURA_BURST_STARTUP, _FighterStates.AURA_BURST_ACTIVE, _FighterStates.AURA_BURST_RECOVERY,
		_FighterStates.AURA_CHARGE, _FighterStates.AURA_READY,
		_FighterStates.GRAB_STARTUP, _FighterStates.GRAB_ACTIVE, _FighterStates.GRAB_HOLD, _FighterStates.THROW_STARTUP, _FighterStates.THROW_RELEASE,
		_FighterStates.AIR_DODGE, _FighterStates.LAUNCHED,
		_FighterStates.LEDGE_GETUP, _FighterStates.KO, _FighterStates.RESPAWN,
		_FighterStates.DODGE_START, _FighterStates.DODGE_ACTIVE, _FighterStates.DODGE_RECOVERY,
	]:
		if velocity.y > 0:
			state_machine.enter(_FighterStates.FALL if velocity.y < get_fall_speed() * 0.02 else _FighterStates.FAST_FALL)

func _check_edge() -> void:
	if shield_break_8c.holds_lock():return
	if party_overdrive.owns_motion():return
	# Edge warning is locomotion presentation, never an interrupt/cancel for
	# dodge, ledge getup, hurt, throw or authored attack state ownership.
	if state_machine.current_state not in [
		_FighterStates.IDLE, _FighterStates.WALK, _FighterStates.RUN, _FighterStates.DASH,
		_FighterStates.SKID, _FighterStates.TURNAROUND, _FighterStates.EDGE_WARNING, _FighterStates.LEDGE_TEETER,
	]: return
	if not is_on_floor():
		return
	var edge_dist = platform_half_width - absf(global_position.x - platform_center_x)
	if edge_dist < EDGE_MARGIN and absf(velocity.x) > 20.0:
		if signf(velocity.x) == signf(global_position.x - platform_center_x):
			state_machine.enter(_FighterStates.EDGE_WARNING)
	elif state_machine.current_state in [_FighterStates.EDGE_WARNING, _FighterStates.LEDGE_TEETER]:
		state_machine.enter(_FighterStates.IDLE if absf(_read_axis()) < 0.1 else _FighterStates.WALK)

func _set_aura_vfx(on: bool) -> void:
	if aura_vfx: aura_vfx.visible=false
	if _spectral_renderer == null or not is_instance_valid(_spectral_renderer):
		_spectral_renderer = preload("res://scripts/visual/spectral_feedback_renderer.gd").obtain(self)
	var charging: bool = on and state_machine.current_state in [_FighterStates.AURA_CHARGE,_FighterStates.AURA_READY]
	if _spectral_renderer != null:
		if charging:
			if _spectral_charge_slot < 0: _spectral_charge_slot=_spectral_renderer.emit_effect(fighter_id,2,global_position+Vector2(0,-24),Vector2.RIGHT,84,-1.0,"",self)
			_spectral_renderer.update_slot(_spectral_charge_slot,global_position+Vector2(0,-24),Vector2.RIGHT,72+aura*.45,aura/100.0)
		elif _spectral_charge_slot>=0:
			_spectral_renderer.stop_slot(_spectral_charge_slot);_spectral_charge_slot=-1
			_spectral_renderer.emit_effect(fighter_id,5,global_position+Vector2(0,-24),Vector2.RIGHT,90,.18)
	if model_3d and model_3d.has_method("set_aura_level"):
		model_3d.set_aura_level(get_aura_level() if on or aura > 1.0 else 0)
	if model_3d and model_3d.has_method("set_aura_tier"):
		model_3d.set_aura_tier(get_aura_tier() if on or aura > 1.0 else 0)
	if _elemental_audio == null:
		_elemental_audio = preload("res://scripts/audio/elemental_performance.gd").new()
		_elemental_audio.name = "ElementalPerformance"
		_elemental_audio.fighter_id = fighter_id
		add_child(_elemental_audio)
	_elemental_audio.set_fighter_identity(fighter_id)
	_elemental_audio.update_charge(on and state_machine.current_state in [_FighterStates.AURA_CHARGE,_FighterStates.AURA_READY],aura/100.0)


func _on_state_changed(_from: String, to: String) -> void:
	shield_break_8c.state_changed(to)
	if to in [_FighterStates.KO, _FighterStates.RESPAWN]:
		if is_instance_valid(_form_audio_8c):_form_audio_8c.clear()
		shield_break_8c.reset(to)
		if _guard_presentation != null:_guard_presentation.clear(to)
	if to==_FighterStates.GRAB_STARTUP:grab_event.emit({"result":"attempt"})
	if to not in [_FighterStates.GRAB_HOLD,_FighterStates.THROW_STARTUP,_FighterStates.THROW_RELEASE] and (grabbed_by != null or grabbed_target != null):
		_release_grab_links("state_interrupted:"+to)
	if party_overdrive.owns_motion() and to not in ["party_transform","ultimate_startup","ultimate_active","ultimate_recovery"]:
		party_overdrive.reset("state_interrupted:"+to,true,false)
	if _transform_sequence_active and to != _FighterStates.AURA_BURST_STARTUP:
		_transform_pipeline.cancel("state_interrupted:" + to)
	if _elemental_audio != null and _from in [_FighterStates.AURA_CHARGE,_FighterStates.AURA_READY] and to not in [_FighterStates.AURA_CHARGE,_FighterStates.AURA_READY]:
		if to in [_FighterStates.IDLE,_FighterStates.AURA_BURST_STARTUP]: _elemental_audio.update_charge(false,aura/100.0)
		else: _elemental_audio.cancel_charge()
	if _from in [_FighterStates.AURA_CHARGE,_FighterStates.AURA_READY] and to not in [_FighterStates.AURA_CHARGE,_FighterStates.AURA_READY]: _set_aura_vfx(false)
	_play_current_animation(to)
	if to in [_FighterStates.AURA_CHARGE, _FighterStates.AURA_READY, _FighterStates.AURA_BURST_STARTUP, _FighterStates.AURA_BURST_ACTIVE]:
		_set_aura_vfx(true)
	elif to in [_FighterStates.IDLE, _FighterStates.WALK, _FighterStates.RUN] and aura < 25.0:
		_set_aura_vfx(false)
	state_changed.emit(to)


func _cancel_grab_acting_presentation(reason: String) -> void:
	if model_3d == null:return
	var controller = model_3d.get_animation_controller()
	if controller != null and controller.has_method("cancel_grab_acting"):controller.cancel_grab_acting(reason)


func _play_current_animation(state: String) -> void:
	# Existing per-character signature candidates, not newly authored ultimate acting.
	if state=="party_transform":state="aura_charge"
	elif state.begins_with("ultimate_"):state="aura_burst_"+state.trim_prefix("ultimate_")
	if not animator:
		return
	ensure_visible_presentation()
	if model_3d and model_3d.is_model_loaded():
		var move_copy: Dictionary = _current_move.duplicate()
		move_copy["throw_direction"] = _throw_direction
		move_copy["grab_role"] = "attacker" if is_instance_valid(grabbed_target) and grabbed_target.grabbed_by == self else "victim" if is_instance_valid(grabbed_by) and grabbed_by.grabbed_target == self else ""
		# Prefer visual_move_id (projectile tier / signature bind) when set.
		if move_copy.has("visual_move_id") and str(move_copy.get("visual_move_id", "")) != "":
			move_copy["move_id"] = str(move_copy.get("visual_move_id"))
		model_3d.play_for_state(state, move_copy)
		if model_3d.has_method("set_aura_level"):
			model_3d.set_aura_level(get_aura_level())
	else:
		animator.play_for_state(state)

func _setup_shapes() -> void:
	var profile: Dictionary = {}
	if data is Dictionary:
		profile = data.get("hitHurtProfile", {})
	var hurt_sz: Vector2 = _CombatSpace.hurt_size_from_profile(profile)
	var col_sz: Vector2 = _CombatSpace.collision_size_from_profile(profile)
	for path in ["CollisionShape2D", "Hurtbox/HurtShape", "Hitbox/HitShape"]:
		var cs = get_node_or_null(path) as CollisionShape2D
		if cs == null:
			continue
		var rect := cs.shape as RectangleShape2D
		if rect == null:
			rect = RectangleShape2D.new()
			cs.shape = rect
		if "Hit" in path:
			rect.size = Vector2(hurt_sz.x * 0.9, hurt_sz.y * 0.85)
		elif "Hurt" in path:
			rect.size = hurt_sz
		else:
			rect.size = col_sz
	if hurtbox_debug:
		hurtbox_debug.size = hurt_sz
		hurtbox_debug.position = -hurt_sz / 2.0
	if body:
		body.size = col_sz
		body.position = -col_sz / 2.0

func _read_axis() -> float:
	if remote_controls != null: return remote_controls.axis()
	var touch = TouchInputManager.get_axis(slot)
	# Prefer live touch stick when the overlay/harness is active — TIM also
	# mirrors axis into Input actions, and a digital full-press would otherwise
	# outrank an analog tilt and collapse forward_tilt into dash_attack.
	if TouchInputManager.should_show_touch() and slot == 1 and absf(touch) > 0.01:
		return touch
	var kb = Input.get_action_strength("p%d_right" % slot) - Input.get_action_strength("p%d_left" % slot)
	if absf(touch) > absf(kb):
		return touch
	return kb

func _read_jump_pressed() -> bool:
	if remote_controls != null: return _input_edge("jump")
	if TouchInputManager.consume_touch_just_pressed(slot, "jump"):
		return true
	if Input.is_action_just_pressed("p%d_jump" % slot):
		_input_edge_held["jump"] = true
		return true
	return _input_edge("jump")

func _read_jump_held() -> bool:
	if remote_controls != null: return _button_held("jump")
	if TouchInputManager.is_touch_pressed(slot, "jump"):
		return true
	return Input.is_action_pressed("p%d_jump" % slot)

func _input_edge(suffix: String) -> bool:
	if remote_controls != null: return remote_controls.just_pressed(suffix)
	# Rising edge on Input.is_action_pressed. Input.action_press() from scripts /
	# CPU / touch mirrors only guarantees is_action_just_pressed for the issuing
	# frame; if that frame's idle callback runs after CharacterBody physics,
	# attacks/grabs silently drop. Edge-on-pressed matches real digital-button
	# semantics and keeps synthetic presses reliable.
	var held := _button_held(suffix)
	var was := bool(_input_edge_held.get(suffix, false))
	_input_edge_held[suffix] = held
	return held and not was


func _read_attack_pressed() -> bool:
	if remote_controls != null: return _input_edge("attack")
	if TouchInputManager.consume_touch_just_pressed(slot, "attack"):
		return true
	if Input.is_action_just_pressed("p%d_attack" % slot):
		_input_edge_held["attack"] = true
		return true
	return _input_edge("attack")

func _read_transform_input() -> bool:
	if not _FighterDefinition.ascension_runtime_enabled(_fighter_def):
		return false
	if not _AuraTierContract.can_initiate_transform(aura):
		return false
	if _transform_sequence_active:
		return false
	return _read_shield() and _read_special_pressed() and _read_attack_pressed()


func _read_special_pressed() -> bool:
	if remote_controls != null: return _input_edge("special")
	if TouchInputManager.consume_touch_just_pressed(slot, "special"):
		return true
	if Input.is_action_just_pressed("p%d_special" % slot):
		_input_edge_held["special"] = true
		return true
	return _input_edge("special")

func _read_shield() -> bool:
	if remote_controls != null: return _button_held("shield")
	if TouchInputManager.is_touch_pressed(slot, "shield"):
		return true
	return Input.is_action_pressed("p%d_shield" % slot)

func _read_dodge_pressed() -> bool:
	if remote_controls != null: return _input_edge("dodge")
	if TouchInputManager.consume_touch_just_pressed(slot, "dodge"):
		return true
	if Input.is_action_just_pressed("p%d_dodge" % slot):
		_input_edge_held["dodge"] = true
		return true
	return _input_edge("dodge")

func _read_grab_pressed() -> bool:
	if remote_controls != null: return _input_edge("grab")
	if TouchInputManager.consume_touch_just_pressed(slot, "grab"):
		return true
	if Input.is_action_just_pressed("p%d_grab" % slot):
		_input_edge_held["grab"] = true
		return true
	return _input_edge("grab")

func _read_up() -> bool:
	if remote_controls != null: return _button_held("up")
	if TouchInputManager.get_vertical(slot) < -0.22:
		return true
	return Input.is_action_pressed("p%d_up" % slot)

func _read_down() -> bool:
	if remote_controls != null: return _button_held("down")
	if TouchInputManager.get_vertical(slot) > 0.22:
		return true
	return Input.is_action_pressed("p%d_down" % slot)

func _read_aura_burst() -> bool:
	if remote_controls != null: return aura >= 100.0 and _input_edge("attack")
	return Input.is_action_just_pressed("p%d_attack" % slot) and aura >= 100.0

func _release_action(action: String) -> void:
	if remote_controls != null:
		remote_controls.release(action.trim_prefix("p%d_" % slot))
		return
	Input.action_release(action)

func _dummy_apply_di() -> void:
	match dummy_mode:
		"di_in":
			var inward := -1.0 if global_position.x > platform_center_x else 1.0
			velocity = _CombatMath.apply_di(velocity, inward, -0.35, _di_strength)
		"di_out":
			var outward := 1.0 if global_position.x > platform_center_x else -1.0
			velocity = _CombatMath.apply_di(velocity, outward, 0.2, _di_strength)


func configure_training_dummy(mode: String, level: int = 2) -> bool:
	var gs = get_node_or_null("/root/GameState")
	if gs == null or str(gs.mode) not in ["training", "tutorial"]:
		return false
	if mode == "stand": mode = "idle" # Existing fixture/menu alias.
	if mode not in ["idle", "shield", "jump", "attack", "cpu", "di_in", "di_out"]:
		return false
	clear_training_dummy_inputs()
	if cpu != null and (is_cpu or dummy_mode == "cpu"):
		cpu.clear_simulated_inputs()
	dummy_mode = mode
	is_cpu = mode == "cpu"
	if is_cpu and cpu != null:
		cpu.setup(self, level)
	return true


func clear_training_dummy_inputs() -> void:
	for action in _training_dummy_owned_actions:
		if InputMap.has_action(action): Input.action_release(action)
	_training_dummy_owned_actions.clear()


func _dummy_press(suffix: String) -> void:
	var action := "p%d_%s" % [slot, suffix]
	if not Input.is_action_pressed(action):
		Input.action_press(action)
		_training_dummy_owned_actions[action] = true


func _dummy_release(suffix: String) -> void:
	var action := "p%d_%s" % [slot, suffix]
	if _training_dummy_owned_actions.erase(action):
		Input.action_release(action)

func _dummy_tick(delta: float) -> void:
	_dummy_release("attack")
	_dummy_release("jump")
	if not controls_enabled:
		clear_training_dummy_inputs()
		return
	var target = _find_opponent()
	if target == null:
		return
	var dx: float = float(target.global_position.x) - global_position.x
	match dummy_mode:
		"shield":
			_dummy_press("shield")
		"jump":
			if is_on_floor() and state_machine.can_move() and randf() < 0.02:
				_dummy_press("jump")
		"attack":
			if absf(dx) < 90 and state_machine.can_attack() and randf() < 0.03:
				_dummy_press("attack")
		"di_in", "di_out":
			# Prefer shield between hits; DI applied in hurt path via _dummy_apply_di.
			if state_machine.current_state in [_FighterStates.IDLE, _FighterStates.WALK, _FighterStates.RUN]:
				if randf() < 0.02:
					_dummy_press("shield")
		"idle":
			pass

func _find_opponent() -> Node2D:
	var parent = get_parent()
	if parent == null:
		return null
	var nearest: Node2D = null
	for c in parent.get_children():
		if c == self or c == null or not c.has_method("receive_hit") or c.stocks <= 0 or c.get_meta("story_released", false): continue
		# Hostile CPUs must not duel immune Story manifestations or passive
		# sacrifice/escort actors while ignoring the ordinarily vulnerable player.
		if is_cpu and bool(c.get_meta("story_cosmic_contract", false)): continue
		if has_meta("story_team") and get_meta("story_team") == c.get_meta("story_team", ""): continue
		if nearest == null or position.distance_squared_to(c.position) < position.distance_squared_to(nearest.position): nearest = c
	return nearest

func input_display() -> String:
	var parts: PackedStringArray = []
	if absf(_read_axis()) > 0.1:
		parts.append("←→" if _read_axis() < 0 else "→")
	if _read_jump_held():
		parts.append("J")
	if _observe_action_edge("attack"):
		parts.append("A")
	if _read_shield():
		parts.append("S")
	if _observe_action_edge("grab"):
		parts.append("G")
	return " ".join(parts) if parts.size() else "—"

func _observe_action_edge(suffix: String) -> bool:
	# HUD observation must not latch or consume the edge combat still owns.
	if remote_controls != null:
		return remote_controls.just_pressed(suffix)
	if Input.is_action_just_pressed("p%d_%s" % [slot, suffix]):
		return true
	return _button_held(suffix) and not bool(_input_edge_held.get(suffix, false))
