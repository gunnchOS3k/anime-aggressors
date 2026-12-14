extends RefCounted
class_name AppearanceCollection

## Look layer only. Same fighter id, hitboxes, animations, and unlock rules.
## Original Spectrum is the default. Living Legends is an optional experimental skin.
## HUMAN_ART_APPROVED stays false. There is no purchase gate.

const ORIGINAL := "original_spectrum"
const LIVING := "living_legends"
const COLLECTIONS := [ORIGINAL, LIVING]
const SAVE_PATH := "user://appearance_collections.cfg"
const SHADER_PATH := "res://shaders/appearance_skin_band.gdshader"

const PURCHASE_GATE := false
const AFFECTS_STATS := false
const AFFECTS_HITBOXES := false
const AFFECTS_ANIMATIONS := false
const AFFECTS_UNLOCKS := false
const HUMAN_ART_APPROVED := false

const ROSE_FORMS := ["FAMILIAR_ROSE", "FIRST_BLOOM", "EVERLASTING_ORIGIN"]
const ROSE_ASSETS := {
	"FAMILIAR_ROSE": "BASE",
	"FIRST_BLOOM": "FIRST_BLOOM",
	"EVERLASTING_ORIGIN": "EVERLASTING_ORIGIN",
}
const KEPT_SLOTS := ["hair", "eyes", "decal", "armor", "suit"]

## Elemental pink. Outside the authored human skin ramp (9C4950 … FFDAB1).
const ELEMENTAL_PINK := Color(0.97, 0.36, 0.62, 1.0)

static var _shader: Shader


static func developer_labels_enabled() -> bool:
	return OS.get_environment("AA_DEVELOPER_LABELS") == "1"


static func normalize_collection(value: String) -> String:
	var v := value.strip_edges().to_lower()
	if v in COLLECTIONS:
		return v
	return ORIGINAL


static func normalize_undertone(value: float) -> float:
	return clampf(value, -1.0, 1.0)


static func preference(fighter_id: String) -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	var section := str(fighter_id)
	return {
		"fighter_id": section,
		"collection": normalize_collection(str(cfg.get_value(section, "collection", ORIGINAL))),
		"undertone": normalize_undertone(float(cfg.get_value(section, "undertone", 0.0))),
		"purchase_gate": PURCHASE_GATE,
		"affects_stats": AFFECTS_STATS,
		"affects_hitboxes": AFFECTS_HITBOXES,
		"affects_animations": AFFECTS_ANIMATIONS,
		"affects_unlocks": AFFECTS_UNLOCKS,
		"human_art_approved": HUMAN_ART_APPROVED,
	}


static func set_preference(fighter_id: String, collection: String, undertone: float) -> bool:
	var chosen := normalize_collection(collection)
	if chosen != collection.strip_edges().to_lower():
		return false
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	var section := str(fighter_id)
	cfg.set_value(section, "collection", chosen)
	cfg.set_value(section, "undertone", normalize_undertone(undertone))
	return cfg.save(SAVE_PATH) == OK


static func reset_fighter(fighter_id: String) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	if cfg.has_section(str(fighter_id)):
		cfg.erase_section(str(fighter_id))
		cfg.save(SAVE_PATH)


static func reset_all() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


static func undertone_color(undertone: float) -> Color:
	var t := normalize_undertone(undertone)
	var cool := Color(0.82, 0.74, 0.72)
	var neutral := Color(0.90, 0.74, 0.64)
	var warm := Color(0.95, 0.63, 0.46)
	if t < 0.0:
		return cool.lerp(neutral, t + 1.0)
	return neutral.lerp(warm, t)


static func is_human_skin_locus(color: Color) -> bool:
	if color.r < 0.5 or color.g < 0.25:
		return false
	if color.b > color.g + 0.08 and color.b > 0.45:
		return false
	return color.r > color.b + 0.12 and color.r >= color.g - 0.02


static func skin_mix_for(fighter_id: String, collection: String, undertone: float) -> float:
	var chosen := normalize_collection(collection)
	if chosen == ORIGINAL:
		return 1.0 if fighter_id == "rosamere" else 0.0
	if fighter_id == "rosamere":
		return clampf(absf(undertone), 0.0, 1.0) * 0.72
	return clampf(0.42 + absf(undertone) * 0.28, 0.0, 0.7)


static func plan(fighter_id: String) -> Dictionary:
	var pref := preference(fighter_id)
	var collection := str(pref["collection"])
	var undertone := float(pref["undertone"])
	var forms: Array = ROSE_FORMS.duplicate() if fighter_id == "rosamere" else ["BASE"]
	var policy := "authored_elemental_unchanged"
	if fighter_id == "rosamere" and collection == ORIGINAL:
		policy = "elemental_pink_atlas_bands"
	elif fighter_id == "rosamere":
		policy = "authored_human_skin_with_undertone"
	elif collection == LIVING:
		policy = "human_undertone_skin_slots"
	return {
		"fighter_id": fighter_id,
		"collection": collection,
		"collection_label": "Original Spectrum" if collection == ORIGINAL else "Living Legends",
		"experimental": collection == LIVING,
		"undertone": undertone,
		"undertone_color": undertone_color(undertone),
		"skin_mix": skin_mix_for(fighter_id, collection, undertone),
		"skin_color": ELEMENTAL_PINK if fighter_id == "rosamere" and collection == ORIGINAL else undertone_color(undertone),
		"forms": forms,
		"rose_assets": ROSE_ASSETS.duplicate() if fighter_id == "rosamere" else {},
		"kept_slots": KEPT_SLOTS.duplicate(),
		"skin_policy": policy,
		"purchase_gate": PURCHASE_GATE,
		"affects_stats": AFFECTS_STATS,
		"affects_hitboxes": AFFECTS_HITBOXES,
		"affects_animations": AFFECTS_ANIMATIONS,
		"affects_unlocks": AFFECTS_UNLOCKS,
		"human_art_approved": HUMAN_ART_APPROVED,
		"elemental_pink_is_human_skin": is_human_skin_locus(ELEMENTAL_PINK),
	}


static func slot_role(mesh_name: String, material_name: String) -> String:
	var token := ("%s %s" % [mesh_name, material_name]).to_lower()
	for key in ["eye", "iris", "pupil", "brow", "mouth"]:
		if token.contains(key):
			return "eyes"
	for key in ["hair", "braid", "curl", "swirl", "coiffure", "cascade", "spiral"]:
		if token.contains(key):
			return "hair"
	for key in ["decal", "inlay", "sigil"]:
		if token.contains(key):
			return "decal"
	for key in ["armor", "gauntlet", "pauldron", "metal trim", "helm", "stratum"]:
		if token.contains(key):
			return "armor"
	for key in ["costume", "suit", "silk", "firstlight", "sash"]:
		if token.contains(key):
			return "suit"
	for key in ["porcelain", "elemental face", "cheeks", "skin"]:
		if token.contains(key):
			return "skin"
	return "other"


static func apply_to_root(root: Node, fighter_id: String) -> Dictionary:
	var report := plan(fighter_id)
	report["slots_tinted"] = 0
	report["slots_kept"] = 0
	if root == null:
		return report
	if fighter_id == "rosamere":
		_apply_rose(root, report)
	elif str(report["collection"]) == LIVING and float(report["skin_mix"]) > 0.0:
		_apply_living_skin(root, report)
	root.set_meta("appearance_collection", report)
	return report


static func _apply_rose(root: Node, report: Dictionary) -> void:
	var shader := _rose_shader()
	if shader == null:
		return
	var skin: Color = report["skin_color"]
	var mix_amount := float(report["skin_mix"])
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mesh := node as MeshInstance3D
			var existing := _active_material(mesh)
			var tex := _albedo_texture(existing)
			var mat := ShaderMaterial.new()
			if existing is ShaderMaterial and (existing as ShaderMaterial).shader == shader:
				mat = existing as ShaderMaterial
			mat.resource_local_to_scene = true
			mat.shader = shader
			mat.set_shader_parameter("has_atlas", tex != null)
			if tex != null:
				mat.set_shader_parameter("atlas_tex", tex)
			mat.set_shader_parameter("skin_color", Vector3(skin.r, skin.g, skin.b))
			mat.set_shader_parameter("skin_mix", mix_amount)
			mesh.material_override = mat
			report["slots_tinted"] = int(report["slots_tinted"]) + 1
		for child in node.get_children():
			stack.append(child)


static func _apply_living_skin(root: Node, report: Dictionary) -> void:
	var tint: Color = report["undertone_color"]
	var mix_amount := float(report["skin_mix"])
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mesh := node as MeshInstance3D
			var existing := _active_material(mesh)
			var mat_name := ""
			if existing != null:
				mat_name = str(existing.resource_name)
			var role := slot_role(mesh.name, mat_name)
			if role != "skin":
				report["slots_kept"] = int(report["slots_kept"]) + 1
			elif existing is StandardMaterial3D:
				var local := (existing as StandardMaterial3D).duplicate(true) as StandardMaterial3D
				local.resource_local_to_scene = true
				local.albedo_color = (existing as StandardMaterial3D).albedo_color.lerp(tint, mix_amount)
				mesh.material_override = local
				report["slots_tinted"] = int(report["slots_tinted"]) + 1
		for child in node.get_children():
			stack.append(child)


static func _active_material(mesh: MeshInstance3D) -> Material:
	if mesh.material_override != null:
		return mesh.material_override
	if mesh.mesh != null and mesh.mesh.get_surface_count() > 0:
		return mesh.get_active_material(0)
	return null


static func _albedo_texture(material: Material) -> Texture2D:
	if material is StandardMaterial3D:
		return (material as StandardMaterial3D).albedo_texture
	if material is ShaderMaterial:
		var tex: Variant = (material as ShaderMaterial).get_shader_parameter("atlas_tex")
		if tex is Texture2D:
			return tex
	return null


static func _rose_shader() -> Shader:
	if _shader != null:
		return _shader
	var res := load(SHADER_PATH)
	if res is Shader:
		_shader = res
	return _shader
