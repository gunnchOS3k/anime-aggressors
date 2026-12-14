extends SceneTree
## Windowed captures of the six Codex Rosamere collectible GLBs.
## male/female × Familiar Rose (BASE), First Bloom, Everlasting Origin.
## Battle presentation context keeps the gameplay display scale (0.68) and battle camera.
## Turnaround yaws match accept_character_review. Expressions are the ten blend shapes.
## Form changes go through FighterModel3D.set_form_id, which swaps the visual without
## respawning a fighter. This is review material only. It does not approve artwork.
##   --shots=<absolute dir>

const MODEL := preload("res://scripts/fighters/fighter_model_3d.gd")
const FACES := [
	"battle_intent", "attack_effort", "pain", "shock", "fear",
	"grief", "determination", "victory", "defeat", "cinematic_closeup",
]
const YAWS := [
	{"name": "front", "yaw": 0.0},
	{"name": "side", "yaw": 70.0},
	{"name": "back", "yaw": 160.0},
	{"name": "three-quarter", "yaw": -45.0},
]
const PRESENTATIONS := [
	{"body": "female", "form": "BASE", "label": "female_familiar_rose"},
	{"body": "female", "form": "FIRST_BLOOM", "label": "female_first_bloom"},
	{"body": "female", "form": "EVERLASTING_ORIGIN", "label": "female_everlasting_origin"},
	{"body": "male", "form": "BASE", "label": "male_familiar_rose"},
	{"body": "male", "form": "FIRST_BLOOM", "label": "male_first_bloom"},
	{"body": "male", "form": "EVERLASTING_ORIGIN", "label": "male_everlasting_origin"},
]

var shots_dir := ""
var failures: Array = []
var written: Array = []
var fronts: Array = []


func _init() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)
		push_error(label)


func frames(n: int) -> void:
	for _i in range(n):
		await process_frame
	await RenderingServer.frame_post_draw


func _shot_window(name: String) -> void:
	var image := root.get_viewport().get_texture().get_image()
	var path := shots_dir.path_join(name + ".png")
	if image != null and image.save_png(path) == OK:
		written.append(path)
	else:
		check(false, "window_shot:" + name)


func _shot_viewport(presenter: Node, name: String) -> Image:
	var vp = presenter.get("_viewport")
	var image: Image = null
	if vp != null and vp.get_texture() != null:
		image = vp.get_texture().get_image()
	var path := shots_dir.path_join(name + "_gameplay_viewport.png")
	if image != null and image.save_png(path) == OK:
		written.append(path)
	else:
		check(false, "viewport_shot:" + name)
		image = null
	return image


func _set_yaw(presenter: Node, yaw_deg: float) -> void:
	var loaded = presenter.get("_loaded_model")
	if loaded is Node3D:
		(loaded as Node3D).rotation_degrees.y = yaw_deg


func _apply_face(presenter: Node, face: String) -> void:
	if presenter.has_method("set_cinematic_expression"):
		presenter.set_cinematic_expression(face)
	var controller = presenter.get("_expression_controller")
	if controller != null and controller.has_method("set_expression"):
		controller.set_expression(face, true)


func _mount(gs: Node, body: String, form: String) -> Node:
	var presenter := Node2D.new()
	presenter.set_script(MODEL)
	presenter.position = Vector2(640, 480)
	root.add_child(presenter)
	var data: Dictionary = gs.load_fighter("rosamere").duplicate(true)
	data["body_variant"] = body
	data["collectible_review_form"] = "BASE"
	var configured := bool(presenter.call("configure", data, body))
	check(configured, "configure:%s/%s" % [body, form])
	await frames(6)
	if form != "BASE" and presenter.has_method("set_form_id"):
		presenter.call("set_form_id", form)
		await frames(6)
	if presenter.has_method("set_presentation_context"):
		presenter.call("set_presentation_context", "BATTLE")
	await frames(4)
	var flags: Dictionary = presenter.call("truth_flags")
	check(str(flags.get("CURRENT_MODEL_SOURCE", "")) == "COLLECTIBLE_V1_CANDIDATE", "source:%s/%s" % [body, form])
	check(not bool(flags.get("STYLIZED_FALLBACK_VISIBLE", true)), "not_stylized:%s/%s" % [body, form])
	return presenter


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots_dir = arg.trim_prefix("--shots=")
	if shots_dir.is_empty() or not OS.get_user_data_dir().get_file().begins_with("aa-native-"):
		push_error("Need --shots and an aa-native- isolated profile")
		quit(2)
		return
	OS.set_environment("AA_ROSAMERE_DEV_OVERRIDE", "")
	OS.set_environment("AA_V1_ROUTE_REVIEW", "")
	OS.set_environment("AA_STEALTH_PRERELEASE", "")
	DirAccess.make_dir_recursive_absolute(shots_dir)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var gs = root.get_node("GameState")
	var router = root.get_node("SceneRouter")
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.08, 0.1, 1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var caption := Label.new()
	caption.position = Vector2(24, 24)
	caption.add_theme_font_size_override("font_size", 22)
	root.add_child(caption)

	for row in PRESENTATIONS:
		var body := str(row["body"])
		var form := str(row["form"])
		var label := str(row["label"])
		var presenter := await _mount(gs, body, form)
		caption.text = "%s  battle scale 0.68  %s" % [label, form]
		for yaw in YAWS:
			_set_yaw(presenter, float(yaw["yaw"]))
			caption.text = "%s turnaround %s" % [label, yaw["name"]]
			await frames(3)
			var front := _shot_viewport(presenter, "%s_turnaround_%s" % [label, yaw["name"]])
			await _shot_window("%s_turnaround_%s" % [label, yaw["name"]])
			if str(yaw["name"]) == "front" and front != null:
				fronts.append(front)
		_set_yaw(presenter, 0.0)
		for face in FACES:
			_apply_face(presenter, face)
			caption.text = "%s expression %s" % [label, face]
			await frames(2)
			_shot_viewport(presenter, "%s_expression_%s" % [label, face])
		if presenter.has_method("set_cinematic_expression"):
			presenter.set_cinematic_expression("")
		presenter.queue_free()
		await frames(2)

	# Transformation preview on the female body: BASE, mid blend, then each later form.
	var rose := await _mount(gs, "female", "BASE")
	caption.text = "female transformation preview BASE"
	await frames(2)
	_shot_viewport(rose, "female_transform_00_base")
	await _shot_window("female_transform_00_base")
	var sequenced := false
	if rose.has_method("begin_form_sequence"):
		sequenced = bool(rose.call("begin_form_sequence", "FIRST_BLOOM"))
	if rose.has_method("set_transform_progress"):
		rose.call("set_transform_progress", 0.5)
	caption.text = "female transformation preview progress 0.5 sequenced=%s" % sequenced
	await frames(3)
	_shot_viewport(rose, "female_transform_01_progress")
	await _shot_window("female_transform_01_progress")
	if rose.has_method("set_form_id"):
		rose.call("set_form_id", "FIRST_BLOOM")
		if rose.has_method("set_presentation_context"):
			rose.call("set_presentation_context", "BATTLE")
	caption.text = "female transformation preview FIRST_BLOOM"
	await frames(4)
	_shot_viewport(rose, "female_transform_02_first_bloom")
	await _shot_window("female_transform_02_first_bloom")
	if rose.has_method("set_form_id"):
		rose.call("set_form_id", "EVERLASTING_ORIGIN")
		if rose.has_method("set_presentation_context"):
			rose.call("set_presentation_context", "BATTLE")
	caption.text = "female transformation preview EVERLASTING_ORIGIN"
	await frames(4)
	_shot_viewport(rose, "female_transform_03_everlasting_origin")
	await _shot_window("female_transform_03_everlasting_origin")
	rose.queue_free()

	if fronts.size() == PRESENTATIONS.size():
		var sheet := Image.create(fronts[0].get_width() * fronts.size(), fronts[0].get_height(), false, fronts[0].get_format())
		sheet.fill(Color(0.07, 0.08, 0.1))
		for i in fronts.size():
			var tile: Image = fronts[i]
			if tile.get_format() != sheet.get_format():
				tile.convert(sheet.get_format())
			sheet.blit_rect(tile, Rect2i(0, 0, tile.get_width(), tile.get_height()), Vector2i(i * tile.get_width(), 0))
		var sheet_path := shots_dir.path_join("six_model_comparison_gameplay_viewport.png")
		if sheet.save_png(sheet_path) == OK:
			written.append(sheet_path)
		else:
			check(false, "comparison_sheet")
	else:
		check(false, "comparison_fronts:%d" % fronts.size())

	print("ROSAMERE_SIX_PRESENTATION ", "PASS" if failures.is_empty() else "FAIL", " written=", written.size(), " failures=", failures)
	router.quit_game(0 if failures.is_empty() else 1)
