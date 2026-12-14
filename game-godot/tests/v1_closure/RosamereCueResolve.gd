extends SceneTree

## Resolves and plays Codex's 32 Rosamere cues, and checks the exported GLB loads.
## This is a loader pass, not a human match and not art approval.

const Bank = preload("res://scripts/audio/procedural_audio_bank.gd")
const Sfx = preload("res://scripts/audio/v1_candidate_sfx.gd")
const Elemental = preload("res://scripts/audio/elemental_performance.gd")

var failures: Array = []

func _init() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)
		push_error(label)


func _collect_shapes(node: Node, into: Array, tally: Dictionary) -> void:
	if node is MeshInstance3D:
		tally["meshes"] = int(tally["meshes"]) + 1
		var mesh := (node as MeshInstance3D).mesh
		if mesh != null and mesh.has_method("get_blend_shape_count"):
			for index in mesh.get_blend_shape_count():
				var name := str(mesh.get_blend_shape_name(index))
				if name not in into:
					into.append(name)
	for child in node.get_children():
		_collect_shapes(child, into, tally)

func _run() -> void:
	var host := Node.new()
	host.name = "RoseCueHost"
	root.add_child(host)
	var collectible := [
		"light", "heavy", "block", "ko", "launch", "whiff", "select", "signature",
		"special", "super_startup", "super_impact", "transform",
		"rosamere.form.familiar_rose.in", "rosamere.form.familiar_rose.out",
		"rosamere.form.first_bloom.in", "rosamere.form.first_bloom.out",
		"rosamere.form.everlasting_origin.in", "rosamere.form.everlasting_origin.out",
	]
	var elemental := [
		"block", "charge_cancel", "charge_loop", "charge_ready", "charge_release",
		"charge_start", "charged_ambience", "heavy", "projectile_dissipate",
		"projectile_impact", "projectile_launch", "projectile_travel",
		"signature", "signature_release",
	]
	var played := 0
	for event in collectible:
		var result: Dictionary = Sfx.play_event("rosamere", event, host)
		var ok := bool(result.get("ok", false)) and bool(result.get("playing", false))
		print("ROSAMERE_AUDIO bank=collectible_v1 event=%s ok=%s playing=%s path=%s" % [event, ok, result.get("playing", false), result.get("path", "")])
		check(ok, "collectible:" + event)
		if ok:
			played += 1
	for event in elemental:
		var result2: Dictionary = Elemental.one_shot("rosamere", event, host)
		var ok2 := bool(result2.get("ok", false)) and bool(result2.get("playing", false))
		print("ROSAMERE_AUDIO bank=elemental_v1 event=%s ok=%s playing=%s path=%s" % [event, ok2, result2.get("playing", false), result2.get("path", "")])
		check(ok2, "elemental:" + event)
		if ok2:
			played += 1
	for variant in ["female", "male"]:
		for form in ["BASE", "FIRST_BLOOM", "EVERLASTING_ORIGIN"]:
			var path := "res://assets/characters/collectible_v1/rosamere/%s/%s.glb" % [variant, form]
			check(FileAccess.file_exists(path), "glb:" + path)
	var model = preload("res://scripts/fighters/fighter_model_3d.gd").new()
	host.add_child(model)
	var gs = root.get_node_or_null("/root/GameState")
	var data: Dictionary = gs.load_fighter("rosamere").duplicate() if gs != null else {"id": "rosamere"}
	data["body_variant"] = "female"
	data["collectible_review_form"] = "BASE"
	if model.has_method("configure"):
		model.configure(data)
	# The 3D viewport is attached on a deferred bank. Wait until it is in the tree.
	for _frame in range(4):
		await process_frame
	var flags: Dictionary = model.truth_flags() if model.has_method("truth_flags") else {}
	var source := str(flags.get("CURRENT_MODEL_SOURCE", ""))
	print("ROSAMERE_MODEL source=%s stylized=%s skeleton=%s" % [source, flags.get("STYLIZED_FALLBACK_VISIBLE", true), flags.get("VISIBLE_SKELETON_PRESENT", false)])
	check(source == "COLLECTIBLE_V1_CANDIDATE", "model_source")
	check(not bool(flags.get("STYLIZED_FALLBACK_VISIBLE", true)), "not_stylized")
	check(bool(flags.get("VISIBLE_SKELETON_PRESENT", false)), "skeleton")
	var shapes: Array = []
	var tally := {"meshes": 0}
	_collect_shapes(root, shapes, tally)
	print("ROSAMERE_MESH_INSTANCES ", tally["meshes"])
	var faces := [
		"battle_intent", "attack_effort", "pain", "shock", "fear",
		"grief", "determination", "victory", "defeat", "cinematic_closeup",
	]
	for face in faces:
		check(face in shapes, "shape:" + face)
	print("ROSAMERE_SHAPES count=%d names=%s" % [shapes.size(), shapes])
	print("ROSAMERE_CUE_RESOLVE %s played=%d failures=%s" % ["PASS" if failures.is_empty() else "FAIL", played, failures])
	quit(0 if failures.is_empty() else 1)
