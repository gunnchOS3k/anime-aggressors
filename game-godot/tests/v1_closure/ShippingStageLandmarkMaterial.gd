extends SceneTree
## Landmark triangulation and platform pixels for the six shipping stages.
## The platform polygon is vertex-white, so its texture image is the fragment color.
## HUMAN_ART_APPROVED stays false. This does not capture the battle camera.

const Stages = preload("res://scripts/battle/shipping_stage_environment.gd")
const Builder = preload("res://scripts/battle/stage_procedural_builder.gd")

const IDS := [
	"training-grid",
	"skyline-arena",
	"neon-rooftops",
	"cascade-foundry",
	"void-pier",
	"ember-courtyard",
]

var failures: Array[String] = []


func _initialize() -> void:
	var theme := {"trim": Color(0.91, 0.45, 0.62), "platform": Color(0.2, 0.45, 0.8)}
	var materials: Dictionary = _json("res://data/runtime/shipping_stage_materials.json")
	var rows: Dictionary = materials.get("stages", {})
	var signatures: Array[Color] = []
	var good := 0
	for stage_id in IDS:
		var host := Node2D.new()
		root.add_child(host)
		var env := Stages.install(host, stage_id, theme, true)
		var landmark := host.get_node_or_null("ShippingEnvironment/IdentityLandmark") as Polygon2D
		if env == null or landmark == null:
			failures.append(stage_id + ":missing-landmark")
		else:
			var points := landmark.polygon
			var indices := Geometry2D.triangulate_polygon(points)
			var triangles := indices.size() / 3
			var expected := points.size() - 2
			if points.size() >= 3 and indices.size() == 3 * expected and triangles > 0:
				good += 1
			else:
				failures.append("%s:triangles=%s expected=%s" % [stage_id, triangles, expected])
			if stage_id == "training-grid":
				var bounds := _bounds(points)
				if bounds.position.x != -760.0 or bounds.end.x != -480.0 or bounds.position.y != -170.0 or bounds.end.y != 40.0:
					failures.append("training-grid:bounds " + str(bounds))
		host.free()
		var stage_data: Dictionary = _json("res://data/stages/%s.json" % stage_id)
		var stage := Node2D.new()
		root.add_child(stage)
		Builder.build(stage, stage_data, true)
		var deck := _deck(stage)
		var row: Dictionary = rows.get(stage_id, {})
		var albedo_raw: Array = row.get("albedo", [])
		var albedo := Color(float(albedo_raw[0]), float(albedo_raw[1]), float(albedo_raw[2]), 1.0)
		var rough := float(row.get("roughness", 1.0))
		var surface := str(row.get("surface", ""))
		if deck == null:
			failures.append(stage_id + ":missing-platform-deck")
		else:
			if not deck.color.is_equal_approx(Color(1, 1, 1, 1)):
				failures.append(stage_id + ":deck-color-hides-material")
			var rendered := (deck.texture as ImageTexture).get_image()
			var composed := Stages.compose_platform_image(surface, albedo, rough)
			for point in [Vector2i(4, 6), Vector2i(10, 14), Vector2i(22, 30)]:
				if not rendered.get_pixelv(point).is_equal_approx(composed.get_pixelv(point)):
					failures.append("%s:rendered %s != composed %s at %s" % [stage_id, rendered.get_pixelv(point), composed.get_pixelv(point), point])
			signatures.append(rendered.get_pixel(10, 14))
		_check_bodies(stage, stage_data, stage_id)
		stage.free()
	if good != 6:
		failures.append("landmarks %s/6" % good)
	for i in signatures.size():
		for j in range(i + 1, signatures.size()):
			if signatures[i].is_equal_approx(signatures[j]):
				failures.append("surface pixels match for %s and %s" % [IDS[i], IDS[j]])
	var red := Stages.compose_platform_image("grid", Color(1, 0, 0), 0.2)
	var blue := Stages.compose_platform_image("grid", Color(0, 0, 1), 0.2)
	if red.get_pixel(4, 6).is_equal_approx(blue.get_pixel(4, 6)):
		failures.append("albedo did not change platform pixels")
	var shiny := Stages.compose_platform_image("metal", Color(0.55, 0.58, 0.62), 0.05)
	var matte := Stages.compose_platform_image("metal", Color(0.55, 0.58, 0.62), 0.95)
	if shiny.get_pixel(10, 14).is_equal_approx(matte.get_pixel(10, 14)):
		failures.append("roughness did not change platform pixels")
	var grid := Stages.compose_platform_image("grid", Color(0.5, 0.5, 0.5), 0.2)
	var stone := Stages.compose_platform_image("stone", Color(0.5, 0.5, 0.5), 0.2)
	if grid.get_pixel(3, 7).is_equal_approx(stone.get_pixel(3, 7)):
		failures.append("surface did not change platform pixels")
	var line := "SHIPPING_STAGE_LANDMARK_MATERIAL " + ("PASS" if failures.is_empty() else "FAIL")
	if not failures.is_empty():
		line += " " + " | ".join(failures)
	print(line)
	quit(0 if failures.is_empty() else 1)


func _json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		failures.append("unreadable " + path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed if parsed is Dictionary else {}


func _deck(stage: Node) -> Polygon2D:
	for child in stage.get_children():
		if child is StaticBody2D:
			var deck := child.get_node_or_null("PlatformDeck") as Polygon2D
			if deck != null and deck.texture != null:
				return deck
	return null


func _bounds(points: PackedVector2Array) -> Rect2:
	var rect := Rect2(points[0], Vector2.ZERO)
	for point in points:
		rect = rect.expand(point)
	return rect


func _check_bodies(stage: Node2D, data: Dictionary, stage_id: String) -> void:
	var expected: Array[Vector2] = []
	expected.append(_body_pos(data.get("mainPlatform", {})))
	for side in data.get("sidePlatforms", []):
		expected.append(_body_pos(side))
	var found: Array[Vector2] = []
	for child in stage.get_children():
		if child is StaticBody2D:
			found.append((child as Node2D).position)
	if found.size() != expected.size():
		failures.append(stage_id + ":platform-count")
	for pos in expected:
		var hit := false
		for got in found:
			if got.distance_to(pos) < 0.1:
				hit = true
		if not hit:
			failures.append(stage_id + ":platform-moved " + str(pos))


func _body_pos(platform: Dictionary) -> Vector2:
	var height := float(platform.get("height", 40))
	return Vector2(float(platform.get("x", 0)), float(platform.get("y", 280)) + height / 2.0)
