extends SceneTree
## Yin, Yang, and Rosamere tiles use their canonical palettes, not one shared fallback.
## Original Spectrum and Living Legends do not change these identity colors.
## HUMAN_ART_APPROVED stays false.

const Elemental = preload("res://scripts/visual/elemental_material_contract.gd")
const Appearance = preload("res://scripts/visual/appearance_collection.gd")

var failures: Array = []


func _init() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)


func near(color: Color, r: float, g: float, b: float, label: String) -> void:
	var err := absf(color.r - r) + absf(color.g - g) + absf(color.b - b)
	check(err < 0.02, label)


func _apart(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


func _run() -> void:
	var yin: Dictionary = Elemental.identity_colors("yin")
	var yang: Dictionary = Elemental.identity_colors("yang")
	var rose: Dictionary = Elemental.identity_colors("rosamere")
	near(yin.tile_primary, 0.039216, 0.039216, 0.05098, "yin_primary_obsidian")
	near(yin.tile_accent, 0.968627, 0.952941, 0.909804, "yin_seed_white")
	near(yin.tile_depth, 0.164706, 0.164706, 0.196078, "yin_charcoal_depth")
	near(yang.tile_primary, 0.968627, 0.952941, 0.909804, "yang_pearlescent")
	near(yang.tile_accent, 0.039216, 0.039216, 0.05098, "yang_black_seed")
	near(yang.tile_depth, 0.784314, 0.803922, 0.839216, "yang_silver_depth")
	near(rose.tile_primary, 0.956863, 0.654902, 0.764706, "rosamere_rose")
	near(rose.tile_depth, 0.97, 0.36, 0.62, "rosamere_magenta")
	near(rose.tile_accent, 1.0, 0.901961, 0.945098, "rosamere_dawn_rim")
	check(float(yin.tile_plate_alpha) > 0.9, "yin_plate_not_neutral_wash")
	check(float(yang.tile_plate_alpha) > 0.9, "yang_plate_not_neutral_wash")
	check(float(rose.tile_plate_alpha) > 0.9, "rose_plate_not_neutral_wash")
	var fallback := Color(0.18, 0.12, 0.14)
	var yin_primary: Color = yin.tile_primary
	var yang_primary: Color = yang.tile_primary
	var rose_primary: Color = rose.tile_primary
	check(not yin_primary.is_equal_approx(fallback) and _apart(yin_primary, fallback) > 0.15, "yin_not_shared_fallback")
	check(_apart(yang_primary, fallback) > 0.25, "yang_not_shared_fallback")
	check(_apart(rose_primary, fallback) > 0.25, "rose_not_shared_fallback")
	check(_apart(yin_primary, yang_primary) > 0.6, "yin_yang_distinct")
	check(_apart(yin_primary, rose_primary) > 0.5, "yin_rose_distinct")
	check(_apart(yang_primary, rose_primary) > 0.3, "yang_rose_distinct")
	for fid in ["yin", "yang", "rosamere"]:
		var before: Dictionary = Elemental.identity_colors(fid)
		var before_primary: Color = before.tile_primary
		var before_accent: Color = before.tile_accent
		var before_depth: Color = before.tile_depth
		for collection in [Appearance.ORIGINAL, Appearance.LIVING]:
			Appearance.set_preference(fid, collection, 0.0)
			var after: Dictionary = Elemental.identity_colors(fid)
			var after_primary: Color = after.tile_primary
			var after_accent: Color = after.tile_accent
			var after_depth: Color = after.tile_depth
			check(before_primary.is_equal_approx(after_primary), fid + ":" + collection + ":primary")
			check(before_accent.is_equal_approx(after_accent), fid + ":" + collection + ":accent")
			check(before_depth.is_equal_approx(after_depth), fid + ":" + collection + ":depth")
		Appearance.reset_fighter(fid)
	var line := "ELEMENTAL_TILE_IDENTITY " + ("PASS" if failures.is_empty() else "FAIL")
	line += " checks_failed=" + str(failures.size())
	if not failures.is_empty():
		line += " " + str(failures)
	print(line)
	quit(0 if failures.is_empty() else 1)
