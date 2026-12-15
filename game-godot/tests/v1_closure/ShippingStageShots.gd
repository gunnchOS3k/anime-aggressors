extends SceneTree
## Windowed stills of the six shipping stages. Review material only.
## Requires --shots=<absolute dir> and an aa-native- isolated profile.
## Does not approve art. HUMAN_ART_APPROVED stays false.

const BUILDER := preload("res://scripts/battle/stage_procedural_builder.gd")
const MODEL := preload("res://scripts/fighters/fighter_model_3d.gd")

const STAGES := [
	"training-grid",
	"skyline-arena",
	"neon-rooftops",
	"cascade-foundry",
	"void-pier",
	"ember-courtyard",
]

var shots_dir := ""
var written: Array = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots_dir = arg.trim_prefix("--shots=")
	if shots_dir.is_empty() or not OS.get_user_data_dir().get_file().begins_with("aa-native-"):
		push_error("Need --shots and an aa-native- isolated profile")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(shots_dir)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var gs = root.get_node("GameState")
	for stage_id in STAGES:
		var data: Dictionary = gs.load_stage(stage_id)
		var holder := Node2D.new()
		holder.name = "StageShot"
		root.add_child(holder)
		var stage := Node2D.new()
		stage.name = "Stage"
		holder.add_child(stage)
		BUILDER.build(stage, data, false)
		_stand_fighters(stage, data)
		var cam := Camera2D.new()
		cam.name = "ShotCamera"
		cam.position = Vector2(0, 60)
		cam.zoom = Vector2(0.82, 0.82)
		cam.enabled = true
		stage.add_child(cam)
		cam.make_current()
		var label := Label.new()
		label.text = str(data.get("displayName", stage_id))
		label.position = Vector2(24, 16)
		label.add_theme_font_size_override("font_size", 28)
		label.add_theme_color_override("font_color", Color(0.96, 0.97, 1))
		holder.add_child(label)
		for _i in 24:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_viewport().get_texture().get_image()
		var path := shots_dir.path_join(stage_id + ".png")
		if image != null and image.save_png(path) == OK:
			written.append(path)
		else:
			push_error("screenshot_failed:" + stage_id)
		holder.queue_free()
		await process_frame
	print("SHIPPING_STAGE_SHOTS written=", written.size(), " ", written)
	quit(0 if written.size() == STAGES.size() else 1)


func _stand_fighters(stage: Node2D, data: Dictionary) -> void:
	var gs = root.get_node("GameState")
	var spawns: Array = data.get("spawnPoints", [])
	var ids := ["ember-vale", "rook-ironside"]
	for i in mini(ids.size(), spawns.size()):
		var spawn: Dictionary = spawns[i]
		var model = MODEL.new()
		model.name = "ScaleFighter%d" % i
		model.position = Vector2(float(spawn.get("x", 0)), float(spawn.get("y", 200)))
		model.scale = Vector2(0.9, 0.9)
		stage.add_child(model)
		var fighter: Dictionary = gs.load_fighter(ids[i])
		if model.has_method("configure"):
			model.configure(fighter)
		if model.has_method("set_presentation_context"):
			model.set_presentation_context("BATTLE")
