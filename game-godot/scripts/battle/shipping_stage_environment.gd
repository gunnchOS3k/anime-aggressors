extends RefCounted
## Shipping-stage scenery past the sparse proxy bars.
## Procedural polygons only. This is not a human-art pass.
## HUMAN_ART_APPROVED stays false. Collision is not touched.

const IDS := [
	"training-grid",
	"skyline-arena",
	"neon-rooftops",
	"cascade-foundry",
	"void-pier",
	"ember-courtyard",
]


static func covers(stage_id: String) -> bool:
	return stage_id in IDS


static func install(root: Node2D, stage_id: String, theme: Dictionary, _reduce_motion: bool = false) -> Node2D:
	if not covers(stage_id):
		return null
	var env := Node2D.new()
	env.name = "ShippingEnvironment"
	env.z_index = -11
	env.set_meta("HUMAN_ART_APPROVED", false)
	env.set_meta("environment_pass", "SHIPPING_PROCEDURAL_DEPTH")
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
	return env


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


static func _rect(parent: Node, node_name: String, color: Color, x: float, y: float, w: float, h: float, z: int) -> void:
	_poly(parent, node_name, color, [
		Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h),
	], z)


static func _disc(parent: Node, node_name: String, color: Color, center: Vector2, radius: float, z: int) -> void:
	var points: Array = []
	for i in 12:
		var a := TAU * float(i) / 12.0
		points.append(center + Vector2(cos(a), sin(a)) * radius)
	_poly(parent, node_name, color, points, z)


static func _skyline(env: Node2D, theme: Dictionary) -> void:
	var far := Color(0.07, 0.12, 0.22, 0.95)
	var near := Color(theme.platform.r, theme.platform.g, theme.platform.b, 0.92)
	var glass := Color(theme.trim.r, theme.trim.g, theme.trim.b, 0.85)
	_rect(env, "River", Color(0.05, 0.16, 0.28, 0.55), -980, 210, 1960, 220, -6)
	var heights := [150, 220, 180, 280, 210, 320, 190, 260, 170, 300, 200, 240]
	for i in heights.size():
		var h: float = heights[i]
		var x := -620.0 + float(i) * 108.0
		var w := 62.0 + float(i % 3) * 8.0
		_rect(env, "Tower%d" % i, far if i % 2 == 0 else near, x, 240.0 - h, w, h, -4)
		var windows := 0
		var wy := 240.0 - h + 16.0
		while wy < 220.0 and windows < 8:
			_rect(env, "Win%d_%d" % [i, windows], glass, x + 10.0, wy, w - 22.0, 6.0, -3)
			wy += 22.0
			windows += 1
		if i % 4 == 0:
			_rect(env, "Antenna%d" % i, glass, x + w * 0.45, 240.0 - h - 36.0, 3.0, 36.0, -3)
	_disc(env, "Moon", Color(0.85, 0.92, 1.0, 0.35), Vector2(460, -220), 36.0, -5)


static func _neon(env: Node2D, theme: Dictionary) -> void:
	var wall := Color(0.08, 0.03, 0.12, 0.95)
	var pink := Color(theme.trim.r, theme.trim.g, theme.trim.b, 0.9)
	var cyan := Color(0.35, 0.95, 1.0, 0.8)
	for i in 5:
		var x := -700.0 + float(i) * 320.0
		var h := 220.0 + float(i % 2) * 80.0
		_rect(env, "Block%d" % i, wall, x, 80.0 - h, 180.0, h, -5)
		_rect(env, "Sign%d" % i, pink if i % 2 == 0 else cyan, x + 24.0, 40.0 - h * 0.45, 120.0, 16.0, -3)
		_rect(env, "Drop%d" % i, cyan if i % 2 == 0 else pink, x + 150.0, 20.0 - h * 0.3, 8.0, 70.0, -3)
		_rect(env, "Tank%d" % i, Color(0.16, 0.08, 0.2, 0.95), x + 70.0, 70.0, 36.0, 28.0, -2)
		_disc(env, "TankCap%d" % i, pink, Vector2(x + 88.0, 68.0), 16.0, -2)
	_rect(env, "Roofline", Color(0.12, 0.05, 0.16, 0.9), -760, 150, 1520, 18, -4)


static func _foundry(env: Node2D, theme: Dictionary) -> void:
	var iron := Color(0.22, 0.12, 0.08, 0.95)
	var heat := Color(theme.trim.r, theme.trim.g * 0.45, 0.08, 0.85)
	_rect(env, "Molten", heat, -820, 250, 1640, 70, -6)
	for i in 4:
		var x := -520.0 + float(i) * 320.0
		_rect(env, "Stack%d" % i, iron, x, -80, 70, 340, -4)
		_rect(env, "Band%d" % i, heat, x - 6, 40, 82, 12, -3)
		_rect(env, "Cap%d" % i, Color(theme.trim.r, theme.trim.g, theme.trim.b, 0.7), x - 10, -96, 90, 18, -3)
		_disc(env, "Gear%d" % i, Color(0.45, 0.28, 0.12, 0.8), Vector2(x + 160, 40), 28, -3)
	_rect(env, "Pipe", iron, -700, 120, 1400, 14, -2)
	_rect(env, "PipeLow", Color(0.3, 0.16, 0.1, 0.9), -700, 180, 1400, 10, -2)


static func _pier(env: Node2D, theme: Dictionary) -> void:
	var wood := Color(0.16, 0.12, 0.22, 0.92)
	var water := Color(theme.accent.r, theme.accent.g, theme.accent.b, 0.28)
	_rect(env, "Water", water, -980, 230, 1960, 260, -6)
	for i in 4:
		_rect(env, "Wave%d" % i, Color(0.55, 0.4, 1.0, 0.18), -900, 250 + i * 28, 1800, 6, -5)
	_disc(env, "Moon", Color(0.75, 0.7, 1.0, 0.45), Vector2(-420, -200), 48, -5)
	for i in 14:
		_disc(env, "Star%d" % i, Color(0.9, 0.9, 1.0, 0.55), Vector2(-560.0 + float(i) * 86.0, -260.0 + float(i % 3) * 40.0), 2.5, -4)
	for i in 7:
		var x := -540.0 + float(i) * 180.0
		_rect(env, "Post%d" % i, wood, x, 80, 16, 220, -3)
		_rect(env, "Cap%d" % i, Color(theme.trim.r, theme.trim.g, theme.trim.b, 0.7), x - 8, 72, 32, 10, -2)
	_rect(env, "Beam", wood, -620, 110, 1240, 8, -2)
	_rect(env, "Planks", Color(0.2, 0.16, 0.28, 0.55), -640, 200, 1280, 22, -4)


static func _courtyard(env: Node2D, theme: Dictionary) -> void:
	var stone := Color(0.28, 0.1, 0.08, 0.92)
	var ember := Color(theme.trim.r, theme.trim.g, theme.trim.b, 0.75)
	_rect(env, "Wall", stone, -760, -40, 1520, 200, -5)
	_rect(env, "Coping", ember, -760, -52, 1520, 14, -4)
	_poly(env, "Arch", Color(0.16, 0.05, 0.04, 0.9), [
		Vector2(-80, 160), Vector2(-80, 20), Vector2(0, -40), Vector2(80, 20), Vector2(80, 160),
	], -3)
	for i in 9:
		var x := -560.0 + float(i) * 140.0
		_poly(env, "Lantern%d" % i, ember, [
			Vector2(x, -10), Vector2(x + 14, -24), Vector2(x + 28, -10), Vector2(x + 14, 8),
		], -2)
		_rect(env, "String%d" % i, Color(0.4, 0.16, 0.08, 0.8), x + 12, -40, 140, 3, -2)
	for i in 8:
		_rect(env, "Tile%d" % i, Color(0.4, 0.16, 0.1, 0.35), -480.0 + float(i) * 120.0, 200, 70, 8, -4)


static func _dojo(env: Node2D, theme: Dictionary) -> void:
	var post := Color(0.12, 0.16, 0.14, 0.95)
	var mat := Color(theme.trim.r, theme.trim.g, theme.trim.b, 0.22)
	_rect(env, "BackWall", Color(0.08, 0.1, 0.09, 0.9), -820, -180, 1640, 280, -6)
	_rect(env, "Banner", Color(0.2, 0.45, 0.28, 0.55), -120, -140, 240, 70, -4)
	for i in range(-7, 8):
		_rect(env, "GridV%d" % (i + 7), mat, float(i) * 90.0, -160, 2, 420, -5)
	_poly(env, "Ring", Color(theme.trim.r, theme.trim.g, theme.trim.b, 0.28), [
		Vector2(-260, 210), Vector2(-180, 160), Vector2(180, 160), Vector2(260, 210),
		Vector2(180, 260), Vector2(-180, 260),
	], -4)
	for x in [-620.0, 600.0]:
		_rect(env, "Post%.0f" % x, post, x, -20, 22, 260, -3)
		_rect(env, "Cap%.0f" % x, Color(theme.trim.r, theme.trim.g, theme.trim.b, 0.7), x - 8, -36, 38, 16, -2)
