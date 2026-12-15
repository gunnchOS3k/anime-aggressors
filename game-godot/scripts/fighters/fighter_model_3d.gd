extends Node2D
class_name FighterModel3D

## Procedural production-proxy GLB is the visible runtime model when healthy.
## Legacy StylizedBuilder remains hidden/inactive as fallback only.

const _CharacterLife = preload("res://scripts/fighters/fighter_character_life.gd")
const _StylizedBuilder = preload("res://scripts/fighters/stylized_fighter_builder.gd")
const _FighterStates = preload("res://scripts/fighters/fighter_states.gd")
const _AssetResolver = preload("res://scripts/visual/fighter_asset_resolver.gd")
const _AnimationController = preload("res://scripts/visual/fighter_animation_controller.gd")
const _MaterialController = preload("res://scripts/visual/fighter_material_controller.gd")
const _MoveResolver = preload("res://scripts/visual/runtime_move_resolver.gd")
const _BoneMap = preload("res://scripts/visual/procedural_bone_map.gd")
const _SelectFraming = preload("res://scripts/menus/character_select_framing.gd")
const _PresentationGates = preload("res://scripts/menus/wave020_presentation_gates.gd")
const _PresentationContext = preload("res://scripts/visual/presentation_context.gd")
const _PresentationCache = preload("res://scripts/visual/fighter_presentation_cache.gd")
const _ArtDirection = preload("res://scripts/visual/art_direction_contract.gd")
const _FacingContract = preload("res://scripts/combat/fighter_facing_contract.gd")
const _ElementalMaterial = preload("res://scripts/visual/elemental_material_contract.gd")
const _Appearance = preload("res://scripts/visual/appearance_collection.gd")
const _SignaturePresentation = preload("res://scripts/visual/signature_move_presentation.gd")
const _GeometryFit = preload("res://scripts/visual/geometry_auto_fit.gd")
const _V16Body = preload("res://scripts/visual/v16_art_direction_body.gd")
const _BodyAura = preload("res://scripts/visual/elemental_body_aura.gd")
var _body_aura: Node3D

const VIEWPORT_SIZE := Vector2i(256, 320)
## Battle bodies must be owner-visible on Pixel; prior 0.38 read as absent.
const DISPLAY_SCALE := Vector2(0.68, 0.68)
const SELECT_DISPLAY_SCALE := Vector2(1.35, 1.35)
const SELECT_CAMERA_SIZE := 2.05
const PROXY_LABEL := "PROCEDURAL PRODUCTION PROXY"
const FINAL_SCREEN_MIN_OPAQUE_PIXELS := 64
const FINAL_SCREEN_ALPHA_THRESHOLD := 0.08
const FINAL_SCREEN_LUMA_THRESHOLD := 0.12

var _viewport: SubViewport
var _camera: Camera3D
var _cinematic_expression := ""
var _expression_controller: Node
var _source_controls_8d: Node
var _controls_document_8d: Dictionary = {}
var _model_root: Node3D
var _display: Sprite2D
var _loaded_model: Node3D
var _proxy_model: Node3D
var _stylized: Node3D
var _animation_controller: Node
var _training_physics_clock := false
var _material_controller: Node
var _retired_materials: Array[Material] = []
var _visible_skeleton: Skeleton3D
var _loaded := false
var _last_clip := ""
var _fighter_id: String = ""
var _life: Dictionary = {}
var _expression_label: Label
var _aura_overlay: ColorRect
var _face_chip: ColorRect
var _presentation_tween: Tween
var _throw_dir: String = "forward"
var _expression: String = "neutral"
var _logical_facing: String = "RIGHT"
var _attack_lock: Dictionary = {}
var _vfx_enabled: bool = true
var _charge_level: float = 0.0
var _review_freeze_phase: String = ""
var _aura_level: int = 0
var _aura_tier: int = 0
var _form_presentation_8c = preload("res://scripts/visual/form_presentation_8c.gd").new()
var _transform_target_8c := ""
var _form_id: String = ""
var _form_presentation: Dictionary = {}
var _transform_progress: float = 0.0
var _select_mode: bool = false
var _presentation_context: String = _PresentationContext.CTX_BATTLE
var _owner_generation: int = 0
var _witness_probe_model: Node3D = null
var _style_anim_t: float = 0.0
var _style_clip: String = "idle"
var _style_speed: float = 1.0
var _current_model_source: String = "MISSING"
var _current_animation_source: String = "LEGACY_STYLIZED_POSE"
var _procedural_healthy: bool = false
var _using_stylized_fallback: bool = false
var _body_variant: String = "male"
var _v16_body: Node3D = null
var _using_v16: bool = false
var _using_golden_slice: bool = false
var _using_collectible: bool = false
## Wave018: generation token cancels superseded configure/swap races.
var _configure_generation: int = 0
var _load_failure_logged: bool = false
## Wave020: full-roster browse cycles can stale SubViewport textures on mobile.
var _configure_swap_count: int = 0
const VIEWPORT_REFRESH_EVERY_SWAPS := 7
var _last_framing_report: Dictionary = {}
var _last_presentation: Dictionary = {}
var _last_witness: Dictionary = {}
var _viewport_rebuild_count: int = 0
var _final_screen_heal_attempts: int = 0
var _viewport_image_unreadable: bool = false
var _viewport_evidence_source: String = "UNTESTED"
var _display_path: String = "ViewportBank+Sprite2D"


func viewport_pixel_read_supported() -> bool:
	## Dummy/headless backends expose a Texture2D whose RID is unreadable.
	## Never blindly call texture_2d_get / get_image() there — it null-derefs.
	if OS.has_feature("headless"):
		return false
	if str(DisplayServer.get_name()).to_lower() == "headless":
		return false
	return true


func _mark_structural_visibility_only() -> void:
	_viewport_image_unreadable = true
	_viewport_evidence_source = "STRUCTURAL"


func _ready() -> void:
	# Defer viewport bank construction — root may still be busy adding children
	# during boot (_ready), which makes synchronous add_child fail and leaves
	# Camera3D outside the tree before look_at.
	if not viewport_pixel_read_supported():
		_mark_structural_visibility_only()
	if _viewport == null:
		call_deferred("_build_viewport")
	set_process(true)


func _process(delta: float) -> void:
	if _training_physics_clock and not Engine.is_in_physics_frame(): return
	# Wave018/020: heal scene-tree visibility AND blank SubViewport framebuffers.
	if _loaded and not is_visible_renderable_body():
		heal_visibility_if_needed()
	elif _loaded and not _viewport_image_unreadable and not is_final_screen_visible_body():
		if _final_screen_heal_attempts < 6:
			heal_final_screen_visibility_if_needed()
	if _loaded and _using_v16 and _v16_body != null and is_instance_valid(_v16_body):
		_style_anim_t += delta * _style_speed
		if _v16_body.has_method("animate_pose"):
			_v16_body.animate_pose(_style_clip, _style_anim_t)
		return
	if not _loaded or not _using_stylized_fallback or _stylized == null:
		return
	_style_anim_t += delta * _style_speed
	if _stylized.has_method("animate_pose"):
		_stylized.animate_pose(_style_clip, _style_anim_t)


func set_training_physics_clock() -> void:
	_training_physics_clock = true
	set_process(false)
	set_physics_process(true)
	process_physics_priority = 2
	if is_instance_valid(_animation_controller): _animation_controller.set_training_physics_clock()


func _physics_process(delta: float) -> void:
	if _training_physics_clock: _process(delta)


func configure(fighter_data: Dictionary, body_variant: String = "") -> bool:
	_configure_generation += 1
	var gen := _configure_generation
	if _model_root == null:
		_build_viewport()
	# Keep display texture alive during swap so preview never blanks mid-cycle.
	if _display != null and is_instance_valid(_display):
		_display.visible = true
	_cinematic_expression = ""
	_expression_controller = null
	_clear_model()
	if gen != _configure_generation:
		return false
	_fighter_id = str(fighter_data.get("id", ""))
	_body_variant = _resolved_body_variant(body_variant, fighter_data)
	_using_v16 = false
	_using_golden_slice = false
	_using_collectible = false
	_v16_body = null
	_life = _CharacterLife.for_id(_fighter_id)
	_current_model_source = "MISSING"
	_current_animation_source = "LEGACY_STYLIZED_POSE"
	_procedural_healthy = false
	_using_stylized_fallback = false
	_load_failure_logged = false

	var model_info := _resolve_and_load_model(fighter_data)
	if gen != _configure_generation:
		return false
	_current_model_source = str(model_info.get("source", "MISSING"))

	_stylized = _StylizedBuilder.create(_fighter_id, fighter_data)
	_stylized.name = "StylizedFighter_%s" % _fighter_id
	# Facing contract owns yaw. Character-life lean is no longer a 3/4 camera override.
	_stylized.rotation_degrees.y = _FacingContract.mesh_yaw_for_facing(_logical_facing)
	_model_root.add_child(_stylized)

	if _using_v16 and _v16_body != null and is_instance_valid(_v16_body):
		_loaded_model = _v16_body
		_v16_body.visible = true
		_stylized.visible = false
		_stylized.process_mode = Node.PROCESS_MODE_DISABLED
		_using_stylized_fallback = false
		if _proxy_model != null:
			_proxy_model.visible = false
	elif _procedural_healthy and _proxy_model != null:
		_loaded_model = _proxy_model
		_stylized.visible = false
		_stylized.process_mode = Node.PROCESS_MODE_DISABLED
		_using_stylized_fallback = false
		_setup_procedural_runtime(fighter_data)
	else:
		# Recoverable explicit fallback — never silent empty body.
		_loaded_model = _stylized
		_stylized.visible = true
		_using_stylized_fallback = true
		if _proxy_model != null:
			_proxy_model.visible = false
			_proxy_model.process_mode = Node.PROCESS_MODE_DISABLED
		if str(model_info.get("source", "MISSING")) == "MISSING":
			_log_load_failure("procedural_missing_using_stylized_fallback")
			_current_model_source = "STYLIZED_FALLBACK"

	if gen != _configure_generation:
		return false
	_enforce_exactly_one_visible_body()
	_reset_model_root_transform()
	_frame_camera_for_figure()
	if _face_chip != null:
		_face_chip.visible = not _using_collectible
	_set_loaded(_loaded_model != null)
	_configure_swap_count += 1
	if _configure_swap_count % VIEWPORT_REFRESH_EVERY_SWAPS == 0:
		refresh_viewport_texture(true)
	heal_visibility_if_needed()
	if _using_collectible and _loaded_model != null:
		_expression_controller = load("res://scripts/visual/collectible_expression_controller.gd").new()
		_loaded_model.add_child(_expression_controller)
		_expression_controller.configure(_loaded_model, _fighter_id, str(fighter_data.get("collectible_review_form", "BASE")))
	set_expression("neutral" if _using_collectible else str(_life.get("expression_idle", "neutral")))
	_apply_presentation_yaw()
	_play_clip("idle")
	_apply_playback_scale("idle")
	if not is_visible_renderable_body():
		_log_load_failure("post_configure_not_renderable")
		heal_visibility_if_needed()
		if not is_visible_renderable_body():
			refresh_viewport_texture(true)
	_apply_context_display_contract()
	call_deferred("_deferred_finalize_display")
	_PresentationCache.register_live(self, _presentation_context, _fighter_id, _configure_generation)
	return _loaded


func _reset_model_root_transform() -> void:
	if _model_root == null or not is_instance_valid(_model_root):
		return
	_model_root.scale = Vector3.ONE
	_model_root.rotation = Vector3.ZERO
	_model_root.position = Vector3.ZERO
	if _loaded_model != null and is_instance_valid(_loaded_model):
		_loaded_model.scale = Vector3.ONE


func is_model_loaded() -> bool:
	return _loaded


func has_imported_animations() -> bool:
	if _animation_controller and _animation_controller.has_method("get_loaded_clip_names"):
		return not _animation_controller.get_loaded_clip_names().is_empty()
	return false


func get_life() -> Dictionary:
	return _life


func get_current_model_source() -> String:
	return _current_model_source


func get_current_animation_source() -> String:
	if _animation_controller != null and is_instance_valid(_animation_controller):
		var player = _animation_controller.get_animation_player()
		if player != null and str(player.current_animation).begins_with("form_acting_8c/"):return "SAVED_ORIGINAL_FORM_8C_WIP_NOT_HUMAN_APPROVED"
		if player != null and str(player.current_animation).begins_with("authored_studies/"): return "ORIGINAL_EXPLICIT_KEYPOSE_STUDY_NOT_FINAL"
	return _current_animation_source


func is_procedural_proxy_visible() -> bool:
	if _using_golden_slice:
		return false
	return _procedural_healthy and _proxy_model != null and _proxy_model.visible


func is_stylized_visible() -> bool:
	return _stylized != null and _stylized.visible


func get_visible_model_node() -> Node3D:
	return _loaded_model


func get_visible_skeleton() -> Skeleton3D:
	return _visible_skeleton


func get_active_animation_clip() -> String:
	if _animation_controller and _animation_controller.has_method("get_active_clip"):
		return str(_animation_controller.get_active_clip())
	return _last_clip


func get_animation_controller() -> Node:
	return _animation_controller


func get_loaded_model_node() -> Node3D:
	return _loaded_model


func is_using_stylized_fallback() -> bool:
	return _using_stylized_fallback


func count_renderable_meshes() -> Dictionary:
	## Counts MeshInstance3D under the active loaded model (procedural or stylized).
	var total := 0
	var visible := 0
	var root := _loaded_model
	if root == null or not is_instance_valid(root):
		return {"renderable_mesh_count": 0, "visible_renderable_mesh_count": 0}
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			total += 1
			var mesh := n as MeshInstance3D
			if mesh.visible and mesh.is_visible_in_tree():
				visible += 1
		for c in n.get_children():
			stack.append(c)
	# OWNER-REG-014: never invent mesh counts from scene-tree display flags alone.
	return {"renderable_mesh_count": total, "visible_renderable_mesh_count": visible}


func count_visible_bodies() -> int:
	return count_visible_representations()


func count_visible_representations() -> int:
	var count := 0
	if _v16_body != null and is_instance_valid(_v16_body) and _v16_body.visible:
		count += 1
	if _proxy_model != null and is_instance_valid(_proxy_model) and _proxy_model.visible:
		count += 1
	if _stylized != null and is_instance_valid(_stylized) and _stylized.visible:
		count += 1
	return count


func get_body_variant() -> String:
	return _body_variant


func _resolved_body_variant(explicit: String, fighter_data: Dictionary) -> String:
	var raw := explicit
	if raw != "male" and raw != "female":
		raw = str(fighter_data.get("body_variant", "male"))
	return "female" if raw == "female" else "male"


func _try_load_golden_slice(fighter_data: Dictionary) -> Dictionary:
	var model_path := "res://assets/characters/golden_slice/kaia-windrow/%s.glb" % _body_variant
	if not FileAccess.file_exists(model_path) and not ResourceLoader.exists(model_path):
		return {"source": "MISSING", "loaded": false}
	var instance: Node = null
	if ResourceLoader.exists(model_path):
		var resource = load(model_path)
		if resource is PackedScene:
			instance = (resource as PackedScene).instantiate()
	if instance == null:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(model_path, state) != OK:
			return {"source": "MISSING", "loaded": false}
		instance = doc.generate_scene(state)
	if not instance is Node3D:
		instance.queue_free()
		return {"source": "MISSING", "loaded": false}
	if _proxy_model != null and is_instance_valid(_proxy_model):
		_proxy_model.queue_free()
	_proxy_model = instance as Node3D
	_proxy_model.name = "GoldenSlice_%s_%s" % [_fighter_id, _body_variant]
	_proxy_model.visible = true
	_model_root.add_child(_proxy_model)
	_visible_skeleton = _find_skeleton(_proxy_model)
	_procedural_healthy = _visible_skeleton != null
	_using_golden_slice = _procedural_healthy
	_using_v16 = false
	return {
		"source": "GOLDEN_SLICE_CANDIDATE",
		"loaded": _procedural_healthy,
		"path": model_path,
		"body_variant": _body_variant,
		"FINAL_CHARACTER_ART_PASS": false,
		"HUMAN_ART_DIRECTION_APPROVAL": false,
	}


func _imported_cache_ready(res_path: String) -> bool:
	var import_path := res_path + ".import"
	if not FileAccess.file_exists(import_path):
		return false
	var text := FileAccess.get_file_as_string(import_path)
	var marker := "path=\""
	var at := text.find(marker)
	if at < 0:
		return false
	var start := at + marker.length()
	var end := text.find("\"", start)
	if end <= start:
		return false
	return FileAccess.file_exists(text.substr(start, end - start))


# Visual projection only. FormStateAuthority and the resolved fighter own eligibility.
const ROSE_MANIFESTATIONS := ["FIRST_BLOOM", "EVERLASTING_ORIGIN"]
var _rose_model_data: Dictionary = {}

func _rose_asset(form: String) -> String:
	return form if form in ROSE_MANIFESTATIONS else "BASE"


func _try_load_collectible(fighter_data: Dictionary) -> Dictionary:
	_rose_model_data.clear()
	if _fighter_id == "rosamere":
		_rose_model_data = fighter_data.duplicate(true)
		fighter_data = fighter_data.duplicate()
		fighter_data["collectible_review_form"] = _rose_asset(_form_id)
	var model_path := "res://assets/characters/collectible_v1/%s/%s/%s.glb" % [_fighter_id, _body_variant, str(fighter_data.get("collectible_review_form", "BASE"))]
	_controls_document_8d.clear()
	var review_state:=get_node_or_null("/root/GameState")
	if review_state!=null and (review_state.get_meta("source_controls_8d",false) or review_state.get_meta("source_hands_8d2",false) or review_state.get_meta("source_hands_8d3",false)):
		var lane:="hands_8d3" if review_state.get_meta("source_hands_8d3",false) else "hands_8d2" if review_state.get_meta("source_hands_8d2",false) else "controls_8d"
		_controls_document_8d=preload("res://scripts/visual/source_controls_8d.gd").candidate_document(_fighter_id,_body_variant,lane)
		if _controls_document_8d.is_empty():
			push_error("Requested8D source candidate missing/unverified: "+_fighter_id+"/"+_body_variant)
			return {"source":"MISSING","loaded":false}
		model_path=str(_controls_document_8d.resource)
	if not FileAccess.file_exists(model_path) and not ResourceLoader.exists(model_path):
		return {"source": "MISSING", "loaded": false}
	var instance: Node = null
	# Select portraits read this collectible GLB. Use the imported scene only
	# when that cache exists; otherwise read the authored file directly.
	if _imported_cache_ready(model_path):
		var resource = load(model_path)
		if resource is PackedScene:
			instance = (resource as PackedScene).instantiate()
	if instance == null and FileAccess.file_exists(model_path):
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(model_path, state) != OK:
			return {"source": "MISSING", "loaded": false}
		instance = doc.generate_scene(state)
	if not instance is Node3D:
		instance.queue_free()
		return {"source": "MISSING", "loaded": false}
	if _proxy_model != null and is_instance_valid(_proxy_model):
		_proxy_model.queue_free()
	_proxy_model = instance as Node3D
	_proxy_model.name = "CollectibleV1_%s_%s" % [_fighter_id, _body_variant]
	_proxy_model.visible = true
	_model_root.add_child(_proxy_model)
	_visible_skeleton = _find_skeleton(_proxy_model)
	_procedural_healthy = _visible_skeleton != null
	_using_collectible = _procedural_healthy
	_using_v16 = false
	return {
		"source": "COLLECTIBLE_V1_CANDIDATE",
		"loaded": _procedural_healthy,
		"path": model_path,
		"body_variant": _body_variant,
		"FINAL_CHARACTER_ART_PASS": false,
		"HUMAN_ART_DIRECTION_APPROVAL": false,
	}


func _mount_v16_candidate() -> Dictionary:
	_v16_body = _V16Body.create(_fighter_id, _body_variant)
	_model_root.add_child(_v16_body)
	_using_v16 = true
	_procedural_healthy = false
	_current_animation_source = "V16_REPRESENTATIVE_CHOREOGRAPHY"
	return {
		"source": "ART_DIRECTION_CANDIDATE_V1_6",
		"loaded": true,
		"path": _V16Body.presentation_path(_fighter_id, _body_variant),
		"body_variant": _body_variant,
	}


func _enforce_exactly_one_visible_body() -> void:
	## Invariant: exactly one player-facing body is visible.
	if _using_v16 and _v16_body != null and is_instance_valid(_v16_body):
		_v16_body.visible = true
		if _stylized != null and is_instance_valid(_stylized):
			_stylized.visible = false
		if _proxy_model != null and is_instance_valid(_proxy_model):
			_proxy_model.visible = false
		_loaded_model = _v16_body
		_using_stylized_fallback = false
		return
	if _procedural_healthy and _proxy_model != null and is_instance_valid(_proxy_model):
		_proxy_model.visible = true
		if _stylized != null and is_instance_valid(_stylized):
			_stylized.visible = false
			_stylized.process_mode = Node.PROCESS_MODE_DISABLED
		_loaded_model = _proxy_model
		_using_stylized_fallback = false
	elif _stylized != null and is_instance_valid(_stylized):
		_stylized.visible = true
		_stylized.process_mode = Node.PROCESS_MODE_INHERIT
		if _proxy_model != null and is_instance_valid(_proxy_model):
			_proxy_model.visible = false
			_proxy_model.process_mode = Node.PROCESS_MODE_DISABLED
		_loaded_model = _stylized
		_using_stylized_fallback = true


func _log_load_failure(reason: String) -> void:
	if _load_failure_logged:
		return
	_load_failure_logged = true
	push_warning("FighterModel3D load/visibility failure fighter=%s reason=%s gen=%d" % [
		_fighter_id, reason, _configure_generation
	])


func get_configure_generation() -> int:
	return _configure_generation


func truth_flags() -> Dictionary:
	return {
		"PROCEDURAL_CHARACTER_RUNTIME_PASS": _procedural_healthy and not _using_golden_slice,
		"PROCEDURAL_RUNTIME_ANIMATION_PASS": _procedural_healthy and has_imported_animations(),
		"FINAL_HUMAN_AUTHORED_ANIMATION_PASS": false,
		"CURRENT_MODEL_SOURCE": _current_model_source,
		"CURRENT_ANIMATION_SOURCE": get_current_animation_source(),
		"PROCEDURAL_PROXY_VISIBLE": is_procedural_proxy_visible(),
		"VISIBLE_MODEL_NODE": _loaded_model.name if _loaded_model else "",
		"VISIBLE_SKELETON_PRESENT": _visible_skeleton != null,
		"ACTIVE_ANIMATION_CLIP": get_active_animation_clip(),
		"COMPETITIVE_GAMEPLAY_ROOT_MOTION": "PHYSICS_AUTHORITATIVE",
		"VISIBLE_RUNTIME_ANIMATION_CONTROLLERS_PER_FIGHTER": 1 if _animation_controller else 0,
		"SHIPPING_MODEL_DATA_LOADED": _loaded and _current_model_source != "MISSING",
		"FINAL_CHARACTER_ART_PASS": false if _using_collectible or _using_golden_slice else _current_model_source in ["FINAL_CUSTOM", "APPROVED_VROID"],
		"HUMAN_ART_DIRECTION_APPROVAL": false,
		"STYLIZED_FALLBACK_VISIBLE": is_stylized_visible(),
	}


func set_presentation_context(context: String) -> void:
	_presentation_context = _PresentationContext.normalize_context(context)
	_select_mode = _presentation_context in [
		_PresentationContext.CTX_SELECT_CARD,
		_PresentationContext.CTX_SELECT_PREVIEW,
		_PresentationContext.CTX_SHOWCASE,
		_PresentationContext.CTX_VERSUS,
		_PresentationContext.CTX_MATCH_START,
		_PresentationContext.CTX_MOVE_PREVIEW,
		_PresentationContext.CTX_VICTORY,
	]
	_apply_context_display_contract()
	if _material_controller and _material_controller.has_method("set_presentation_context"):
		_material_controller.set_presentation_context(_presentation_context)
	_refresh_elemental_materials()
	if _proxy_model != null and is_instance_valid(_proxy_model) and not _fighter_id.is_empty():
		_Appearance.apply_to_root(_proxy_model, _fighter_id)
	_PresentationCache.register_live(self, _presentation_context, _fighter_id, _configure_generation)


func get_presentation_context() -> String:
	return _presentation_context


func set_select_mode(enabled: bool) -> void:
	if enabled:
		set_presentation_context(_PresentationContext.CTX_SELECT_PREVIEW)
	else:
		if _presentation_context in [_PresentationContext.CTX_SELECT_PREVIEW, _PresentationContext.CTX_VERSUS]:
			set_presentation_context(_PresentationContext.CTX_BATTLE)
		else:
			_select_mode = false
			_apply_context_display_contract()


func _apply_context_display_contract() -> void:
	var contract: Dictionary = _PresentationContext.display_contract(_presentation_context)
	if _display:
		var scale: Vector2 = contract.get("display_scale", DISPLAY_SCALE)
		_display.scale = scale
		_display.position = contract.get("display_offset", Vector2(0, -56))
		_display.z_index = 2
	if _viewport != null and is_instance_valid(_viewport):
		var vp_size: Vector2i = contract.get("viewport_size", VIEWPORT_SIZE)
		if vp_size != _viewport.size:
			_viewport.size = vp_size
	if _model_root != null and is_instance_valid(_model_root):
		# Canonical model root stays unit scale — camera/wrapper only.
		_model_root.scale = Vector3.ONE
	_frame_camera_for_figure()


func get_select_framing_report() -> Dictionary:
	return _last_framing_report.duplicate(true)


func context_isolation_snapshot() -> Dictionary:
	var battle: Dictionary = _PresentationContext.display_contract(_PresentationContext.CTX_BATTLE)
	var is_battle := _presentation_context in [
		_PresentationContext.CTX_BATTLE,
		_PresentationContext.CTX_BATTLE_P1,
		_PresentationContext.CTX_BATTLE_P2_CPU,
		_PresentationContext.CTX_TRAINING,
	]
	var scale_x := _display.scale.x if _display else 0.0
	var battle_scale := float(battle.get("display_scale", DISPLAY_SCALE).x)
	var cam_size := _camera.size if _camera else 0.0
	var scale_leak := is_battle and absf(scale_x) > _PresentationContext.MAX_BATTLE_DISPLAY_SCALE + 0.001
	var camera_leak := is_battle and cam_size > 0.0 and cam_size < 2.35
	var identity := _ElementalMaterial.identity_colors(_fighter_id)
	var mismatch := identity.is_empty() or str(identity.get("source", "")) != "res://data/runtime/elemental_material_language.json"
	return {
		"context": _presentation_context,
		"SELECT_SCALE_LEAK_TO_BATTLE": scale_leak,
		"SELECT_CAMERA_LEAK_TO_BATTLE": camera_leak,
		"SELECT_MATERIAL_IDENTITY_MISMATCH": mismatch,
		"display_scale": scale_x,
		"battle_scale": battle_scale,
		"camera_size": cam_size,
		"model_root_scale": _model_root.scale if _model_root else Vector3.ONE,
	}


func set_facing(direction: int) -> void:
	_logical_facing = _FacingContract.logical_facing_from_int(direction)
	if _display:
		# 2D sprite stays unflipped; 3D yaw is the presentation forward so attacks face the target.
		_display.scale.x = absf(_display.scale.x)
	_apply_presentation_yaw()


func set_attack_facing_lock(lock: Dictionary) -> void:
	_attack_lock = lock.duplicate(true)
	if lock.has("logical_facing"):
		_logical_facing = str(lock.get("logical_facing"))
	_apply_presentation_yaw()


func clear_attack_facing_lock() -> void:
	_attack_lock.clear()
	_apply_presentation_yaw()


func set_vfx_enabled(enabled: bool) -> void:
	_vfx_enabled = enabled
	if _aura_overlay:
		_aura_overlay.visible = enabled
	_refresh_elemental_materials()


func set_review_freeze_phase(phase: String) -> void:
	_review_freeze_phase = phase
	_apply_review_freeze()


func _apply_review_freeze() -> void:
	if _review_freeze_phase.is_empty() or _review_freeze_phase == "live":
		return
	var frac := 0.12
	match _review_freeze_phase:
		"anticipation":
			frac = 0.10
		"contact":
			frac = 0.42
		"hurt":
			frac = 0.58
		"follow-through":
			frac = 0.82
	if _animation_controller == null or not _animation_controller.has_method("get_animation_player"):
		return
	var player: AnimationPlayer = _animation_controller.get_animation_player()
	if player == null or not is_instance_valid(player) or player.current_animation == "":
		return
	player.seek(player.current_animation_length * frac, true)
	player.speed_scale = 0.0


func apply_hurt_reaction(reaction: Dictionary) -> void:
	if _animation_controller!=null and is_instance_valid(_animation_controller):
		_animation_controller.begin_hit_reaction(reaction)
	if reaction.has("logical_facing"):
		_logical_facing = str(reaction.get("logical_facing"))
	_apply_presentation_yaw(float(reaction.get("mesh_yaw_deg", _FacingContract.mesh_yaw_for_facing(_logical_facing))))
	if _material_controller and _material_controller.has_method("set_hit_flash"):
		_material_controller.set_hit_flash(0.55)


func _apply_presentation_yaw(override_yaw: float = INF) -> void:
	var yaw := _FacingContract.mesh_yaw_for_facing(_logical_facing)
	if override_yaw != INF:
		yaw = override_yaw
	elif not _attack_lock.is_empty() and _attack_lock.has("mesh_yaw_deg"):
		yaw = float(_attack_lock.get("mesh_yaw_deg"))
	if _animation_controller != null and is_instance_valid(_animation_controller): _animation_controller.set_visual_facing(-1 if yaw<0 else 1)
	if _loaded_model != null and is_instance_valid(_loaded_model):
		_loaded_model.rotation_degrees.y = yaw
	if _proxy_model != null and is_instance_valid(_proxy_model) and _proxy_model != _loaded_model:
		_proxy_model.rotation_degrees.y = yaw
	if _model_root != null and is_instance_valid(_model_root):
		_model_root.rotation_degrees.y = 0.0


func set_aura_level(level: int) -> void:
	_aura_level = clampi(level, 0, 4)
	_charge_level = clampf(float(level) / 4.0, 0.0, 1.0)
	_refresh_aura_overlay()
	_refresh_elemental_materials()
	if _material_controller and _material_controller.has_method("set_charge_emission"):
		var form_boost := float(_form_presentation.get("emission_strength", 0.0))
		_material_controller.set_charge_emission(float(level) * 0.35 + form_boost)

func set_empowerment_state(snapshot: Dictionary) -> void:
	if not _loaded or _visible_skeleton==null:return
	if not is_instance_valid(_body_aura):
		if not bool(snapshot.get("active",false)):return
		_body_aura=_BodyAura.new();_body_aura.name="PersistentElementalBodyAura"
		_model_root.add_child(_body_aura);_body_aura.setup(_visible_skeleton)
	_body_aura.observe(snapshot)

func get_empowerment_evidence() -> Dictionary:
	return _body_aura.evidence() if is_instance_valid(_body_aura) else {"active":false,"super_ready":false,"vertices":0}

func project_bone_to_combat_world(canonical: String) -> Vector2:
	if _visible_skeleton==null or _camera==null or _display==null:return Vector2.INF
	var index:=_visible_skeleton.find_bone(_BoneMap.resolve_on_skeleton(_visible_skeleton,canonical))
	if index<0:return Vector2.INF
	_visible_skeleton.force_update_all_bone_transforms()
	var projected:=_camera.unproject_position(_visible_skeleton.to_global(_visible_skeleton.get_bone_global_pose(index).origin))
	return _display.to_global(projected-Vector2(_viewport.size)*.5+_display.offset)


func set_aura_tier(tier: int) -> void:
	_aura_tier = clampi(tier, 0, 3)
	_refresh_aura_overlay()


func set_form_id(form_id: String, form_entry: Dictionary = {}) -> void:
	var change_rose := _fighter_id == "rosamere" and _using_collectible and not _rose_model_data.is_empty() and _rose_asset(form_id) != _rose_asset(_form_id)
	_form_id = form_id
	if change_rose:
		# Retire the previous animation, skeleton and expression controller together.
		# The visual rebind never respawns the fighter or changes its hitboxes.
		var snapshot := _rose_model_data.duplicate(true)
		configure(snapshot, _body_variant)
	if is_instance_valid(_expression_controller):_expression_controller.set_form(form_id)
	_form_presentation_8c.set_form(form_id)
	_form_presentation = form_entry.get("presentation", {})
	if _using_v16 and _v16_body != null and _v16_body.has_method("apply_story_form"):
		_v16_body.apply_story_form(form_id)
	_apply_faceless_head_presentation()
	_refresh_aura_overlay()
	if _model_root != null and is_instance_valid(_model_root):
		var body_scale := float(form_entry.get("body_scale", 1.0))
		_model_root.scale = Vector3.ONE * body_scale


func begin_form_sequence(target_id: String) -> bool:
	_transform_target_8c = target_id
	return _animation_controller != null and _animation_controller.begin_form_sequence(target_id)

func end_form_sequence() -> void:
	_transform_target_8c = ""
	if is_instance_valid(_expression_controller):_expression_controller.end_form_performance()
	_form_presentation_8c.clear_preview()
	if _animation_controller != null:_animation_controller.end_form_sequence()

func set_transform_progress(progress: float) -> void:
	if _animation_controller != null:_animation_controller.sample_form_sequence(progress)
	if not _transform_target_8c.is_empty() and _cinematic_expression.is_empty() and is_instance_valid(_expression_controller):
		_expression_controller.sample_form_performance(_transform_target_8c,progress)
	if not _transform_target_8c.is_empty():_form_presentation_8c.preview_form(_transform_target_8c,progress)
	_transform_progress = clampf(progress, 0.0, 1.0)
	if _material_controller and _material_controller.has_method("set_charge_emission"):
		var base := float(_form_presentation.get("emission_strength", 0.15))
		_material_controller.set_charge_emission(base + _transform_progress * 0.65)


func get_form_id() -> String:
	return _form_id


func get_body_scale_contract() -> Dictionary:
	var scale := 1.0
	if _model_root != null and is_instance_valid(_model_root):
		scale = _model_root.scale.x
	return {
		"form_id": _form_id,
		"body_scale": scale,
		"ascended_not_oversized": scale <= 1.05,
	}


func _apply_faceless_head_presentation() -> void:
	if not _ArtDirection.head_is_faceless():
		return
	if _face_chip:
		_face_chip.color = Color(0.85, 0.88, 0.92, 0.35)
		_face_chip.color.a = 0.35 if _procedural_healthy else 0.0
	if _expression_label:
		_expression_label.modulate.a = 0.0


func set_cinematic_expression(state: String) -> void:
	_cinematic_expression = state
	set_expression(state if not state.is_empty() else "neutral")


func set_expression(state: String) -> void:
	_expression = state
	if _expression_controller != null and is_instance_valid(_expression_controller):
		_expression_controller.set_expression(state)
	if _expression_label:
		_expression_label.text = _expression_glyph(state)
	if _face_chip:
		if _ArtDirection.head_is_faceless() and _procedural_healthy:
			_face_chip.color = Color(0.85, 0.88, 0.92, 0.35)
		else:
			_face_chip.color = _expression_color(state)
			_face_chip.color.a = 0.0 if _procedural_healthy else _face_chip.color.a
	if _expression_label:
		_expression_label.modulate.a = 0.0 if (_ArtDirection.head_is_faceless() and _procedural_healthy) else _expression_label.modulate.a
	if _stylized and _stylized.has_method("set_expression"):
		_stylized.set_expression(state)


## Wave019 move-list preview: play the same clip family used by gameplay mapping.
func play_clip(clip_name: String) -> void:
	var resolved := clip_name
	if clip_name in ["special_a", "special_b", "super", "heavy", "charge", "clash"]:
		var mid := _SignaturePresentation.move_id_for_lane(_fighter_id, clip_name)
		if not mid.is_empty():
			resolved = mid
		if clip_name == "charge":
			_charge_level = 1.0
			_refresh_elemental_materials()
		elif clip_name == "super":
			_charge_level = 1.0
			_refresh_elemental_materials()
	_play_clip(resolved)
	_apply_review_freeze()


func animate_preview(clip_name: String, t: float) -> void:
	## Wave020 CP2: Move Preview must drive the canonical GLB body, not dual-show stylized.
	_style_clip = clip_name
	_style_anim_t = t
	if _procedural_healthy and _loaded:
		if _stylized != null:
			_stylized.visible = false
		_using_stylized_fallback = false
		_play_clip(clip_name)
		return
	# Emergency only when canonical body is unavailable.
	_AssetResolver.note_emergency_fallback()
	if _stylized != null and _stylized.has_method("animate_pose"):
		_stylized.visible = true
		_using_stylized_fallback = true
		_stylized.animate_pose(clip_name, t)


func play_for_state(state: String, move: Dictionary = {}) -> void:
	if not _loaded:
		return
	var rec = get_node_or_null("/root/RuntimeFlightRecorder")
	if rec and rec.has_method("record_action"):
		rec.record_action(_fighter_id, str(move.get("move_id", state)), "FighterModel3D.play_for_state", {"state": state})
	if move.has("throw_direction"):
		_throw_dir = str(move.get("throw_direction", "forward"))
	var clip := _clip_for_state(state, str(move.get("move_id", "")))
	_play_clip(clip, state, move)
	_apply_playback_scale(clip)
	_update_expression_for_state(state)
	if state in [_FighterStates.THROW_STARTUP, _FighterStates.THROW_RELEASE]:
		_play_throw_presentation(_throw_dir)
	if state == _FighterStates.KO or str(move.get("presentation", "")) == "defeat":
		_play_defeat_presentation()
	if str(move.get("presentation", "")) == "victory":
		_play_victory_presentation()


func play_selection_focus() -> void:
	if not _loaded:
		return
	set_expression("confident")
	_play_clip("idle")
	_apply_playback_scale("idle")
	if _loaded_model:
		if _presentation_tween:
			_presentation_tween.kill()
		_presentation_tween = create_tween()
		_presentation_tween.tween_property(_loaded_model, "rotation_degrees:y", 12.0, 0.25)
		_presentation_tween.tween_property(_loaded_model, "rotation_degrees:y", -8.0, 0.35)


func play_lock_in() -> void:
	set_expression("confident")
	_play_victory_presentation()


func play_victory_presentation() -> void:
	_play_victory_presentation()


func play_defeat_presentation() -> void:
	_play_defeat_presentation()


func sample_bone_transform(canonical_bone: String) -> Transform3D:
	if _visible_skeleton == null or not is_instance_valid(_visible_skeleton):
		return Transform3D.IDENTITY
	var glb_bone := _BoneMap.resolve_on_skeleton(_visible_skeleton, canonical_bone)
	var idx := _visible_skeleton.find_bone(glb_bone)
	if idx < 0:
		return Transform3D.IDENTITY
	_visible_skeleton.force_update_bone_child_transform(idx)
	return _visible_skeleton.get_bone_global_pose(idx)


func trigger_hit_flash(intensity: float = 1.0) -> void:
	if _material_controller and _material_controller.has_method("set_hit_flash"):
		_material_controller.set_hit_flash(intensity)


func capture_viewport_image() -> Image:
	if _viewport == null or DisplayServer.get_name() == "headless":
		return null
	var tex: Texture2D = _viewport.get_texture()
	if tex == null:
		return null
	return tex.get_image()


func _resolve_and_load_model(fighter_data: Dictionary) -> Dictionary:
	_rose_model_data.clear()
	var private_art = preload("res://scripts/visual/private_battle_art.gd")
	if not private_art.requested_manifest().is_empty():
		_controls_document_8d.clear()
		var row: Dictionary = private_art.row_for(_fighter_id, _body_variant)
		var original: Node3D = private_art.import_model(row) if not row.is_empty() else null
		if original == null:
			push_error("Private original art missing or invalid for "+_fighter_id+"/"+_body_variant)
			return {"source":"PRIVATE_ORIGINAL_ART_REJECTED", "loaded":false}
		_proxy_model = original
		_proxy_model.name = "CollectibleV1_Private_%s_%s" % [_fighter_id, _body_variant]
		_model_root.add_child(_proxy_model)
		_visible_skeleton = _find_skeleton(_proxy_model)
		_procedural_healthy = _visible_skeleton != null
		_using_collectible = _procedural_healthy
		_using_v16 = false
		var private_presentation := {"source":"PRIVATE_ORIGINAL_ART_CANDIDATE", "loaded":_procedural_healthy, "body_variant":_body_variant, "model_sha256":row.model.sha256, "HUMAN_ART_APPROVED":false}
		_last_presentation = private_presentation
		return private_presentation
	## V1 owner task supersedes the earlier presentation candidate.
	var collectible := _try_load_collectible(fighter_data)
	if collectible.get("loaded", false):
		_last_presentation = collectible
		return collectible
	## Route through canonical presentation authority — reject deprecated player paths.
	if _fighter_id == "kaia-windrow":
		var golden := _try_load_golden_slice(fighter_data)
		if golden.get("loaded", false):
			_last_presentation = golden
			return golden
	if _V16Body.is_slice(_fighter_id):
		var v16_info := _mount_v16_candidate()
		_last_presentation = v16_info
		return v16_info
	var presentation: Dictionary = _AssetResolver.resolve_presentation(
		_fighter_id, _PresentationContext.resolver_context(_presentation_context), fighter_data
	)
	_last_presentation = presentation
	var explicit := str(fighter_data.get("modelPath", ""))
	if _is_approved_final_path(explicit):
		var final_info := _try_load_final_glb(fighter_data)
		if final_info.get("loaded", false):
			return final_info
	var proxy_info := _try_load_procedural_proxy(fighter_data)
	if proxy_info.get("loaded", false):
		return proxy_info
	# Do NOT load assets/characters/procedural_final as success for player builds.
	_AssetResolver.note_canonical_failure()
	return {"source": "MISSING", "loaded": false}


func get_presentation_trace() -> Dictionary:
	return _last_presentation.duplicate() if typeof(_last_presentation) == TYPE_DICTIONARY else {}


func contract_viewport_size() -> Vector2i:
	var contract: Dictionary = _PresentationContext.display_contract(_presentation_context)
	var size: Vector2i = contract.get("viewport_size", VIEWPORT_SIZE)
	if size.x < 8 or size.y < 8:
		return VIEWPORT_SIZE
	return size


func capture_portrait_image() -> Image:
	## Read the framebuffer that already rendered. Resizing here clears the portrait.
	if _viewport == null or not is_instance_valid(_viewport):
		return null
	if not viewport_pixel_read_supported():
		return null
	var tex: Texture2D = _viewport.get_texture()
	if tex == null or not tex.get_rid().is_valid() or tex.get_width() <= 0 or tex.get_height() <= 0:
		return null
	return tex.get_image()


func _is_approved_final_path(path: String) -> bool:
	if path.is_empty():
		return false
	if path.contains("procedural_final") or path.contains("procedural_proxy"):
		return false
	return path.contains("/approved/") or path.contains("/final/") or path.contains("/approved_vroid/") or path.contains("vroid")


func _try_load_procedural_proxy(fighter_data: Dictionary) -> Dictionary:
	var info: Dictionary = _AssetResolver.resolve_model_path(_fighter_id, fighter_data)
	var model_path := str(info.get("path", ""))
	if model_path.is_empty() or not ResourceLoader.exists(model_path):
		return {"source": "MISSING", "loaded": false}
	var resource := load(model_path)
	if not resource is PackedScene:
		return {"source": "MISSING", "loaded": false}
	var instance := (resource as PackedScene).instantiate()
	if not instance is Node3D:
		instance.queue_free()
		return {"source": "MISSING", "loaded": false}
	if _proxy_model != null:
		_proxy_model.queue_free()
	_proxy_model = instance as Node3D
	_proxy_model.name = "ProceduralProxy_%s" % _fighter_id
	_proxy_model.visible = true
	_model_root.add_child(_proxy_model)
	_visible_skeleton = _find_skeleton(_proxy_model)
	_procedural_healthy = _visible_skeleton != null
	return {
		"source": str(info.get("source", "PROCEDURAL_PRODUCTION_PROXY")),
		"loaded": _procedural_healthy,
		"path": model_path,
	}


func _try_load_final_glb(fighter_data: Dictionary) -> Dictionary:
	var model_path := str(fighter_data.get("modelPath", ""))
	if model_path.is_empty() or model_path.contains("/proxy/"):
		return {"source": "MISSING", "loaded": false}
	if model_path.contains("procedural_proxy"):
		return {"source": "MISSING", "loaded": false}
	if not ResourceLoader.exists(model_path):
		return {"source": "MISSING", "loaded": false}
	var resource := load(model_path)
	if not resource is PackedScene:
		return {"source": "MISSING", "loaded": false}
	var instance := (resource as PackedScene).instantiate()
	if not instance is Node3D:
		instance.queue_free()
		return {"source": "MISSING", "loaded": false}
	_proxy_model = instance as Node3D
	_proxy_model.name = "ImportedFinal_%s" % _fighter_id
	_proxy_model.visible = true
	_model_root.add_child(_proxy_model)
	_visible_skeleton = _find_skeleton(_proxy_model)
	var source := "FINAL_CUSTOM"
	if model_path.contains("vroid") or model_path.contains("/approved_vroid/"):
		source = "APPROVED_VROID"
	_procedural_healthy = _visible_skeleton != null
	return {"source": source, "loaded": _visible_skeleton != null, "path": model_path}


func _setup_procedural_runtime(fighter_data: Dictionary) -> void:
	_current_animation_source = "COLLECTIBLE_KEYPOSE_CANDIDATE" if _using_collectible else "PROCEDURAL_RUNTIME_ANIMATION"
	_animation_controller = _AnimationController.new()
	if _training_physics_clock: _animation_controller.set_training_physics_clock()
	_animation_controller.name = "FighterAnimationController"
	add_child(_animation_controller)
	_animation_controller.setup({"fighter_id": _fighter_id, "body_variant": _body_variant}, _proxy_model)
	var live_owner := get_parent()
	if live_owner != null and "state_machine" in live_owner:
		_animation_controller.bind_runtime_fighter(live_owner)
	_visible_skeleton = _animation_controller.get_skeleton() if _animation_controller.has_method("get_skeleton") else _visible_skeleton
	_form_presentation_8c.setup(live_owner,_proxy_model,_visible_skeleton)
	_form_presentation_8c.set_form(_form_id)
	if not _controls_document_8d.is_empty():
		_source_controls_8d=preload("res://scripts/visual/source_controls_8d.gd").new()
		_source_controls_8d.name="OriginalSourceControls8D"
		add_child(_source_controls_8d)
		_source_controls_8d.setup(live_owner,_proxy_model,_visible_skeleton,_animation_controller.get_animation_player(),_controls_document_8d)
	_material_controller = _MaterialController.new()
	_material_controller.name = "FighterMaterialController"
	add_child(_material_controller)
	if _material_controller.has_method("set_presentation_context"):
		_material_controller.set_presentation_context(_presentation_context)
	_material_controller.preserve_imported_materials = _using_collectible
	_material_controller.bind_model(_proxy_model, _fighter_id)
	_apply_toon_materials(_proxy_model, fighter_data)
	_refresh_elemental_materials()
	if _proxy_model != null and is_instance_valid(_proxy_model):
		_Appearance.apply_to_root(_proxy_model, _fighter_id)
	if fighter_data.has("color"):
		_material_controller.set_team_color(Color(fighter_data.get("color")))


func _apply_toon_materials(root: Node3D, fighter_data: Dictionary) -> void:
	# Candidate bodies keep KayKit silhouette but receive shared cel + elemental value groups.
	# This does not promote HUMAN_APPROVED.
	_refresh_elemental_materials()
	if _using_collectible or _using_golden_slice or _current_model_source == "GOLDEN_SLICE_CANDIDATE":
		return
	if _current_model_source in ["HUMAN_CANDIDATE", "HUMAN_APPROVED"]:
		return
	var base_color := Color(fighter_data.get("color", Color(0.85, 0.85, 0.9)))
	_apply_toon_recursive(root, base_color)


func _apply_identity_lighting() -> void:
	if _viewport == null or not is_instance_valid(_viewport):
		return
	var preview := _ElementalMaterial.is_preview_context(_presentation_context)
	var env_node := _viewport.get_node_or_null("IdentityEnvironment") as WorldEnvironment
	if env_node != null and env_node.environment != null:
		var env := env_node.environment
		if preview:
			env.ambient_light_color = Color(0.86, 0.87, 0.90)
			env.ambient_light_energy = 0.74
			env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		else:
			env.ambient_light_color = Color(0.72, 0.78, 0.92)
			env.ambient_light_energy = 1.25
			env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var key := _viewport.get_node_or_null("IdentityKeyLight") as DirectionalLight3D
	if key:
		if preview:
			key.rotation_degrees = Vector3(-24, -16, 0)
			key.light_color = Color(0.98, 0.97, 0.96)
			key.light_energy = 1.22
		else:
			key.rotation_degrees = Vector3(-38, -28, 0)
			key.light_color = Color(1.0, 0.87, 0.72)
			key.light_energy = 1.8
	var rim := _viewport.get_node_or_null("IdentityRimLight") as DirectionalLight3D
	if rim:
		var colors: Dictionary = _ElementalMaterial.identity_colors(_fighter_id)
		var rim_col: Color = colors.get("rim", Color(0.45, 0.66, 1.0))
		rim.light_color = rim_col if preview else Color(0.45, 0.66, 1.0)
		rim.light_energy = 1.35 if preview else 1.15


func _refresh_elemental_materials() -> void:
	if _using_collectible:
		return # Preserve the sculpted face, costume and form materials.
	var root := _proxy_model if _proxy_model != null else _loaded_model
	if root == null or not is_instance_valid(root):
		return
	_ElementalMaterial.apply_to_root(root, _fighter_id, _charge_level, _vfx_enabled, _presentation_context)
	_apply_identity_lighting()
	if _material_controller and _material_controller.has_method("set_charge_emission"):
		_material_controller.set_charge_emission(_charge_level * 1.4)


func _apply_toon_recursive(node: Node, base_color: Color) -> void:
	if node is MeshInstance3D:
		var mesh := node as MeshInstance3D
		var existing: Material = mesh.get_active_material(0)
		if existing != null:
			var local: Material = existing.duplicate(true)
			if local is Resource:
				(local as Resource).resource_local_to_scene = true
			if local is ShaderMaterial:
				(local as ShaderMaterial).set_shader_parameter("base_color", base_color)
				(local as ShaderMaterial).set_shader_parameter("team_tint", base_color)
			elif local is StandardMaterial3D:
				(local as StandardMaterial3D).albedo_color = base_color
			mesh.material_override = local
		else:
			var shader_res: Resource = load("res://shaders/fighter_toon.gdshader")
			if shader_res is Shader:
				var mat := ShaderMaterial.new()
				mat.resource_local_to_scene = true
				mat.shader = shader_res as Shader
				mat.set_shader_parameter("base_color", base_color)
				mat.set_shader_parameter("team_tint", base_color)
				mesh.material_override = mat
			else:
				var fallback := StandardMaterial3D.new()
				fallback.resource_local_to_scene = true
				fallback.albedo_color = base_color
				mesh.material_override = fallback
	for child in node.get_children():
		_apply_toon_recursive(child, base_color)


func _frame_camera_for_figure() -> void:
	if _camera == null:
		return
	# STOP_THE_LINE: keep Wave019 baseline camera until Slice A framing is re-enabled.
	if not _PresentationGates.dynamic_framing_enabled:
		var height := 1.0
		if _stylized and _stylized.has_method("get_height_scale"):
			height = float(_stylized.get_height_scale())
		_camera.size = (SELECT_CAMERA_SIZE if _select_mode else (2.55 + 0.35 * height))
		_camera.position = Vector3(0, 1.05 * height + 0.12, 5.0)
		_camera.look_at(Vector3(0, 1.05 * height + 0.08, 0), Vector3.UP)
		_last_framing_report = {"owner_review": "BASELINE_CAMERA", "body_coverage": 0.7}
		_fit_select_figure()
		return
	var bounds := AABB()
	if _loaded_model != null and is_instance_valid(_loaded_model):
		bounds = _SelectFraming.compute_model_bounds(_loaded_model)
	else:
		var height2 := 1.0
		if _stylized and _stylized.has_method("get_height_scale"):
			height2 = float(_stylized.get_height_scale())
		bounds = AABB(Vector3(-0.35, 0.0, -0.15), Vector3(0.7, height2 * 1.75, 0.35))
	var vfx_env := 0.14
	if not _life.is_empty():
		vfx_env = clampf(float(_life.get("aura_pulse", 1.0)) * 0.08 + 0.1, 0.1, 0.22)
	_last_framing_report = _SelectFraming.framing_for_context(_fighter_id, bounds, _presentation_context, vfx_env)
	var cam: Dictionary = _last_framing_report.get("camera_parameters", {})
	var ortho := float(cam.get("orthographic_size", SELECT_CAMERA_SIZE if _select_mode else 2.9))
	var pos_arr: Array = cam.get("position", [0.0, 1.15, 4.2])
	var look_arr: Array = cam.get("look_at", [0.0, 1.05, 0.0])
	_camera.size = ortho
	_camera.position = Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
	var look_target := Vector3(float(look_arr[0]), float(look_arr[1]), float(look_arr[2]))
	if _camera.is_inside_tree():
		_camera.look_at(look_target, Vector3.UP)
	else:
		_camera.look_at_from_position(_camera.position, look_target, Vector3.UP)
	if _loaded_model != null and is_instance_valid(_loaded_model):
		# Facing contract owns yaw. Camera lean is bounded presentation-only.
		var lean := float(cam.get("lean_offset", 0.0))
		var lean_delta := clampf(lean * 12.0, -_FacingContract.MAX_ROOT_YAW_DELTA, _FacingContract.MAX_ROOT_YAW_DELTA)
		_apply_presentation_yaw(_FacingContract.bound_root_yaw(_FacingContract.mesh_yaw_for_facing(_logical_facing), lean_delta))
	_fit_select_figure()


func _fit_select_figure() -> void:
	# Cards and the select preview must show head and feet. Battle framing stays on the stage camera.
	if _camera == null or _visible_skeleton == null:
		return
	if _presentation_context in ["BATTLE", "BATTLE_P1", "BATTLE_P2_CPU", "TRAINING"]:
		return
	var sk: Skeleton3D = _visible_skeleton
	var head := sk.find_bone("Head")
	var foot := sk.find_bone("Foot_L")
	if foot < 0:
		foot = sk.find_bone("Foot_R")
	if head < 0 or foot < 0:
		return
	sk.force_update_all_bone_transforms()
	var head_y := sk.get_bone_global_pose(head).origin.y + 0.22
	var foot_y := sk.get_bone_global_pose(foot).origin.y - 0.12
	var figure := _proxy_model if _proxy_model != null and is_instance_valid(_proxy_model) else _loaded_model
	if figure is Node3D:
		var bounds := _GeometryFit.compute_visible_aabb(figure as Node3D)
		if bounds.size.y > 0.4:
			head_y = maxf(head_y, bounds.position.y + bounds.size.y)
			foot_y = minf(foot_y, bounds.position.y)
	if head_y <= foot_y + 0.4:
		return
	var span := head_y - foot_y
	var pad := span * 0.22 + 0.08
	var mid := (head_y + foot_y) * 0.5
	# Camera3D.size is half the vertical view. Padding keeps head and feet inside the frame.
	_camera.size = maxf((span + pad * 2.0) * 0.5, 1.2)
	_camera.position = Vector3(0.0, mid, 5.6)
	var look := Vector3(0.0, mid, 0.0)
	if _camera.is_inside_tree():
		_camera.look_at(look, Vector3.UP)
	else:
		_camera.look_at_from_position(_camera.position, look, Vector3.UP)


func _build_viewport() -> void:
	if _viewport != null and is_instance_valid(_viewport) and _model_root != null and is_instance_valid(_model_root):
		return
	_viewport = SubViewport.new()
	_viewport.name = "Fighter3DViewport_%s" % str(get_instance_id())
	_viewport.size = contract_viewport_size()
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# Pixel 6a gralloc rejects some MSAA render-target formats (0x3b); keep Compatibility-safe path.
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.handle_input_locally = false
	# OWNER-REG-014: keep SubViewport on a stable root bank — parenting under CharacterBody2D
	# blanked the RT on Pixel battle while select (Control-hosted) still worked.
	var bank := _viewport_bank()
	bank.add_child(_viewport)
	_display_path = "ViewportBank+Sprite2D"

	var environment_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.78, 0.92)
	environment.ambient_light_energy = 1.25
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment_node.name = "IdentityEnvironment"
	environment_node.environment = environment
	_viewport.add_child(environment_node)

	var key_light := DirectionalLight3D.new()
	key_light.name = "IdentityKeyLight"
	key_light.rotation_degrees = Vector3(-38, -28, 0)
	key_light.light_color = Color(1.0, 0.87, 0.72)
	key_light.light_energy = 1.8
	_viewport.add_child(key_light)
	var rim_light := DirectionalLight3D.new()
	rim_light.name = "IdentityRimLight"
	rim_light.rotation_degrees = Vector3(20, 150, 0)
	rim_light.light_color = Color(0.45, 0.66, 1.0)
	rim_light.light_energy = 1.15
	_viewport.add_child(rim_light)

	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 2.9
	_camera.position = Vector3(0, 1.22, 5.0)
	_camera.current = true
	_viewport.add_child(_camera)
	# look_at requires the node to be inside the scene tree; use from-position
	# when the SubViewport bank is not yet attached (deferred add_child path).
	var look_target := Vector3(0, 1.18, 0)
	if _camera.is_inside_tree():
		_camera.look_at(look_target, Vector3.UP)
	else:
		_camera.look_at_from_position(_camera.position, look_target, Vector3.UP)

	_model_root = Node3D.new()
	_model_root.name = "ModelRoot"
	_viewport.add_child(_model_root)
	_display = Sprite2D.new()
	_display.name = "ModelDisplay"
	_display.centered = true
	_display.texture = _viewport.get_texture()
	_display.position = Vector2(0, -56)
	_display.scale = DISPLAY_SCALE
	_display.z_index = 2
	_display.visible = false
	add_child(_display)

	_aura_overlay = ColorRect.new()
	_aura_overlay.name = "AuraIdentity"
	_aura_overlay.size = Vector2(70, 90)
	_aura_overlay.position = Vector2(-35, -95)
	_aura_overlay.color = Color(1, 1, 1, 0)
	_aura_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_aura_overlay)

	_face_chip = ColorRect.new()
	_face_chip.name = "FaceChip"
	_face_chip.size = Vector2(18, 10)
	_face_chip.position = Vector2(-9, -78)
	_face_chip.color = Color(1, 0.92, 0.86, 0.0)
	_face_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_face_chip)

	_expression_label = Label.new()
	_expression_label.name = "ExpressionMark"
	_expression_label.position = Vector2(-8, -82)
	_expression_label.add_theme_font_size_override("font_size", 10)
	_expression_label.modulate = Color(1, 1, 1, 0.0)
	_expression_label.text = ""
	add_child(_expression_label)

	var proxy_label := Label.new()
	proxy_label.name = "ModelTierLabel"
	proxy_label.text = PROXY_LABEL
	proxy_label.position = Vector2(-47, -86)
	proxy_label.add_theme_font_size_override("font_size", 8)
	proxy_label.modulate = Color(0.78, 0.9, 1.0, 0.82)
	proxy_label.visible = false
	add_child(proxy_label)


static var _pending_viewport_bank: Node


func _viewport_bank() -> Node:
	if not is_inside_tree():
		return self
	var root := get_tree().root
	var bank := root.get_node_or_null("FighterViewportBank")
	if bank != null:
		_pending_viewport_bank = null
		return bank
	if _pending_viewport_bank != null and is_instance_valid(_pending_viewport_bank):
		return _pending_viewport_bank
	bank = Node.new()
	bank.name = "FighterViewportBank"
	_pending_viewport_bank = bank
	# Root is often busy during nested _ready. Share one pending bank so
	# parallel portrait bakes do not each create an orphan viewport.
	if root.is_node_ready():
		root.add_child(bank)
		_pending_viewport_bank = null
	else:
		root.add_child.call_deferred(bank)
	return bank


func _exit_tree() -> void:
	_PresentationCache.release_live(self)
	if _witness_probe_model != null and is_instance_valid(_witness_probe_model):
		_witness_probe_model.queue_free()
		_witness_probe_model = null
	# Free bank-hosted SubViewport so battle→select transitions don't leak RTs.
	if _viewport != null and is_instance_valid(_viewport):
		_viewport.queue_free()
		_viewport = null


func _retain_render_materials(node: Node, retained: Array[Material]) -> void:
	# Geometry destruction updates renderer dependencies. Keep every instance
	# material alive until the entire retiring model has released its render RIDs.
	# Mixed surface/whole-mesh overrides otherwise lose their last reference
	# while another retiring instance still refers to that RID (Godot #85817).
	if node is MeshInstance3D:
		var mesh := node as MeshInstance3D
		for material in [mesh.material_override, mesh.material_overlay]:
			if material != null: retained.append(material)
		for surface in range(mesh.get_surface_override_material_count()):
			var material := mesh.get_surface_override_material(surface)
			if material != null: retained.append(material)
	for child in node.get_children():
		_retain_render_materials(child, retained)


func _clear_model() -> void:
	if is_instance_valid(_source_controls_8d):_source_controls_8d.free()
	_source_controls_8d=null
	_controls_document_8d.clear()
	_form_presentation_8c.reset("model_clear")
	_transform_target_8c = ""
	_body_aura=null
	var retiring_materials: Array[Material] = []
	if _model_root != null and is_instance_valid(_model_root):
		_retain_render_materials(_model_root, retiring_materials)
	# Free controllers immediately so reuse cannot bind stale skeleton/materials.
	if _animation_controller != null and is_instance_valid(_animation_controller):
		_animation_controller.free()
	if _material_controller != null and is_instance_valid(_material_controller):
		_material_controller.free()
	_animation_controller = null
	_material_controller = null
	_visible_skeleton = null
	_loaded_model = null
	_proxy_model = null
	_stylized = null
	_v16_body = null
	_using_v16 = false
	_using_golden_slice = false
	_using_collectible = false
	_last_clip = ""
	_style_anim_t = 0.0
	_style_clip = "idle"
	if _model_root != null and is_instance_valid(_model_root):
		for child in _model_root.get_children():
			if is_instance_valid(child):
				child.free()
	# Hold the retiring materials past this frame so the renderer can drop the
	# mesh RIDs before the ShaderMaterial is freed (Godot #85817).
	_retired_materials.append_array(retiring_materials)
	while _retired_materials.size() > 64:
		_retired_materials.pop_front()


func _set_loaded(value: bool) -> void:
	_loaded = value
	if _display:
		# Never leave display stuck false after a successful body exists.
		_display.visible = value
		if value and _viewport != null and is_instance_valid(_viewport):
			if _display.texture == null:
				_display.texture = _viewport.get_texture()
			_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# Wave017: player builds never show MODEL tier / PROXY / DEBUG labels.
	var tier_label := get_node_or_null("ModelTierLabel") as Label
	if tier_label:
		tier_label.visible = _developer_labels_enabled()
		tier_label.text = PROXY_LABEL if _procedural_healthy else "STYLIZED FALLBACK"


func _developer_labels_enabled() -> bool:
	## On-model PROXY / tier text stays off in versus, story, and training.
	return _Appearance.developer_labels_enabled()


## Wave017 visibility invariant helper — SCENE_TREE only (not FINAL_SCREEN).
func is_visible_renderable_body() -> bool:
	if not _loaded:
		return false
	if _display == null or not is_instance_valid(_display) or not _display.visible:
		return false
	if _viewport == null or not is_instance_valid(_viewport):
		return false
	if _loaded_model == null or not is_instance_valid(_loaded_model) or not _loaded_model.visible:
		return false
	# Prefer mesh presence when procedural; stylized always has meshes under root.
	if _procedural_healthy and _visible_skeleton == null:
		return false
	if absf(_display.scale.x) < 0.05 or absf(_display.scale.y) < 0.05:
		return false
	if _display.modulate.a < 0.05:
		return false
	return true


func count_viewport_opaque_pixels() -> Dictionary:
	var out := {
		"viewport_opaque_pixels": 0,
		"viewport_total_pixels": 0,
		"viewport_image_valid": false,
		"viewport_image_unreadable": _viewport_image_unreadable,
		"viewport_evidence_source": _viewport_evidence_source,
		"display_rect": {"x": 0.0, "y": 0.0, "w": 0.0, "h": 0.0},
		"display_path": _display_path,
	}
	if _display != null and is_instance_valid(_display):
		var sz := Vector2(float(VIEWPORT_SIZE.x) * absf(_display.scale.x), float(VIEWPORT_SIZE.y) * absf(_display.scale.y))
		var top_left := _display.global_position - sz * 0.5
		out["display_rect"] = {"x": top_left.x, "y": top_left.y, "w": sz.x, "h": sz.y}
	if not viewport_pixel_read_supported():
		_mark_structural_visibility_only()
		out["viewport_image_unreadable"] = true
		out["viewport_evidence_source"] = "STRUCTURAL"
		return out
	if _viewport_image_unreadable:
		out["viewport_evidence_source"] = _viewport_evidence_source
		return out
	if _viewport == null or not is_instance_valid(_viewport):
		return out
	var tex: Texture2D = _viewport.get_texture()
	if tex == null:
		_mark_structural_visibility_only()
		out["viewport_image_unreadable"] = true
		out["viewport_evidence_source"] = "STRUCTURAL"
		return out
	# Dummy renderer can return a non-null Texture2D with an invalid RID.
	if not tex.get_rid().is_valid() or tex.get_width() <= 0 or tex.get_height() <= 0:
		_mark_structural_visibility_only()
		out["viewport_image_unreadable"] = true
		out["viewport_evidence_source"] = "STRUCTURAL"
		return out
	var img: Image = tex.get_image()
	if img == null or img.get_width() <= 0 or img.get_height() <= 0:
		_mark_structural_visibility_only()
		out["viewport_image_unreadable"] = true
		out["viewport_evidence_source"] = "STRUCTURAL"
		return out
	out["viewport_image_valid"] = true
	out["viewport_evidence_source"] = "PIXEL"
	_viewport_evidence_source = "PIXEL"
	var total := img.get_width() * img.get_height()
	var opaque := 0
	var step := 2 if total > 20000 else 1
	for y in range(0, img.get_height(), step):
		for x in range(0, img.get_width(), step):
			var c: Color = img.get_pixel(x, y)
			if c.a > FINAL_SCREEN_ALPHA_THRESHOLD and (c.r + c.g + c.b) > FINAL_SCREEN_LUMA_THRESHOLD:
				opaque += 1
	out["viewport_opaque_pixels"] = opaque * step * step
	out["viewport_total_pixels"] = total
	return out


func is_final_screen_visible_body() -> bool:
	if not is_visible_renderable_body():
		return false
	var px: Dictionary = count_viewport_opaque_pixels()
	if bool(px.get("viewport_image_unreadable", false)):
		return false
	return bool(px.get("viewport_image_valid", false)) and int(px.get("viewport_opaque_pixels", 0)) >= FINAL_SCREEN_MIN_OPAQUE_PIXELS


func classify_invisible_but_valid_failure() -> String:
	if not _loaded:
		return "NOT_LOADED"
	if _display == null or not is_instance_valid(_display):
		return "DISPLAY_NODE_MISSING"
	if not _display.visible:
		return "DISPLAY_VISIBLE_FALSE"
	if absf(_display.scale.x) < 0.05 or absf(_display.scale.y) < 0.05:
		return "ZERO_SCALE"
	if _display.modulate.a < 0.05:
		return "TRANSPARENT_MODULATE"
	if _viewport == null or not is_instance_valid(_viewport):
		return "VIEWPORT_MISSING"
	if _loaded_model == null or not is_instance_valid(_loaded_model):
		return "MODEL_MISSING"
	if not _loaded_model.visible:
		return "MODEL_VISIBLE_FALSE"
	var meshes: Dictionary = count_renderable_meshes()
	if int(meshes.get("visible_renderable_mesh_count", 0)) <= 0:
		return "ZERO_VISIBLE_MESH"
	if _display.texture == null:
		return "DISPLAY_TEXTURE_NULL"
	var px: Dictionary = count_viewport_opaque_pixels()
	if bool(px.get("viewport_image_unreadable", false)):
		return "VIEWPORT_IMAGE_UNREADABLE_NO_FINAL_SCREEN_CLAIM"
	if not bool(px.get("viewport_image_valid", false)):
		return "VIEWPORT_IMAGE_INVALID"
	if int(px.get("viewport_opaque_pixels", 0)) < FINAL_SCREEN_MIN_OPAQUE_PIXELS:
		return "STALE_OR_TRANSPARENT_SV_TEXTURE"
	return ""


func sample_material_identity() -> Dictionary:
	var colors: Array = []
	var whiteout_meshes := 0
	var mesh_count := 0
	if _loaded_model == null or not is_instance_valid(_loaded_model):
		return {"mesh_count": 0, "mean_luma": 0.0, "whiteout_meshes": 0, "material_fingerprint": ""}
	var stack: Array = [_loaded_model]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			mesh_count += 1
			var mesh := n as MeshInstance3D
			var mat: Material = mesh.get_active_material(0)
			var col := Color.WHITE
			if mat is ShaderMaterial:
				var bc = (mat as ShaderMaterial).get_shader_parameter("base_color")
				if bc is Color:
					col = bc
			elif mat is StandardMaterial3D:
				col = (mat as StandardMaterial3D).albedo_color
			colors.append(col)
			if col.r + col.g + col.b < _PresentationContext.MIN_MATERIAL_LUMA:
				whiteout_meshes += 1
		for c in n.get_children():
			stack.append(c)
	var mean_luma := 0.0
	for c in colors:
		if c is Color:
			mean_luma += (c.r + c.g + c.b) / 3.0
	if colors.size() > 0:
		mean_luma /= float(colors.size())
	var fp := "%d:%.3f:%d" % [mesh_count, mean_luma, whiteout_meshes]
	return {
		"mesh_count": mesh_count,
		"mean_luma": mean_luma,
		"whiteout_meshes": whiteout_meshes,
		"material_fingerprint": fp,
	}


func sample_scale_contract() -> Dictionary:
	var model_root_scale := Vector3.ONE
	if _model_root != null and is_instance_valid(_model_root):
		model_root_scale = _model_root.scale
	var display_scale := Vector2.ZERO
	if _display != null and is_instance_valid(_display):
		display_scale = _display.scale
	var contract: Dictionary = _PresentationContext.display_contract(_presentation_context)
	var max_scale := _PresentationContext.MAX_BATTLE_DISPLAY_SCALE
	if _presentation_context != _PresentationContext.CTX_BATTLE and _presentation_context != _PresentationContext.CTX_BATTLE_P1 and _presentation_context != _PresentationContext.CTX_BATTLE_P2_CPU and _presentation_context != _PresentationContext.CTX_TRAINING:
		max_scale = _PresentationContext.MAX_PREVIEW_DISPLAY_SCALE
	var overscale := absf(display_scale.x) > max_scale or absf(display_scale.y) > max_scale
	var root_scaled := model_root_scale != Vector3.ONE
	return {
		"presentation_context": _presentation_context,
		"model_root_scale": {"x": model_root_scale.x, "y": model_root_scale.y, "z": model_root_scale.z},
		"display_scale": {"x": display_scale.x, "y": display_scale.y},
		"model_root_scale_violation": root_scaled,
		"display_overscale": overscale,
		"scale_contract_pass": not root_scaled and not overscale,
	}


func get_final_screen_visibility_witness() -> Dictionary:
	var scene_vis := is_visible_renderable_body()
	var px: Dictionary = count_viewport_opaque_pixels()
	var final_vis := false
	if scene_vis and not bool(px.get("viewport_image_unreadable", false)):
		final_vis = bool(px.get("viewport_image_valid", false)) and int(px.get("viewport_opaque_pixels", 0)) >= FINAL_SCREEN_MIN_OPAQUE_PIXELS
	var fail := "" if final_vis else classify_invisible_but_valid_failure()
	var meshes: Dictionary = count_renderable_meshes()
	var mat_id: Dictionary = sample_material_identity()
	var scale_c: Dictionary = sample_scale_contract()
	_last_witness = {
		"fighter_id": _fighter_id,
		"presentation_context": _presentation_context,
		"SCENE_TREE_VISIBLE": scene_vis,
		"FINAL_SCREEN_VISIBLE": final_vis,
		"FINAL_SCREEN_WITNESS_AVAILABLE": not bool(px.get("viewport_image_unreadable", false)),
		"FINAL_SCREEN_BODY_PRESENT_PASS": scene_vis and int(meshes.get("visible_renderable_mesh_count", 0)) > 0,
		"FINAL_SCREEN_IDENTITY_MATCH_PASS": _fighter_id != "" and _procedural_healthy,
		"FINAL_SCREEN_MATERIAL_IDENTITY_PASS": int(mat_id.get("whiteout_meshes", 0)) == 0 and float(mat_id.get("mean_luma", 0.0)) >= _PresentationContext.MIN_MATERIAL_LUMA,
		"FINAL_SCREEN_SCALE_CONTRACT_PASS": bool(scale_c.get("scale_contract_pass", false)),
		"material_identity": mat_id,
		"scale_contract": scale_c,
		"viewport_opaque_pixels": int(px.get("viewport_opaque_pixels", 0)),
		"viewport_total_pixels": int(px.get("viewport_total_pixels", 0)),
		"viewport_image_valid": bool(px.get("viewport_image_valid", false)),
		"display_rect": px.get("display_rect", {}),
		"display_path": _display_path,
		"display_visible": _display != null and is_instance_valid(_display) and _display.visible,
		"display_scale": {"x": _display.scale.x if _display else 0.0, "y": _display.scale.y if _display else 0.0},
		"display_modulate_a": _display.modulate.a if _display else 0.0,
		"viewport_size": {"w": VIEWPORT_SIZE.x, "h": VIEWPORT_SIZE.y},
		"render_target_update_mode": int(_viewport.render_target_update_mode) if _viewport else -1,
		"transparent_bg": bool(_viewport.transparent_bg) if _viewport else false,
		"model_source": _current_model_source,
		"visible_renderable_mesh_count": int(meshes.get("visible_renderable_mesh_count", 0)),
		"renderable_mesh_count": int(meshes.get("renderable_mesh_count", 0)),
		"viewport_rebuild_count": _viewport_rebuild_count,
		"final_screen_heal_attempts": _final_screen_heal_attempts,
		"invisible_failure_class": fail,
		"select_mode": _select_mode,
		"configure_generation": _configure_generation,
		"witness_non_invasive": true,
	}
	return _last_witness.duplicate(true)


func refresh_viewport_texture(force: bool = false) -> void:
	## Wave020: rebind SubViewport → Sprite2D; reparent SV onto bank if needed.
	if _viewport == null or not is_instance_valid(_viewport):
		_build_viewport()
	if _display == null or not is_instance_valid(_display):
		return
	if _viewport.get_parent() == self and is_inside_tree():
		var bank := _viewport_bank()
		if bank != self:
			remove_child(_viewport)
			bank.add_child(_viewport)
	var vp_size := contract_viewport_size()
	if _viewport.size != vp_size:
		_viewport.size = vp_size
	var tex := _viewport.get_texture()
	if force or _display.texture == null or _display.texture != tex:
		_display.texture = tex
	if force:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_display.visible = _loaded
	_display.z_index = 2


func heal_visibility_if_needed() -> bool:
	## Rebind display texture / force viewport update after bg/fg or SubViewport loss.
	var was_ok := is_visible_renderable_body()
	if _viewport == null or not is_instance_valid(_viewport):
		_build_viewport()
	if _display == null or not is_instance_valid(_display):
		return false
	refresh_viewport_texture(true)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_enforce_exactly_one_visible_body()
	var recovered := false
	if _loaded_model != null and is_instance_valid(_loaded_model):
		_loaded_model.visible = true
		_display.visible = true
		_display.modulate = Color(1, 1, 1, 1)
		if absf(_display.scale.x) < 0.05 or absf(_display.scale.y) < 0.05:
			_display.scale = SELECT_DISPLAY_SCALE if _select_mode else DISPLAY_SCALE
		_loaded = true
		recovered = true
	elif _stylized != null and is_instance_valid(_stylized):
		_stylized.visible = true
		_loaded_model = _stylized
		_using_stylized_fallback = true
		_display.visible = true
		_loaded = true
		_log_load_failure("healed_via_stylized_fallback")
		recovered = true
	if recovered and not was_ok and is_visible_renderable_body():
		var telem = get_node_or_null("/root/Wave018VisibilityTelemetry")
		if telem != null and telem.has_method("record_fallback_recovery"):
			telem.record_fallback_recovery("heal_visibility_if_needed", _fighter_id)
	return recovered


func heal_final_screen_visibility_if_needed() -> bool:
	if _viewport_image_unreadable:
		return false
	_final_screen_heal_attempts += 1
	heal_visibility_if_needed()
	refresh_viewport_texture(true)
	if is_final_screen_visible_body():
		return true
	# Wave020 isolation: never mutate live materials for heal — rebind viewport only.
	refresh_viewport_texture(true)
	return is_final_screen_visible_body()


func _deferred_finalize_display() -> void:
	if not is_inside_tree():
		return
	refresh_viewport_texture(true)
	if _display != null and is_instance_valid(_display):
		_display.visible = _loaded
		_display.z_index = 2
	if _loaded and not _viewport_image_unreadable and not is_final_screen_visible_body():
		heal_final_screen_visibility_if_needed()


func _force_standard_materials(node: Node, base_color: Color) -> void:
	if node is MeshInstance3D:
		var mesh := node as MeshInstance3D
		mesh.visible = true
		var mat := StandardMaterial3D.new()
		mat.albedo_color = base_color
		mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		mesh.material_override = mat
	for child in node.get_children():
		_force_standard_materials(child, base_color)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found:
			return found
	return null


func _clip_for_state(state: String, move_id: String) -> String:
	var resolved: Dictionary = _MoveResolver.resolve_clip(state, move_id, _loaded_clip_dict())
	var clip := str(resolved.get("clip", ""))
	if clip.is_empty():
		clip = str(resolved.get("requested", "idle"))
	return clip


func _loaded_clip_dict() -> Dictionary:
	var clips := {}
	if _animation_controller and _animation_controller.has_method("get_loaded_clip_names"):
		for clip in _animation_controller.get_loaded_clip_names():
			clips[str(clip)] = true
	return clips


func _play_clip(requested: String, state: String = "", move: Dictionary = {}) -> void:
	if requested != _style_clip:
		_style_clip = requested
		_style_anim_t = 0.0
		_last_clip = requested
	elif requested in ["idle", "walk", "run", "fall", "shield", "aura_charge"]:
		pass
	else:
		if str(requested) != _last_clip:
			_style_anim_t = 0.0
			_last_clip = requested

	if _using_v16 and _v16_body != null and is_instance_valid(_v16_body) and _v16_body.has_method("animate_pose"):
		_v16_body.animate_pose(_style_clip, _style_anim_t)
		_last_clip = requested
		_current_animation_source = "V16_REPRESENTATIVE_CHOREOGRAPHY"
		return
	if _procedural_healthy and _animation_controller != null and is_instance_valid(_animation_controller):
		var move_copy := move.duplicate() if not move.is_empty() else {}
		if state.is_empty():
			move_copy["move_id"] = requested
		var play_state := state
		var standalone_preview := false
		if play_state.is_empty():
			if requested in [_FighterStates.VICTORY, _FighterStates.DEFEAT]:
				# These existing body performances have no MoveRunner clock.
				# Routing them as attacks froze manual playback at frame zero.
				play_state = requested
			elif requested in ["idle", "walk", "run", "fall", "shield", "aura_charge"]:
				# Keep the existing state-to-clip authority, including idle guard
				# and form selection. These states already use the visual clock.
				play_state = _FighterStates.SHIELD_HOLD if requested == "shield" else requested
			else:
				play_state = _FighterStates.ATTACK_STARTUP
				standalone_preview = true
		if _animation_controller.has_method("play_for_state"):
			# An explicit clip request is presentation-owned. Routing it as a
			# gameplay attack stalled its manual player without a MoveRunner;
			# routing charge/walk as IDLE discarded the requested body action.
			# Real Fighter state calls keep their resolved gameplay clock.
			_animation_controller.play_for_state(play_state, move_copy, standalone_preview)
		_last_clip = _animation_controller.get_active_clip() if _animation_controller.has_method("get_active_clip") else requested
	elif _stylized != null and is_instance_valid(_stylized) and _stylized.has_method("animate_pose"):
		_stylized.animate_pose(_style_clip, _style_anim_t)


func _apply_playback_scale(clip: String) -> void:
	if _life.is_empty():
		_style_speed = 1.0
		return
	var scale := 1.0
	if clip in ["idle", "shield"]:
		scale = float(_life.get("idle_speed", 1.0))
	elif clip in ["walk", "run", "dash"]:
		scale = float(_life.get("run_speed", 1.0))
	elif clip in ["jab_1", "jab_2", "heavy_attack", "special", "aura_burst", "throw_forward", "throw_back", "throw_up", "throw_down"]:
		scale = float(_life.get("attack_speed", 1.0))
	if _using_collectible:
		scale = 1.0 # Exported move clips use the gameplay frame clock.
	_style_speed = scale
	if _animation_controller != null and is_instance_valid(_animation_controller) and _animation_controller.has_method("get_animation_player"):
		var player: AnimationPlayer = _animation_controller.get_animation_player()
		if player != null and is_instance_valid(player):
			player.speed_scale = scale


func _update_expression_for_state(state: String) -> void:
	if not _cinematic_expression.is_empty():
		set_expression(_cinematic_expression)
		return
	if state in [_FighterStates.AURA_CHARGE, _FighterStates.AURA_READY]:
		set_expression(str(_life.get("expression_charge", "charging")))
	elif state in [_FighterStates.HURT_LIGHT, _FighterStates.HURT_HEAVY, _FighterStates.HITSTUN, _FighterStates.LAUNCHED]:
		set_expression(str(_life.get("expression_hurt", "hurt")))
	elif state == _FighterStates.KO:
		set_expression("defeat")
	elif state == _FighterStates.SHIELD_BREAK:
		set_expression("shock")
	elif state in [_FighterStates.ATTACK_STARTUP, _FighterStates.SPECIAL_STARTUP, _FighterStates.THROW_STARTUP]:
		set_expression("battle_intent")
	elif state in [_FighterStates.ATTACK_ACTIVE, _FighterStates.SPECIAL_ACTIVE, _FighterStates.THROW_RELEASE]:
		set_expression("attack_effort")
	elif state in [_FighterStates.IDLE, _FighterStates.WALK]:
		set_expression("neutral" if _using_collectible else str(_life.get("expression_idle", "neutral")))


func _refresh_aura_overlay() -> void:
	if _using_collectible and _aura_overlay != null:
		_aura_overlay.visible = false # Elemental gameplay VFX replace the old rectangular body overlay.
		return
	if _aura_overlay != null:
		_aura_overlay.visible = true
	if _aura_overlay == null:
		return
	var tier_alpha := clampf(0.08 + float(_aura_tier) * 0.12, 0.08, 0.48)
	if _aura_level <= 0 and _aura_tier <= 0 and _form_presentation.is_empty():
		_aura_overlay.color.a = 0.0
		return
	var shape := str(_form_presentation.get("aura_shape", _life.get("aura_shape", "orb")))
	var pulse := float(_life.get("aura_pulse", 1.0))
	var form_boost := float(_form_presentation.get("emission_strength", 0.0))
	var alpha := clampf(0.12 + float(_aura_level) * 0.1 * pulse + tier_alpha + form_boost * 0.25, 0.12, 0.65)
	match shape:
		"tongues":
			_aura_overlay.color = Color(1.0, 0.35, 0.1, alpha)
		"rings":
			_aura_overlay.color = Color(0.55, 0.6, 0.7, alpha)
		"arcs":
			_aura_overlay.color = Color(0.95, 0.9, 0.2, alpha)
		"ribbons":
			_aura_overlay.color = Color(0.55, 0.85, 1.0, alpha)
		"crystals":
			_aura_overlay.color = Color(0.7, 0.9, 1.0, alpha)
		"orbit":
			_aura_overlay.color = Color(0.7, 0.55, 1.0, alpha)
		"smoke":
			_aura_overlay.color = Color(0.35, 0.2, 0.55, alpha)
		_:
			_aura_overlay.color = Color(1, 1, 1, alpha)
	match shape:
		"rings":
			_aura_overlay.size = Vector2(78, 78)
			_aura_overlay.position = Vector2(-39, -90)
		"arcs":
			_aura_overlay.size = Vector2(54, 96)
			_aura_overlay.position = Vector2(-27, -98)
		"ribbons":
			_aura_overlay.size = Vector2(40, 110)
			_aura_overlay.position = Vector2(-20, -108)
		"crystals":
			_aura_overlay.size = Vector2(48, 88)
			_aura_overlay.position = Vector2(-24, -95)
		"orbit":
			_aura_overlay.size = Vector2(88, 66)
			_aura_overlay.position = Vector2(-44, -86)
		"smoke":
			_aura_overlay.size = Vector2(72, 100)
			_aura_overlay.position = Vector2(-36, -100)
		_:
			_aura_overlay.size = Vector2(70, 90)
			_aura_overlay.position = Vector2(-35, -95)


func _play_throw_presentation(direction: String) -> void:
	if _loaded_model == null:
		return
	if _presentation_tween:
		_presentation_tween.kill()
	_presentation_tween = create_tween()
	var style := str(_life.get("throw_style", "blast"))
	var start_rot := _loaded_model.rotation_degrees
	var start_pos := _loaded_model.position
	match direction:
		"back":
			_presentation_tween.tween_property(_loaded_model, "rotation_degrees:y", start_rot.y + 70.0, 0.12)
			_presentation_tween.tween_property(_loaded_model, "position:z", start_pos.z - 0.15, 0.1)
		"up":
			_presentation_tween.tween_property(_loaded_model, "position:y", start_pos.y + 0.28, 0.12)
			_presentation_tween.tween_property(_loaded_model, "rotation_degrees:x", start_rot.x - 18.0, 0.12)
		"down":
			_presentation_tween.tween_property(_loaded_model, "position:y", start_pos.y - 0.2, 0.1)
			_presentation_tween.tween_property(_loaded_model, "rotation_degrees:x", start_rot.x + 22.0, 0.1)
		_:
			var yaw := 12.0 if style != "pin" else 8.0
			var bound := _FacingContract.bound_root_yaw(start_rot.y, -yaw)
			_presentation_tween.tween_property(_loaded_model, "rotation_degrees:y", bound, 0.1)
			_presentation_tween.tween_property(_loaded_model, "position:z", start_pos.z + 0.2, 0.1)
	_presentation_tween.tween_property(_loaded_model, "rotation_degrees", start_rot, 0.18)
	_presentation_tween.parallel().tween_property(_loaded_model, "position", start_pos, 0.18)


func _play_victory_presentation() -> void:
	set_expression("victory")
	_play_clip("victory")
	if _loaded_model == null:
		return
	if _presentation_tween:
		_presentation_tween.kill()
	_presentation_tween = create_tween()
	var pose := str(_life.get("victory_pose", "proud_fist"))
	match pose:
		"fist_heart":
			_presentation_tween.tween_property(_loaded_model, "rotation_degrees:x", -8.0, 0.18)
			_presentation_tween.tween_property(_loaded_model, "position:y", 0.04, 0.18)
		"snap_spin":
			_presentation_tween.tween_property(_loaded_model, "rotation_degrees:y", 360.0, 0.35)
			_presentation_tween.tween_property(_loaded_model, "position:y", 0.16, 0.2)
		"lifted_arms":
			_presentation_tween.tween_property(_loaded_model, "position:y", 0.22, 0.2)
			_presentation_tween.tween_property(_loaded_model, "rotation_degrees:x", -12.0, 0.2)
		"subtle_nod":
			_presentation_tween.tween_property(_loaded_model, "rotation_degrees:x", 10.0, 0.15)
			_presentation_tween.tween_property(_loaded_model, "rotation_degrees:x", 0.0, 0.2)
		"arms_open":
			_presentation_tween.tween_property(_loaded_model, "rotation_degrees:y", 28.0, 0.22)
			_presentation_tween.tween_property(_loaded_model, "position:y", 0.1, 0.22)
		"smirk":
			_presentation_tween.tween_property(_loaded_model, "rotation_degrees:y", -22.0, 0.2)
			_presentation_tween.tween_property(_loaded_model, "position:z", 0.08, 0.2)
		_:
			_presentation_tween.tween_property(_loaded_model, "position:y", 0.12, 0.15)
			_presentation_tween.tween_property(_loaded_model, "rotation_degrees:y", 18.0, 0.2)
			_presentation_tween.tween_property(_loaded_model, "position:y", 0.0, 0.2)


func _play_defeat_presentation() -> void:
	set_expression("defeat")
	_play_clip("defeat")
	if _loaded_model == null:
		return
	if _presentation_tween:
		_presentation_tween.kill()
	_presentation_tween = create_tween()
	var pose := str(_life.get("defeat_pose", "kneel_guard"))
	match pose:
		"kneel_upright", "compose", "kneel_compose":
			_presentation_tween.tween_property(_loaded_model, "position:y", -0.12, 0.28)
			_presentation_tween.tween_property(_loaded_model, "rotation_degrees:x", 12.0, 0.28)
		"hips_annoyed":
			_presentation_tween.tween_property(_loaded_model, "rotation_degrees:z", 8.0, 0.2)
			_presentation_tween.tween_property(_loaded_model, "rotation_degrees:y", -15.0, 0.2)
		"soft_kneel":
			_presentation_tween.tween_property(_loaded_model, "position:y", -0.1, 0.3)
			_presentation_tween.tween_property(_loaded_model, "rotation_degrees:x", 16.0, 0.3)
		"fade_kneel":
			_presentation_tween.tween_property(_loaded_model, "rotation_degrees:y", 35.0, 0.3)
			_presentation_tween.tween_property(_loaded_model, "position:y", -0.1, 0.3)
		_:
			_presentation_tween.tween_property(_loaded_model, "rotation_degrees:x", 18.0, 0.25)
			_presentation_tween.tween_property(_loaded_model, "position:y", -0.08, 0.2)


func _expression_glyph(state: String) -> String:
	match state:
		"confident":
			return "∶)"
		"focused":
			return "⋯"
		"surprised":
			return "∶o"
		"strained", "charging":
			return "∶>"
		"hurt":
			return "∶("
		"victory":
			return "★"
		"defeat":
			return "…"
		_:
			return "∶|"


func _expression_color(state: String) -> Color:
	match state:
		"confident", "victory":
			return Color(1.0, 0.85, 0.35, 0.85)
		"focused", "charging":
			return Color(0.55, 0.85, 1.0, 0.8)
		"hurt", "strained":
			return Color(1.0, 0.45, 0.45, 0.85)
		"defeat":
			return Color(0.7, 0.7, 0.75, 0.7)
		_:
			return Color(1.0, 0.92, 0.86, 0.55)
