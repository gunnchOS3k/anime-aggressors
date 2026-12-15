extends SceneTree
## Headless contract: shipping stages gain a place layer without moving collision,
## and stick-figure rasters are not accepted as roster viewport portraits.
## HUMAN_ART_APPROVED stays false. Does not grant unlocks.

const Builder = preload("res://scripts/battle/stage_procedural_builder.gd")
const Shipping = preload("res://scripts/battle/shipping_stage_environment.gd")
const Cards = preload("res://scripts/ui/fighter_card_portrait.gd")
const Silhouette = preload("res://scripts/ui/fighter_silhouette_card.gd")
const ModelScript = preload("res://scripts/fighters/fighter_model_3d.gd")
const StagePresentation = preload("res://scripts/battle/stage_presentation.gd")

const STAGES := [
	"training-grid",
	"skyline-arena",
	"neon-rooftops",
	"cascade-foundry",
	"void-pier",
	"ember-courtyard",
]

var failures: Array = []


func _init() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)


func _run() -> void:
	var gs = root.get_node("GameState")
	check(gs.shipping_stage_ids().size() == 6, "shipping_stage_count")
	var motifs: Array = []
	for stage_id in STAGES:
		var data: Dictionary = gs.load_stage(stage_id)
		var stage := Node2D.new()
		var built: Dictionary = Builder.build(stage, data, true)
		var env := stage.get_node_or_null("ShippingEnvironment")
		check(env != null, stage_id + ":shipping_environment")
		if env != null:
			check(env.get_child_count() >= 12, stage_id + ":environment_depth")
			check(env.get_meta("HUMAN_ART_APPROVED", true) == false, stage_id + ":env_art_flag")
			check(str(env.get_meta("environment_pass", "")) == "SHIPPING_AUTHORED_SCENERY", stage_id + ":environment_pass")
			check(bool(env.get_meta("textured", false)), stage_id + ":textured")
			check(env.get_node_or_null("LightMotion") != null, stage_id + ":light_motion")
			check(str(env.get_meta("identity_stage_id", "")) == stage_id, stage_id + ":identity_stage")
			var plate := env.get_node_or_null("IdentityPlate")
			check(plate is Label and str((plate as Label).text) == str(env.get_meta("identity_display_name", "")), stage_id + ":identity_plate")
			check(env.get_node_or_null("IdentityLandmark") is Polygon2D, stage_id + ":identity_landmark")
			check(str(env.get_meta("identity_motif", "")) != "", stage_id + ":identity_motif")
			var textured := false
			for child in env.get_children():
				if child is Sprite2D and (child as Sprite2D).texture != null:
					textured = true
			check(textured, stage_id + ":sprite_texture")
		_check_platforms(stage, data, stage_id)
		var card: Dictionary = StagePresentation.card_for_stage(stage_id, data)
		check(card.get("HUMAN_ART_APPROVED", true) == false, stage_id + ":presentation_art_false")
		if env != null:
			check(str(env.get_meta("identity_display_name", "")) == str(card.get("display_name", "")), stage_id + ":identity_name")
			var motif := str(env.get_meta("identity_motif", ""))
			check(not motifs.has(motif), stage_id + ":motif_unique")
			motifs.append(motif)
		check(str(built.get("stage_id", "")) == stage_id, stage_id + ":built_id")
		stage.free()
	check(Shipping.covers("skyline-arena") and not Shipping.covers("titans-divide"), "shipping_cover_filter")
	var stick: Image = Silhouette.raster_fallback("ember-vale", Color(1, 0.4, 0.2), Color(1, 0.8, 0.2))
	check(stick.get_width() < 128, "stick_fallback_is_small")
	check(not Cards.figure_image_accepted(stick), "stick_fallback_rejected")
	check(not Cards.figure_image_accepted(null), "empty_portrait_rejected")
	var portrait := Image.create(192, 240, false, Image.FORMAT_RGBA8)
	portrait.fill(Color(0, 0, 0, 0))
	for y in range(40, 200):
		for x in range(70, 130):
			portrait.set_pixel(x, y, Color(0.75, 0.45, 0.3, 1))
	check(Cards.figure_image_accepted(portrait), "viewport_portrait_accepted")
	var holder := Node.new()
	root.add_child(holder)
	var model = ModelScript.new()
	holder.add_child(model)
	model.set_presentation_context("SELECT_CARD")
	check(model.contract_viewport_size() == Vector2i(192, 240), "select_card_viewport")
	holder.free()
	var line := "SHIPPING_PORTRAIT_STAGE " + ("PASS" if failures.is_empty() else "FAIL")
	line += " checks_failed=" + str(failures.size())
	if not failures.is_empty():
		line += " " + str(failures)
	print(line)
	quit(0 if failures.is_empty() else 1)


func _check_platforms(stage: Node2D, data: Dictionary, stage_id: String) -> void:
	var expected: Array = []
	var main: Dictionary = data.get("mainPlatform", {})
	expected.append(_body_pos(main))
	for side in data.get("sidePlatforms", []):
		expected.append(_body_pos(side))
	var found: Array = []
	for child in stage.get_children():
		if child is StaticBody2D:
			found.append((child as Node2D).position)
	check(found.size() == expected.size(), stage_id + ":body_count")
	for pos in expected:
		var hit := false
		for got in found:
			if got.distance_to(pos) < 0.1:
				hit = true
		check(hit, stage_id + ":platform_at_" + str(pos))


func _body_pos(platform: Dictionary) -> Vector2:
	var h := float(platform.get("height", 40))
	return Vector2(float(platform.get("x", 0)), float(platform.get("y", 280)) + h / 2.0)
