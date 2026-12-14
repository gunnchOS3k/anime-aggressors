extends SceneTree

## Appearance collections are a look layer. They do not add fighters, stats, or a purchase.
## Original Spectrum keeps the nine as they are and paints Rosamere's skin elemental pink.
## Living Legends is optional, per fighter, and resettable.

const Appearance = preload("res://scripts/visual/appearance_collection.gd")

var failures: Array = []
var checks := 0


func _init() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)


func _run() -> void:
	if not OS.get_user_data_dir().get_file().begins_with("aa-native-"):
		push_error("Refusing owner profile")
		quit(2)
		return
	Appearance.reset_all()
	_contract()
	_preferences()
	_materials()
	_presentation_surfaces()
	var ok := failures.is_empty()
	print("APPEARANCE_COLLECTION_CONTRACT ", "PASS" if ok else "FAIL", " checks=", checks, " failures=", failures)
	quit(0 if ok else 1)


func _contract() -> void:
	var rose: Dictionary = Appearance.plan("rosamere")
	check(rose["collection"] == Appearance.ORIGINAL, "rose_defaults_original_spectrum")
	check(rose["forms"] == ["FAMILIAR_ROSE", "FIRST_BLOOM", "EVERLASTING_ORIGIN"], "rose_three_forms")
	check(rose["rose_assets"]["FAMILIAR_ROSE"] == "BASE", "familiar_rose_uses_base_glb")
	check(rose["rose_assets"]["FIRST_BLOOM"] == "FIRST_BLOOM", "first_bloom_asset")
	check(rose["rose_assets"]["EVERLASTING_ORIGIN"] == "EVERLASTING_ORIGIN", "origin_asset")
	check(rose["skin_policy"] == "elemental_pink_atlas_bands", "rose_elemental_pink_policy")
	check(rose["elemental_pink_is_human_skin"] == false, "elemental_pink_not_human")
	check(Appearance.is_human_skin_locus(Color(1.0, 0.855, 0.694)), "authored_light_skin_is_human")
	check(rose["purchase_gate"] == false, "no_purchase_gate")
	check(rose["affects_stats"] == false and rose["affects_hitboxes"] == false, "no_stat_or_hitbox_link")
	check(rose["affects_animations"] == false and rose["affects_unlocks"] == false, "no_animation_or_unlock_link")
	check(rose["human_art_approved"] == false, "human_art_stays_false")
	check(rose["kept_slots"] == ["hair", "eyes", "decal", "armor", "suit"], "kept_owner_slots")
	var ember: Dictionary = Appearance.plan("ember-vale")
	check(ember["collection"] == Appearance.ORIGINAL, "nine_default_original")
	check(ember["skin_policy"] == "authored_elemental_unchanged", "nine_unchanged_on_original")
	check(ember["forms"] == ["BASE"], "nine_not_duplicated_as_new_forms")
	check(Appearance.skin_mix_for("ember-vale", Appearance.ORIGINAL, 0.0) == 0.0, "original_nine_mix_is_zero")
	var warm := Appearance.undertone_color(1.0)
	var neutral := Appearance.undertone_color(0.0)
	var cool := Appearance.undertone_color(-1.0)
	var mid := Appearance.undertone_color(0.5)
	check(warm != neutral and neutral != cool and warm != cool, "undertones_distinct")
	check(mid != warm and mid != neutral, "undertone_is_continuous")
	check(Appearance.slot_role("Female storm curl 00", "Elemental porcelain") == "hair", "hair_not_skin")
	check(Appearance.slot_role("Torso", "Elemental porcelain") == "skin", "porcelain_is_skin")
	check(Appearance.slot_role("Ignition gauntlet", "Metal trim") == "armor", "armor_kept")
	check(Appearance.slot_role("Eye light", "Eye light") == "eyes", "eyes_kept")
	check(Appearance.slot_role("Sigil", "Power inlay") == "decal", "decal_kept")
	check(Appearance.slot_role("Jacket", "Structural costume") == "suit", "suit_kept")
	check(not Appearance.developer_labels_enabled(), "proxy_labels_off_by_default")


func _preferences() -> void:
	check(Appearance.set_preference("kaia-windrow", Appearance.LIVING, -0.4), "save_living_legends")
	var saved: Dictionary = Appearance.preference("kaia-windrow")
	check(saved["collection"] == Appearance.LIVING, "living_persists")
	check(is_equal_approx(float(saved["undertone"]), -0.4), "undertone_persists")
	check(saved["fighter_id"] == "kaia-windrow", "same_identity")
	check(Appearance.preference("ember-vale")["collection"] == Appearance.ORIGINAL, "other_fighter_independent")
	check(not Appearance.set_preference("kaia-windrow", "store_skin", 0.0), "unknown_collection_rejected")
	Appearance.reset_fighter("kaia-windrow")
	check(Appearance.preference("kaia-windrow")["collection"] == Appearance.ORIGINAL, "reset_to_original")
	check(is_equal_approx(float(Appearance.preference("kaia-windrow")["undertone"]), 0.0), "reset_clears_undertone")
	var living: Dictionary = Appearance.plan("rosamere")
	Appearance.set_preference("rosamere", Appearance.LIVING, 0.0)
	living = Appearance.plan("rosamere")
	check(living["skin_policy"] == "authored_human_skin_with_undertone", "living_keeps_authored_rose_skin")
	check(living["forms"] == ["FAMILIAR_ROSE", "FIRST_BLOOM", "EVERLASTING_ORIGIN"], "forms_in_both_collections")
	check(Appearance.skin_mix_for("rosamere", Appearance.LIVING, 0.0) == 0.0, "neutral_living_rose_is_authored")
	Appearance.reset_fighter("rosamere")


func _materials() -> void:
	var root := Node3D.new()
	var skin := MeshInstance3D.new()
	skin.name = "Torso"
	var skin_mat := StandardMaterial3D.new()
	skin_mat.resource_name = "Elemental porcelain"
	skin_mat.albedo_color = Color(0.2, 0.8, 0.3)
	skin.material_override = skin_mat
	var armor := MeshInstance3D.new()
	armor.name = "Tailored armor panel"
	var armor_mat := StandardMaterial3D.new()
	armor_mat.resource_name = "Metal trim"
	armor_mat.albedo_color = Color(0.72, 0.55, 0.2)
	armor.material_override = armor_mat
	root.add_child(skin)
	root.add_child(armor)
	var untouched: Dictionary = Appearance.apply_to_root(root, "juno-spark")
	check(int(untouched["slots_tinted"]) == 0, "original_does_not_tint_nine")
	check(skin.material_override == skin_mat, "original_keeps_porcelain_material")
	Appearance.set_preference("juno-spark", Appearance.LIVING, 1.0)
	var tinted: Dictionary = Appearance.apply_to_root(root, "juno-spark")
	check(int(tinted["slots_tinted"]) == 1, "living_tints_skin_only")
	check(int(tinted["slots_kept"]) >= 1, "living_keeps_armor")
	check(armor.material_override == armor_mat, "armor_material_unchanged")
	check((skin.material_override as StandardMaterial3D).albedo_color != skin_mat.albedo_color, "skin_undertone_applied")
	Appearance.reset_fighter("juno-spark")
	root.free()


func _presentation_surfaces() -> void:
	var stages: Array = root.get_node("GameState").shipping_stage_ids()
	check(stages.size() == 6, "shipping_stage_count")
	check("skyline-arena" in stages and "training-grid" in stages, "launch_stages_offered")
	check("neon-underworld" not in stages and "manhattan-aftershock" not in stages, "unfinished_catalog_hidden")
	check(load("res://scripts/menus/fighter_select_scene.gd") != null, "fighter_select_parses")
	check(load(Appearance.SHADER_PATH) is Shader, "skin_band_shader_loads")
	var hud_src := FileAccess.get_file_as_string("res://scripts/debug/debug_hud.gd")
	check(hud_src.find("PROXY — NOT FINAL ART") < 0, "debug_hud_has_no_proxy_label")
	check(hud_src.find("fit_content = false") >= 0 or hud_src.find("clip_contents = true") >= 0, "debug_panel_is_clipped")
