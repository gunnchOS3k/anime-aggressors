extends RefCounted
## In-engine scenery for the six shipping stages.
## Textures, shaped geometry, and glow motion sit behind the fighters.
## Collision and platform positions stay in the stage JSON.
## HUMAN_ART_APPROVED stays false. This is not final art.

const _Motion = preload("res://scripts/battle/shipping_stage_light_motion.gd")
const _MATERIAL_PATH := "res://data/runtime/shipping_stage_materials.json"

const IDS := [
	"training-grid",
	"skyline-arena",
	"neon-rooftops",
	"cascade-foundry",
	"void-pier",
	"ember-courtyard",
]

static var _textures: Dictionary = {}
static var _materials: Dictionary = {}


static func covers(stage_id: String) -> bool:
	return stage_id in IDS


static func surface_texture(stage_id: String) -> Texture2D:
	var spec := _stage_material(stage_id)
	var kind := str(spec.get("surface", ""))
	if kind == "":
		kind = "stone"
	var albedo := _albedo_color(spec.get("albedo", []))
	var rough := float(spec.get("roughness", 1.0))
	var key := "%s|%.4f|%.4f|%.4f|%.4f" % [kind, albedo.r, albedo.g, albedo.b, rough]
	if _textures.has(key):
		return _textures[key]
	var tex := ImageTexture.create_from_image(compose_platform_image(kind, albedo, rough))
	_textures[key] = tex
	return tex


static func _albedo_color(raw: Variant) -> Color:
	if raw is Array and (raw as Array).size() >= 3:
		return Color(float(raw[0]), float(raw[1]), float(raw[2]), 1.0)
	return Color(0.5, 0.5, 0.5, 1.0)


## Platform pixels. Surface picks the pattern, albedo tints it, roughness flattens it and cuts the highlight.
static func compose_platform_image(surface: String, albedo: Color, roughness: float) -> Image:
	var detail := _pattern_image(surface)
	var image := Image.create(48, 48, false, Image.FORMAT_RGBA8)
	var rough := clampf(roughness, 0.0, 1.0)
	for y in 48:
		for x in 48:
			var sample := detail.get_pixel(x, y)
			var tinted := Color(sample.r * albedo.r, sample.g * albedo.g, sample.b * albedo.b, 1.0)
			var flat := Color(albedo.r, albedo.g, albedo.b, 1.0)
			var mixed := tinted.lerp(flat, rough * 0.82)
			if rough < 0.6 and (x % 12) >= 9:
				mixed = mixed.lerp(Color(1, 1, 1, 1), (0.6 - rough) * 0.9)
			image.set_pixel(x, y, mixed)
	return image


static func install(root: Node2D, stage_id: String, theme: Dictionary, reduce_motion: bool = false) -> Node2D:
	if not covers(stage_id):
		return null
	var env := Node2D.new()
	env.name = "ShippingEnvironment"
	env.z_index = -8
	env.set_meta("HUMAN_ART_APPROVED", false)
	env.set_meta("environment_pass", "SHIPPING_AUTHORED_SCENERY")
	env.set_meta("textured", true)
	env.set_meta("light_animation", not reduce_motion)
	var spec := _stage_material(stage_id)
	env.set_meta("material_surface", str(spec.get("surface", "")))
	env.set_meta("material_roughness", float(spec.get("roughness", 1.0)))
	env.set_meta("material_albedo", spec.get("albedo", []))
	root.add_child(env)
	match stage_id:
		"skyline-arena":
			_skyline(env, theme)
		"neon-rooftops":
			_neon(env, theme)
		"cascade-foundry":
			_foundry(env, theme)
		"void-pier":
			_pier(env, theme)
		"ember-courtyard":
			_courtyard(env, theme)
		"training-grid":
			_dojo(env, theme)
	_identity(env, stage_id, theme)
	var motion := _Motion.new()
	motion.name = "LightMotion"
	env.add_child(motion)
	motion.configure(reduce_motion)
	return env


static func _stage_material(stage_id: String) -> Dictionary:
	if _materials.is_empty() and FileAccess.file_exists(_MATERIAL_PATH):
		var file := FileAccess.open(_MATERIAL_PATH, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			file.close()
			if typeof(parsed) == TYPE_DICTIONARY:
				_materials = parsed
	var stages: Variant = _materials.get("stages", {})
	if typeof(stages) == TYPE_DICTIONARY and (stages as Dictionary).has(stage_id):
		var row: Variant = (stages as Dictionary)[stage_id]
		if typeof(row) == TYPE_DICTIONARY:
			return row
	return {}


static func _identity(env: Node2D, stage_id: String, theme: Dictionary) -> void:
	var spec := _stage_material(stage_id)
	var display_name := str(spec.get("displayName", stage_id))
	var motif := str(spec.get("motif", ""))
	env.set_meta("identity_stage_id", stage_id)
	env.set_meta("identity_motif", motif)
	env.set_meta("identity_display_name", display_name)
	var plate := Label.new()
	plate.name = "IdentityPlate"
	plate.text = display_name
	plate.position = Vector2(-210, -292)
	plate.z_index = -1
	plate.add_theme_font_size_override("font_size", 32)
	plate.add_theme_color_override("font_color", Color(0.96, 0.95, 0.9, 0.94))
	env.add_child(plate)
	var trim: Color = theme.get("trim", Color(0.8, 0.8, 0.8))
	_sprite(env, "IdentityWash", "neon", Color(trim.r, trim.g, trim.b, 0.28), Rect2(-860, -318, 1720, 28), -2)
	_landmark(env, stage_id, trim)


static func _landmark(env: Node2D, stage_id: String, trim: Color) -> void:
	var ink := Color(trim.r, trim.g, trim.b, 0.9)
	match stage_id:
		"training-grid":
			# Outer silhouette. The previous notch crossed the base edge, so triangulation produced no triangles.
			_poly(env, "IdentityLandmark", ink, [
				Vector2(-760, 40), Vector2(-480, 40), Vector2(-480, -40), Vector2(-540, -40),
				Vector2(-540, -150), Vector2(-620, -170), Vector2(-700, -150), Vector2(-700, -40),
				Vector2(-760, -40),
			], -3)
		"skyline-arena":
			_poly(env, "IdentityLandmark", ink, [
				Vector2(620, 80), Vector2(668, 80), Vector2(656, -210), Vector2(644, -250), Vector2(632, -210),
			], -3)
		"neon-rooftops":
			_poly(env, "IdentityLandmark", ink, [
				Vector2(-820, -40), Vector2(-760, -110), Vector2(-700, -40), Vector2(-640, -110),
				Vector2(-580, -40), Vector2(-560, -20), Vector2(-840, -20),
			], -3)
		"cascade-foundry":
			_poly(env, "IdentityLandmark", ink, [
				Vector2(700, 120), Vector2(760, 120), Vector2(748, -80), Vector2(790, -80),
				Vector2(770, -120), Vector2(690, -120), Vector2(670, -80), Vector2(712, -80),
			], -3)
		"void-pier":
			_poly(env, "IdentityLandmark", ink, [
				Vector2(-860, 60), Vector2(-820, 60), Vector2(-834, -180), Vector2(-900, -150), Vector2(-846, -120),
			], -3)
		"ember-courtyard":
			_poly(env, "IdentityLandmark", ink, [
				Vector2(760, 20), Vector2(800, -40), Vector2(840, 20), Vector2(800, 70),
			], -3)


static func _texture(kind: String) -> Texture2D:
	if _textures.has(kind):
		return _textures[kind]
	var tex := ImageTexture.create_from_image(_pattern_image(kind))
	_textures[kind] = tex
	return tex


static func _pattern_image(kind: String) -> Image:
	var image := Image.create(48, 48, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 1, 1, 1))
	match kind:
		"brick":
			for y in 48:
				for x in 48:
					var row := int(y / 8)
					var shift := 12 if row % 2 == 0 else 0
					var mortar := (y % 8) < 1 or ((x + shift) % 24) < 1
					image.set_pixel(x, y, Color(0.55, 0.42, 0.36, 1) if mortar else Color(0.82, 0.55, 0.42, 1))
		"wood":
			for y in 48:
				for x in 48:
					var plank := int(y / 10)
					var grain := 0.78 + 0.16 * sin(float(x) * 0.7 + float(plank))
					var seam := (y % 10) == 0
					image.set_pixel(x, y, Color(0.28, 0.2, 0.16, 1) if seam else Color(0.45 * grain, 0.3 * grain, 0.22 * grain, 1))
		"water":
			for y in 48:
				for x in 48:
					var band := 0.45 + 0.25 * sin(float(y) * 0.45 + float(x) * 0.08)
					image.set_pixel(x, y, Color(0.15, 0.35 * band, 0.55 + 0.2 * band, 1))
		"stone":
			for y in 48:
				for x in 48:
					var n := sin(float(x) * 0.9) * cos(float(y) * 0.7)
					var block := (x % 16) < 1 or (y % 16) < 1
					var shade := 0.62 + n * 0.12
					image.set_pixel(x, y, Color(0.35, 0.28, 0.24, 1) if block else Color(shade, shade * 0.82, shade * 0.7, 1))
		"metal":
			for y in 48:
				for x in 48:
					var streak := 0.55 + 0.2 * sin(float(x) * 0.5)
					var rivet := (x % 16) > 13 and (y % 16) > 13
					image.set_pixel(x, y, Color(0.85, 0.9, 0.95, 1) if rivet else Color(streak, streak * 1.02, streak * 1.08, 1))
		"neon":
			for y in 48:
				for x in 48:
					var t := float(x) / 47.0
					image.set_pixel(x, y, Color(0.95, 0.2 + 0.5 * (1.0 - t), 0.85, 1))
		"window":
			for y in 48:
				for x in 48:
					var frame: bool = x < 3 or y < 3 or x > 44 or y > 44 or absi(x - 24) < 2 or absi(y - 24) < 2
					var lit := ((x / 8) + (y / 8)) % 3 != 0
					image.set_pixel(x, y, Color(0.15, 0.18, 0.22, 1) if frame else (Color(0.95, 0.9, 0.55, 1) if lit else Color(0.12, 0.2, 0.32, 1)))
		"grid":
			for y in 48:
				for x in 48:
					var line := (x % 12) == 0 or (y % 12) == 0
					image.set_pixel(x, y, Color(0.55, 0.9, 0.62, 1) if line else Color(0.16, 0.2, 0.18, 1))
		_:
			image.fill(Color(0.5, 0.5, 0.5, 1))
	return image


static func _sprite(parent: Node, node_name: String, kind: String, tint: Color, rect: Rect2, z: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = node_name
	sprite.texture = _texture(kind)
	sprite.centered = false
	sprite.position = rect.position
	sprite.scale = Vector2(rect.size.x / 48.0, rect.size.y / 48.0)
	sprite.modulate = tint
	sprite.z_index = z
	parent.add_child(sprite)
	return sprite


static func _poly(parent: Node, node_name: String, color: Color, points: Array, z: int) -> void:
	var poly := Polygon2D.new()
	poly.name = node_name
	poly.color = color
	var packed := PackedVector2Array()
	for point in points:
		packed.append(point)
	poly.polygon = packed
	poly.z_index = z
	parent.add_child(poly)


static func _skyline(env: Node2D, theme: Dictionary) -> void:
	var far := Color(0.1, 0.16, 0.28, 1)
	var near := Color(theme.platform.r, theme.platform.g, theme.platform.b, 1)
	_sprite(env, "River", "water", Color(0.35, 0.7, 1, 0.85), Rect2(-980, 250, 1960, 280), -6)
	var heights := [180, 260, 210, 320, 240, 360, 200, 300, 190, 340, 220, 280]
	for i in heights.size():
		var h: float = heights[i]
		var x := -680.0 + float(i) * 112.0
		var w := 70.0 + float(i % 3) * 10.0
		var body := far if i % 2 == 0 else near
		_poly(env, "Tower%d" % i, body, [
			Vector2(x, 250), Vector2(x + w, 250), Vector2(x + w, 250.0 - h + 28.0),
			Vector2(x + w * 0.72, 250.0 - h), Vector2(x + w * 0.28, 250.0 - h), Vector2(x, 250.0 - h + 28.0),
		], -5)
		_sprite(env, "Facade%d" % i, "window", Color(1, 1, 1, 0.9), Rect2(x + 6, 250.0 - h + 36.0, w - 12.0, h - 70.0), -4)
		if i % 3 == 0:
			_sprite(env, "GlowAntenna%d" % i, "neon", Color(theme.trim.r, theme.trim.g, theme.trim.b, 0.9), Rect2(x + w * 0.42, 250.0 - h - 28.0, 6, 28), -3)
	_poly(env, "Bridge", Color(0.2, 0.24, 0.32, 0.85), [
		Vector2(-520, 210), Vector2(520, 198), Vector2(520, 214), Vector2(-520, 226),
	], -3)
	_sprite(env, "GlowMoon", "neon", Color(0.85, 0.92, 1, 0.55), Rect2(430, -250, 72, 72), -5)


static func _neon(env: Node2D, theme: Dictionary) -> void:
	var wall := Color(0.1, 0.05, 0.14, 1)
	for i in 5:
		var x := -760.0 + float(i) * 340.0
		var h := 240.0 + float(i % 2) * 90.0
		_poly(env, "Block%d" % i, wall, [
			Vector2(x, 160), Vector2(x + 200, 160), Vector2(x + 200, 160.0 - h),
			Vector2(x + 150, 140.0 - h), Vector2(x + 40, 140.0 - h), Vector2(x, 160.0 - h),
		], -5)
		_sprite(env, "Facade%d" % i, "window", Color(1, 0.85, 1, 0.85), Rect2(x + 16, 180.0 - h, 168, h - 80), -4)
		var sign := Color(theme.trim.r, theme.trim.g, theme.trim.b, 0.95) if i % 2 == 0 else Color(0.35, 0.95, 1, 0.95)
		_sprite(env, "GlowSign%d" % i, "neon", sign, Rect2(x + 28, 90.0 - h * 0.35, 140, 22), -3)
		_sprite(env, "GlowDrop%d" % i, "neon", Color(0.4, 1, 1, 0.8) if i % 2 == 0 else sign, Rect2(x + 168, 40.0 - h * 0.2, 10, 80), -3)
		_sprite(env, "Tank%d" % i, "metal", Color(0.7, 0.55, 0.75, 1), Rect2(x + 70, 90, 48, 36), -2)
	_sprite(env, "Roofline", "metal", Color(0.35, 0.18, 0.4, 1), Rect2(-820, 150, 1640, 16), -4)


static func _foundry(env: Node2D, theme: Dictionary) -> void:
	_sprite(env, "Molten", "neon", Color(theme.trim.r, theme.trim.g * 0.4, 0.08, 0.9), Rect2(-860, 250, 1720, 80), -6)
	_sprite(env, "BrickWall", "brick", Color(0.7, 0.4, 0.28, 0.95), Rect2(-860, -160, 1720, 280), -6)
	for i in 4:
		var x := -540.0 + float(i) * 340.0
		_poly(env, "Stack%d" % i, Color(0.22, 0.12, 0.08, 1), [
			Vector2(x, 240), Vector2(x + 86, 240), Vector2(x + 74, -40), Vector2(x + 12, -40),
		], -4)
		_sprite(env, "StackSkin%d" % i, "brick", Color(0.85, 0.55, 0.35, 1), Rect2(x + 8, -20, 70, 250), -3)
		_sprite(env, "GlowBand%d" % i, "neon", Color(1, 0.45, 0.1, 0.95), Rect2(x - 4, 30, 94, 16), -2)
		_poly(env, "Cap%d" % i, Color(theme.trim.r, theme.trim.g, theme.trim.b, 0.85), [
			Vector2(x - 8, -40), Vector2(x + 94, -40), Vector2(x + 78, -70), Vector2(x + 8, -70),
		], -3)
		_sprite(env, "Gear%d" % i, "metal", Color(0.75, 0.5, 0.28, 0.95), Rect2(x + 140, 10, 64, 64), -3)
	_sprite(env, "Pipe", "metal", Color(0.55, 0.35, 0.22, 1), Rect2(-720, 110, 1440, 18), -2)
	_sprite(env, "GlowPipe", "neon", Color(1, 0.55, 0.15, 0.7), Rect2(-720, 168, 1440, 8), -2)


static func _pier(env: Node2D, theme: Dictionary) -> void:
	_sprite(env, "Water", "water", Color(0.45, 0.4, 1, 0.75), Rect2(-980, 250, 1960, 300), -6)
	for i in 4:
		_sprite(env, "GlowWave%d" % i, "water", Color(0.7, 0.55, 1, 0.35), Rect2(-900, 270 + i * 36, 1800, 8), -5)
	_sprite(env, "GlowMoon", "neon", Color(0.75, 0.7, 1, 0.6), Rect2(-470, -240, 90, 90), -5)
	for i in 12:
		_sprite(env, "Star%d" % i, "neon", Color(0.9, 0.9, 1, 0.7), Rect2(-560.0 + float(i) * 96.0, -280.0 + float(i % 3) * 36.0, 4, 4), -4)
	_poly(env, "CliffL", Color(0.08, 0.06, 0.14, 1), [
		Vector2(-980, 260), Vector2(-620, 260), Vector2(-700, -80), Vector2(-980, -160),
	], -5)
	_poly(env, "CliffR", Color(0.07, 0.05, 0.12, 1), [
		Vector2(620, 260), Vector2(980, 260), Vector2(980, -140), Vector2(700, -40),
	], -5)
	for i in 7:
		var x := -540.0 + float(i) * 180.0
		_sprite(env, "Post%d" % i, "wood", Color(0.7, 0.6, 0.8, 1), Rect2(x, 70, 18, 240), -3)
		_sprite(env, "GlowCap%d" % i, "neon", Color(theme.trim.r, theme.trim.g, theme.trim.b, 0.8), Rect2(x - 8, 62, 34, 12), -2)
	_sprite(env, "Beam", "wood", Color(0.65, 0.55, 0.75, 1), Rect2(-640, 100, 1280, 14), -2)
	_sprite(env, "Planks", "wood", Color(0.55, 0.48, 0.7, 0.7), Rect2(-660, 210, 1320, 28), -4)
	_sprite(env, "GlowRift", "neon", Color(0.55, 0.3, 1, 0.45), Rect2(-40, -20, 80, 80), -3)


static func _courtyard(env: Node2D, theme: Dictionary) -> void:
	_sprite(env, "Wall", "stone", Color(0.85, 0.45, 0.32, 0.95), Rect2(-820, -80, 1640, 240), -5)
	_sprite(env, "Coping", "brick", Color(theme.trim.r, theme.trim.g, theme.trim.b, 0.9), Rect2(-820, -96, 1640, 18), -4)
	_poly(env, "Arch", Color(0.2, 0.08, 0.06, 0.95), [
		Vector2(-110, 160), Vector2(-110, 10), Vector2(-70, -30), Vector2(0, -58),
		Vector2(70, -30), Vector2(110, 10), Vector2(110, 160),
		Vector2(70, 160), Vector2(70, 24), Vector2(0, -16), Vector2(-70, 24), Vector2(-70, 160),
	], -3)
	for i in 8:
		var x := -560.0 + float(i) * 150.0
		_poly(env, "Lantern%d" % i, Color(theme.trim.r, theme.trim.g, theme.trim.b, 0.35), [
			Vector2(x, 8), Vector2(x + 18, -16), Vector2(x + 36, 8), Vector2(x + 18, 28),
		], -2)
		_sprite(env, "GlowLantern%d" % i, "neon", Color(1, 0.62, 0.28, 0.95), Rect2(x + 8, -8, 20, 24), -1)
		_sprite(env, "String%d" % i, "wood", Color(0.45, 0.22, 0.12, 0.9), Rect2(x + 16, -28, 140, 4), -2)
	for i in 9:
		_sprite(env, "Tile%d" % i, "stone", Color(0.9, 0.5, 0.32, 0.4), Rect2(-500.0 + float(i) * 110.0, 210, 70, 12), -4)
	_sprite(env, "GlowBrazierL", "neon", Color(1, 0.4, 0.15, 0.8), Rect2(-430, 40, 36, 28), -2)
	_sprite(env, "GlowBrazierR", "neon", Color(1, 0.45, 0.18, 0.8), Rect2(390, 40, 36, 28), -2)


static func _dojo(env: Node2D, theme: Dictionary) -> void:
	_sprite(env, "BackWall", "wood", Color(0.35, 0.45, 0.38, 0.95), Rect2(-860, -200, 1720, 320), -6)
	_sprite(env, "Floor", "grid", Color(theme.trim.r, theme.trim.g, theme.trim.b, 0.35), Rect2(-700, 40, 1400, 280), -5)
	_sprite(env, "Banner", "neon", Color(0.25, 0.7, 0.4, 0.7), Rect2(-140, -160, 280, 80), -4)
	_poly(env, "Ring", Color(theme.trim.r, theme.trim.g, theme.trim.b, 0.28), [
		Vector2(-280, 220), Vector2(-190, 160), Vector2(190, 160), Vector2(280, 220),
		Vector2(190, 280), Vector2(-190, 280),
	], -4)
	for x in [-640.0, 610.0]:
		_sprite(env, "Post%.0f" % x, "wood", Color(0.4, 0.5, 0.42, 1), Rect2(x, -30, 26, 280), -3)
		_sprite(env, "GlowCap%.0f" % x, "neon", Color(theme.trim.r, theme.trim.g, theme.trim.b, 0.75), Rect2(x - 8, -48, 42, 16), -2)
	_sprite(env, "GlowSkylight", "neon", Color(0.7, 1, 0.8, 0.35), Rect2(-180, -220, 360, 40), -3)
	_sprite(env, "Beam", "wood", Color(0.28, 0.36, 0.3, 1), Rect2(-860, -210, 1720, 22), -3)
	_sprite(env, "ScreenL", "grid", Color(0.2, 0.45, 0.32, 0.55), Rect2(-520, -120, 160, 140), -4)
	_sprite(env, "ScreenR", "grid", Color(0.2, 0.45, 0.32, 0.55), Rect2(360, -120, 160, 140), -4)
	_sprite(env, "Mat", "grid", Color(0.15, 0.35, 0.22, 0.45), Rect2(-220, 150, 440, 90), -4)
	_sprite(env, "GlowLine", "neon", Color(0.45, 0.95, 0.6, 0.55), Rect2(-640, 36, 1280, 6), -2)
