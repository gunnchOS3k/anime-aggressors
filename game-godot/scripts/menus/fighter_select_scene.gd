extends "res://scripts/ui/console_menu_base.gd"

const _CharacterLife = preload("res://scripts/fighters/fighter_character_life.gd")
const _Presentation = preload("res://scripts/fighters/fighter_presentation_profile.gd")
const FIGHTER_BUTTON_SCENE := preload("res://scenes/ui/FighterTile.tscn")
const MODEL_SCRIPT := preload("res://scripts/fighters/fighter_model_3d.gd")
const MOVE_LIST_PANEL := preload("res://scripts/ui/move_list_panel.gd")
const SHOWCASE_FLOURISH := preload("res://scripts/menus/character_select_showcase_flourish.gd")
const _PresentationGates = preload("res://scripts/menus/wave020_presentation_gates.gd")
const Vxp2BrandScript = preload("res://scripts/vxp2/vxp2_brand.gd")
const Vxp2A11yScript = preload("res://scripts/vxp2/vxp2_accessibility_chrome.gd")
const Vxp2GlyphScript = preload("res://scripts/vxp2/vxp2_glyph_strip.gd")
const _ArtOverlay := preload("res://scripts/visual/art_source_review_overlay.gd")
const _AssetResolver := preload("res://scripts/visual/fighter_asset_resolver.gd")
const _Announcer := preload("res://scripts/audio/fighter_announcer.gd")
const _Callout := preload("res://scripts/ui/lockin_name_callout.gd")
const _Appearance := preload("res://scripts/visual/appearance_collection.gd")

var _roster: Array = []
var _cursor: int = 0
var _p1_pick: int = 0
var _p2_pick: int = 1
var _selecting_p2: bool = false
var _locked_p1: bool = false
var _locked_p2: bool = false
## Dual-form presentation (male|female). Same gameplay/animation identity per fighter.
var _pending_body_variant: String = "male"
var _preview_body_variant: String = ""
var _p1_body_variant: String = "male"
var _p2_body_variant: String = "female"
var _preview_model: Node2D
var _tiles: Array = []
var _variant_male_btn: Button
var _variant_female_btn: Button
var _variant_hint: Label
var _gray_btn: Button
var _pending_story_skin := "BASE"
var _p1_story_skin := "BASE"
var _p2_story_skin := "BASE"
## Wave018: cancel superseded preview swaps (focus before previous configure resolves).
var _preview_generation: int = 0
var _preview_fighter_id: String = ""
var _preview_failures: int = 0
## Wave020: track full-roster browse cycles for proactive preview recycle.
var _preview_browse_count: int = 0
var _preview_pending_index: int = -1
var _preview_pending_lock: bool = false
var _move_list_panel: Control
var _move_list_btn: Button
## Typed via preload (SHOWCASE_FLOURISH) so clean-room parse does not depend on
## global_script_class_cache being warm before --import completes.
var _flourish: Node
var _flourish_btn: Button
var _preview_chrome: VBoxContainer
var _collection_original_btn: Button
var _collection_living_btn: Button
var _undertone_row: HBoxContainer
var _reset_look_btn: Button
var _motion_label: Label
var _last_accel: Vector3 = Vector3.ZERO
var _shake_cooldown_ms: int = 0
var _art_overlay: CanvasLayer
var _lockin_callout: CanvasLayer
const SHAKE_THRESHOLD := 2.35

@onready var grid: GridContainer = %FighterGrid
@onready var p1_name: Label = %P1Name
@onready var p2_name: Label = %P2Name
@onready var detail: Label = %Detail
@onready var ready_label: Label = %ReadyLabel
@onready var lock_in_btn: Button = %LockIn
@onready var start_match_btn: Button = %StartMatch
@onready var action_bar: HBoxContainer = %ActionBar
@onready var toggle_cpu_btn: Button = %ToggleCpu


func _ready() -> void:
	_roster = GameState.selectable_roster_ids()
	super._ready()
	Vxp2BrandScript.apply_surface_chrome(self)
	if title_label:
		title_label.text = "Choose Your Fighter"
	_ensure_roster_scroll()
	_ensure_preview_column()
	_ensure_preview_host()
	_skin_preview_frame()
	_ensure_preview_chrome()
	_ensure_body_variant_controls()
	_ensure_collection_controls()
	_layout_select()
	if _PresentationGates.showcase_flourish_enabled:
		_ensure_showcase_flourish()
	_build_grid()
	_refresh()
	_update_preview(_cursor, false)
	if _PresentationGates.pause_movelist_enabled:
		_ensure_select_move_list_button()
	if _PresentationGates.showcase_flourish_enabled:
		_ensure_flourish_controls()
	_layout_select()
	Vxp2GlyphScript.attach(self, ["confirm", "back"])
	Vxp2A11yScript.apply(self)
	_update_start_match_cta()
	_ensure_art_review_overlay()
	_ensure_lockin_callout()
	call_deferred("_layout_select")


func reload_selectable_roster() -> void:
	_roster = GameState.selectable_roster_ids()
	if _cursor >= _roster.size():
		_cursor = maxi(0, _roster.size() - 1)
	_build_grid()
	_refresh()
	_update_preview(_cursor, false)
	_layout_select()


func _ensure_roster_scroll() -> void:
	if grid == null or grid.get_parent() is ScrollContainer:
		return
	var scroll := ScrollContainer.new()
	scroll.name = "RosterScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var parent := grid.get_parent()
	var at := grid.get_index()
	parent.remove_child(grid)
	parent.add_child(scroll)
	parent.move_child(scroll, at)
	scroll.add_child(grid)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _preview_host() -> Control:
	var host := get_node_or_null("%PreviewHost") as Control
	if host != null:
		return host
	host = find_child("PreviewHost", true, false) as Control
	if host != null and not host.unique_name_in_owner:
		host.unique_name_in_owner = true
	return host


func _ensure_preview_column() -> VBoxContainer:
	var host := _preview_host()
	var column: VBoxContainer = null
	if host != null and host.get_parent() is VBoxContainer and str(host.get_parent().name) == "PreviewColumn":
		column = host.get_parent() as VBoxContainer
	if column == null:
		column = VBoxContainer.new()
		column.name = "PreviewColumn"
		column.add_theme_constant_override("separation", 8)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.size_flags_vertical = Control.SIZE_EXPAND_FILL
		if host != null and host.get_parent() != null:
			var parent := host.get_parent()
			var at := host.get_index()
			parent.remove_child(host)
			parent.add_child(column)
			parent.move_child(column, at)
			column.add_child(host)
		else:
			var row := get_node_or_null("VBox/SelectRow")
			if row != null:
				row.add_child(column)
	if not column.is_inside_tree():
		var row2 := get_node_or_null("VBox/SelectRow")
		if row2 != null:
			row2.add_child(column)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return column


func _ensure_preview_chrome() -> void:
	if _preview_chrome != null and is_instance_valid(_preview_chrome):
		return
	var column := _ensure_preview_column()
	var scroll := ScrollContainer.new()
	scroll.name = "PreviewChromeScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	column.add_child(scroll)
	_preview_chrome = VBoxContainer.new()
	_preview_chrome.name = "PreviewChrome"
	_preview_chrome.mouse_filter = Control.MOUSE_FILTER_STOP
	_preview_chrome.add_theme_constant_override("separation", 6)
	_preview_chrome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_preview_chrome)


func _layout_preview_chrome() -> void:
	_layout_select()


func _viewport_size() -> Vector2:
	var vp := get_viewport().get_visible_rect().size
	if vp.x < 32.0 or vp.y < 32.0:
		vp = size
	if vp.x < 32.0 or vp.y < 32.0:
		vp = Vector2(1280, 720)
	return vp


func _layout_select() -> void:
	var vp := _viewport_size()
	var short := vp.y < 760.0
	var narrow := vp.x < 1100.0
	grow_vertical = Control.GROW_DIRECTION_END
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	size = vp
	var vbox := get_node_or_null("VBox") as Control
	var prompt_h := 44.0
	var bar_h := 76.0 if not short else 64.0
	var safe := DisplayServer.get_display_safe_area()
	var safe_inset := 0.0
	if safe.size.y > vp.y * 0.8 and safe.size.y <= vp.y + 2.0:
		safe_inset = minf(28.0, maxf(0.0, vp.y - float(safe.position.y + safe.size.y)))
	var bottom_gap := prompt_h + 12.0 + safe_inset
	if action_bar != null and is_instance_valid(action_bar):
		action_bar.offset_left = 28.0
		action_bar.offset_right = -28.0
		action_bar.offset_bottom = -bottom_gap
		action_bar.offset_top = -bottom_gap - bar_h
	if vbox != null:
		vbox.grow_vertical = Control.GROW_DIRECTION_END
		vbox.set_anchors_preset(Control.PRESET_TOP_LEFT)
		vbox.clip_contents = false
		var left := 20.0 if narrow else 28.0
		var vbox_h := vp.y - 8.0 - (bottom_gap + bar_h + 8.0)
		vbox.position = Vector2(left, 8.0)
		vbox.size = Vector2(maxf(320.0, vp.x - left * 2.0), maxf(240.0, vbox_h))
		vbox.offset_left = left
		vbox.offset_top = 8.0
		vbox.offset_right = left + vbox.size.x
		vbox.offset_bottom = 8.0 + vbox.size.y
	if title_label != null:
		title_label.clip_text = false
		title_label.custom_minimum_size = Vector2(0, 32 if short else 40)
		title_label.text = "Choose Your Fighter"
	if grid != null:
		if vp.x >= 1180.0:
			grid.columns = 5
		elif vp.x < 900.0:
			grid.columns = 2
		elif narrow:
			grid.columns = 3
		else:
			grid.columns = 4
	var tile_w := 156.0 if grid != null and grid.columns >= 5 else (148.0 if short or narrow else 168.0)
	var tile_h := 146.0 if short else 150.0
	for tile in _tiles:
		if tile is Control:
			(tile as Control).custom_minimum_size = Vector2(tile_w, tile_h)
	var column := _ensure_preview_column()
	column.custom_minimum_size = Vector2(248.0 if narrow else 280.0, 0)
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var host := _preview_host()
	var host_h := 140.0 if short else (180.0 if vp.y < 900.0 else 210.0)
	var scroll := column.get_node_or_null("PreviewChromeScroll") as ScrollContainer
	var reserved := 0.0
	if scroll != null and _preview_chrome != null:
		var wanted := _preview_chrome.get_combined_minimum_size().y
		reserved = wanted
		var fixed := (32.0 if short else 40.0) + 56.0 + (44.0 if short else 64.0) + 40.0
		var vbox_h := vp.y - 8.0 - (bottom_gap + bar_h + 8.0)
		var column_budget := vbox_h - fixed
		if host_h + reserved > column_budget:
			reserved = minf(reserved, maxf(132.0, column_budget - 120.0))
			host_h = maxf(120.0, column_budget - reserved)
		scroll.custom_minimum_size = Vector2(240, reserved)
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if reserved + 1.0 < wanted else ScrollContainer.SCROLL_MODE_SHOW_NEVER
		scroll.size_flags_vertical = Control.SIZE_SHRINK_END
	if host != null:
		host.custom_minimum_size = Vector2(220, host_h)
		host.size_flags_vertical = Control.SIZE_EXPAND_FILL
		host.clip_contents = true
	if _preview_chrome != null and is_instance_valid(_preview_chrome):
		_preview_chrome.clip_contents = false
		_preview_chrome.position = Vector2.ZERO
		_preview_chrome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_preview_chrome.custom_minimum_size = Vector2(240, 0)
	if detail != null:
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var natural := detail.get_combined_minimum_size().y
		var cap := 118.0 if short else 132.0
		_limit_detail_height(minf(maxf(natural, 44.0), cap))
	_place_controller_prompts(prompt_h)
	_place_preview_model()


func _limit_detail_height(max_h: float) -> void:
	if detail == null:
		return
	var parent := detail.get_parent()
	if parent == null:
		return
	var scroll: ScrollContainer = parent as ScrollContainer if parent is ScrollContainer else null
	if scroll == null:
		scroll = ScrollContainer.new()
		scroll.name = "DetailScroll"
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var at := detail.get_index()
		parent.remove_child(detail)
		parent.add_child(scroll)
		parent.move_child(scroll, at)
		scroll.add_child(detail)
	scroll.custom_minimum_size = Vector2(0, max_h)
	scroll.size_flags_vertical = Control.SIZE_SHRINK_END
	detail.custom_minimum_size = Vector2(0, 0)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _place_controller_prompts(prompt_h: float = 44.0) -> void:
	var row := get_node_or_null("PromptRow") as HBoxContainer
	if row == null:
		row = HBoxContainer.new()
		row.name = "PromptRow"
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 18)
		add_child(row)
	row.z_index = 2
	row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_left = 24.0
	row.offset_right = -24.0
	row.offset_bottom = -6.0
	row.offset_top = -6.0 - prompt_h
	var footer := get_node_or_null("%FooterHint") as Label
	if footer != null and footer.get_parent() != row:
		footer.reparent(row)
	if footer != null:
		footer.text = "[A] Confirm     [B] Back"
		footer.clip_text = true
		footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var strip := get_node_or_null("Vxp2GlyphStrip") as Control
	if strip != null and strip.get_parent() != row:
		strip.reparent(row)
	if strip != null:
		strip.set_anchors_preset(Control.PRESET_TOP_LEFT)
		strip.position = Vector2.ZERO
		strip.offset_left = 0.0
		strip.offset_top = 0.0
		strip.offset_right = 0.0
		strip.offset_bottom = 0.0


func layout_audit() -> Dictionary:
	var title := get_node_or_null("%Title") as Control
	var host := _preview_host()
	var prompt := get_node_or_null("PromptRow") as Control
	var title_ok := title != null and title.size.y >= 28.0 and title.global_position.y >= -1.0
	var detail_box: Control = detail
	var detail_scroll := get_node_or_null("VBox/DetailScroll") as Control
	if detail_scroll != null:
		detail_box = detail_scroll
	var detail_ok := detail_box != null and action_bar != null and detail_box.global_position.y + detail_box.size.y <= action_bar.global_position.y + 1.0
	var chrome_box: Control = _preview_chrome
	var chrome_scroll := get_node_or_null("VBox/SelectRow/PreviewColumn/PreviewChromeScroll") as Control
	if chrome_scroll != null:
		chrome_box = chrome_scroll
	var chrome_ok := chrome_box == null or action_bar == null or chrome_box.global_position.y + chrome_box.size.y <= action_bar.global_position.y + 1.0
	var prompt_ok := prompt == null or action_bar == null or prompt.global_position.y + 1.0 >= action_bar.global_position.y + action_bar.size.y
	var preview_ok := host != null and host.size.y >= 120.0
	return {
		"viewport": _viewport_size(),
		"title_visible": title_ok,
		"detail_above_actions": detail_ok,
		"chrome_above_actions": chrome_ok,
		"prompt_below_actions": prompt_ok,
		"preview_tall_enough": preview_ok,
		"title_h": title.size.y if title != null else 0.0,
		"title_y": title.global_position.y if title != null else -1.0,
		"preview_h": host.size.y if host != null else 0.0,
		"detail_bottom": detail_box.global_position.y + detail_box.size.y if detail_box != null else -1.0,
		"action_top": action_bar.global_position.y if action_bar != null else -1.0,
		"chrome_bottom": chrome_box.global_position.y + chrome_box.size.y if chrome_box != null else -1.0,
		"prompt_top": prompt.global_position.y if prompt != null else -1.0,
		"action_bottom": action_bar.global_position.y + action_bar.size.y if action_bar != null else -1.0,
	}


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_SIZE_CHANGED:
		_layout_select()


func _ensure_body_variant_controls() -> void:
	## Flow: choose fighter → choose Male/Female → lock. Same fighter either way.
	if _variant_male_btn != null:
		return
	var parent: Control = _preview_chrome if _preview_chrome != null else self
	var row := HBoxContainer.new()
	row.name = "BodyVariantRow"
	row.add_theme_constant_override("separation", 8)
	_variant_male_btn = Button.new()
	_variant_male_btn.name = "BodyVariantMale"
	_variant_male_btn.text = "Male"
	_variant_male_btn.toggle_mode = true
	_variant_male_btn.custom_minimum_size = Vector2(0, 36)
	_variant_male_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_variant_male_btn.button_pressed = _pending_body_variant == "male"
	_variant_male_btn.pressed.connect(func() -> void: _set_pending_body_variant("male"))
	_variant_female_btn = Button.new()
	_variant_female_btn.name = "BodyVariantFemale"
	_variant_female_btn.text = "Female"
	_variant_female_btn.custom_minimum_size = Vector2(0, 36)
	_variant_female_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_variant_female_btn.toggle_mode = true
	_variant_female_btn.button_pressed = _pending_body_variant == "female"
	_variant_female_btn.pressed.connect(func() -> void: _set_pending_body_variant("female"))
	row.add_child(_variant_male_btn)
	row.add_child(_variant_female_btn)
	_gray_btn = Button.new()
	_gray_btn.name = "PrismaticGraySkin"
	_gray_btn.text = "Prismatic Gray"
	_gray_btn.toggle_mode = true
	_gray_btn.custom_minimum_size = Vector2(0, 36)
	_gray_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gray_btn.pressed.connect(func():
		if _roster[_cursor] not in CampaignRuntime.progress.get("gray_routes", []): return
		_pending_story_skin = "BASE" if _pending_story_skin == "PRISMATIC_GRAY" else "PRISMATIC_GRAY"
		_preview_fighter_id = ""
		_refresh()
		_update_preview(_cursor, false))
	_variant_hint = Label.new()
	_variant_hint.name = "BodyVariantHint"
	_variant_hint.text = "Same kit and animation. Living Legends is provisional."
	_variant_hint.clip_text = true
	_variant_hint.custom_minimum_size = Vector2(0, 18)
	var col := VBoxContainer.new()
	col.name = "BodyVariantControls"
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	col.add_child(row)
	col.add_child(_variant_hint)
	parent.add_child(col)
	_sync_gray_route_visibility()


func _ensure_collection_controls() -> void:
	if _collection_original_btn != null:
		return
	var parent: Control = _preview_chrome if _preview_chrome != null else self
	var row := HBoxContainer.new()
	row.name = "AppearanceCollectionRow"
	row.add_theme_constant_override("separation", 8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_collection_original_btn = Button.new()
	_collection_original_btn.name = "OriginalSpectrum"
	_collection_original_btn.text = "Original Spectrum"
	_collection_original_btn.toggle_mode = true
	_collection_original_btn.custom_minimum_size = Vector2(0, 36)
	_collection_original_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_collection_original_btn.add_theme_font_size_override("font_size", 13)
	_collection_original_btn.pressed.connect(func() -> void: _apply_collection(_Appearance.ORIGINAL))
	_collection_living_btn = Button.new()
	_collection_living_btn.name = "LivingLegends"
	_collection_living_btn.text = "Living Legends"
	_collection_living_btn.toggle_mode = true
	_collection_living_btn.tooltip_text = "Provisional experimental look. Same fighter, no purchase."
	_collection_living_btn.custom_minimum_size = Vector2(0, 36)
	_collection_living_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_collection_living_btn.add_theme_font_size_override("font_size", 13)
	_collection_living_btn.pressed.connect(func() -> void: _apply_collection(_Appearance.LIVING))
	row.add_child(_collection_original_btn)
	row.add_child(_collection_living_btn)
	parent.add_child(row)
	_undertone_row = HBoxContainer.new()
	_undertone_row.name = "SkinUndertoneRow"
	_undertone_row.add_theme_constant_override("separation", 6)
	for spec in [["Warm", 1.0], ["Neutral", 0.0], ["Cool", -1.0]]:
		var btn := Button.new()
		btn.text = str(spec[0])
		btn.toggle_mode = true
		btn.custom_minimum_size = Vector2(72, 36)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tone := float(spec[1])
		btn.pressed.connect(func() -> void: _apply_undertone(tone))
		btn.set_meta("undertone", tone)
		_undertone_row.add_child(btn)
	_reset_look_btn = Button.new()
	_reset_look_btn.name = "ResetLook"
	_reset_look_btn.text = "Reset"
	_reset_look_btn.custom_minimum_size = Vector2(64, 36)
	_reset_look_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reset_look_btn.pressed.connect(_reset_look)
	_undertone_row.add_child(_reset_look_btn)
	parent.add_child(_undertone_row)
	if _gray_btn != null:
		parent.add_child(_gray_btn)
	_sync_collection_controls()


func _focused_fighter_id() -> String:
	if _roster.is_empty():
		return ""
	return str(_roster[_cursor])


func _apply_collection(collection: String) -> void:
	var fid := _focused_fighter_id()
	if fid.is_empty():
		return
	var pref := _Appearance.preference(fid)
	if not _Appearance.set_preference(fid, collection, float(pref.get("undertone", 0.0))):
		return
	_sync_collection_controls()
	_rebake_tiles()
	_preview_fighter_id = ""
	_update_preview(_cursor, false)


func _apply_undertone(tone: float) -> void:
	var fid := _focused_fighter_id()
	if fid.is_empty():
		return
	var pref := _Appearance.preference(fid)
	var collection := str(pref.get("collection", _Appearance.ORIGINAL))
	if collection != _Appearance.LIVING:
		collection = _Appearance.LIVING
	_Appearance.set_preference(fid, collection, tone)
	_sync_collection_controls()
	_rebake_tiles()
	_preview_fighter_id = ""
	_update_preview(_cursor, false)


func _reset_look() -> void:
	var fid := _focused_fighter_id()
	if fid.is_empty():
		return
	_Appearance.reset_fighter(fid)
	_sync_collection_controls()
	_rebake_tiles()
	_preview_fighter_id = ""
	_update_preview(_cursor, false)


func _sync_collection_controls() -> void:
	if _collection_original_btn == null:
		return
	var fid := _focused_fighter_id()
	var pref := _Appearance.preference(fid if not fid.is_empty() else "ember-vale")
	var collection := str(pref.get("collection", _Appearance.ORIGINAL))
	var tone := float(pref.get("undertone", 0.0))
	_collection_original_btn.set_pressed_no_signal(collection == _Appearance.ORIGINAL)
	_collection_living_btn.set_pressed_no_signal(collection == _Appearance.LIVING)
	if _undertone_row != null:
		_undertone_row.visible = collection == _Appearance.LIVING
		for child in _undertone_row.get_children():
			if child is Button:
				(child as Button).set_pressed_no_signal(is_equal_approx(float(child.get_meta("undertone", 99.0)), tone))
	if _variant_hint != null:
		_variant_hint.text = "Same fighter. Living Legends is provisional."


func roster_portrait_baked_count() -> int:
	var baked := 0
	for tile in _tiles:
		var sil := tile.get_node_or_null("VBox/Silhouette") as Control
		if sil != null and sil.has_method("portrait_is_baked") and bool(sil.portrait_is_baked()):
			baked += 1
	return baked


func roster_portraits_baked() -> bool:
	return not _tiles.is_empty() and roster_portrait_baked_count() == _tiles.size()


func _rebake_tiles() -> void:
	for i in _tiles.size():
		var tile: Button = _tiles[i]
		var sil := tile.get_node_or_null("VBox/Silhouette") as Control
		if sil == null or not sil.has_method("configure"):
			continue
		var id := str(_roster[i])
		var data: Dictionary = GameState.load_fighter(id)
		var life: Dictionary = _CharacterLife.for_id(id)
		var profile = _Presentation.from_life_dict(id, life, data)
		sil.configure(id, profile.primary_color, profile.accent_color)
		_apply_tile_identity_chrome(tile, id, profile)


func _sync_gray_route_visibility() -> void:
	if _gray_btn == null or _roster.is_empty():
		return
	var earned: bool = _roster[_cursor] in CampaignRuntime.progress.get("gray_routes", [])
	_gray_btn.visible = earned
	_gray_btn.disabled = not earned
	if not earned:
		_pending_story_skin = "BASE"
	_gray_btn.button_pressed = _pending_story_skin == "PRISMATIC_GRAY"


func _set_pending_body_variant(variant: String) -> void:
	if variant != "male" and variant != "female":
		return
	_pending_body_variant = variant
	if _variant_male_btn:
		_variant_male_btn.button_pressed = variant == "male"
	if _variant_female_btn:
		_variant_female_btn.button_pressed = variant == "female"
	_refresh()


func _allocate_body_variant_for_seat(fighter_id: String, seat: int) -> String:
	## Prefer opposite presentation when the other seat already locked same fighter.
	var other_id := ""
	var other_var := ""
	var other_locked := false
	if seat == 1:
		other_locked = _locked_p2
		other_id = _roster[_p2_pick] if other_locked and _roster.size() > _p2_pick else ""
		other_var = _p2_body_variant
	else:
		other_locked = _locked_p1
		other_id = _roster[_p1_pick] if other_locked and _roster.size() > _p1_pick else ""
		other_var = _p1_body_variant
	if other_locked and other_id == fighter_id and other_var == _pending_body_variant:
		return "female" if _pending_body_variant == "male" else "male"
	return _pending_body_variant


func _apply_dual_form_tile_preview(tile: Button, fighter_id: String) -> void:
	## Preview both presentation icons on each of the 7 roster tiles.
	var dual := tile.get_node_or_null("DualFormPreview") as HBoxContainer
	if dual == null:
		dual = HBoxContainer.new()
		dual.name = "DualFormPreview"
		dual.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dual.add_theme_constant_override("separation", 4)
		var male_l := Label.new()
		male_l.name = "MaleIcon"
		male_l.text = "♂"
		male_l.tooltip_text = "%s male presentation" % fighter_id
		var female_l := Label.new()
		female_l.name = "FemaleIcon"
		female_l.text = "♀"
		female_l.tooltip_text = "%s female presentation" % fighter_id
		dual.add_child(male_l)
		dual.add_child(female_l)
		tile.add_child(dual)
		dual.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		dual.offset_left = -48.0
		dual.offset_top = 4.0
		dual.offset_right = -4.0
		dual.offset_bottom = 24.0


func _layout_action_bar_safe() -> void:
	## Keep Lock In / CONTINUE TO STAGE above the prompt row and the system safe area.
	_layout_select()
	if start_match_btn:
		start_match_btn.add_theme_font_size_override("font_size", 20)


func _skin_preview_frame() -> void:
	var frame := get_node_or_null("%PreviewHost/PreviewFrame") as ColorRect
	if frame == null:
		frame = find_child("PreviewFrame", true, false) as ColorRect
	if frame:
		frame.color = Color(0.05, 0.08, 0.14, 0.92) if not Vxp2BrandScript.high_contrast_active() else Color(0, 0, 0, 1)
	# Element non-color cue host: thin gold rule under player names.
	var panels := get_node_or_null("VBox/Panels") as Control
	if panels and panels.get_node_or_null("Vxp2NameRule") == null:
		var rule := ColorRect.new()
		rule.name = "Vxp2NameRule"
		rule.custom_minimum_size = Vector2(0, 3)
		rule.color = Vxp2BrandScript.COLOR_GOLD
		panels.add_sibling(rule)


func _ensure_showcase_flourish() -> void:
	if not _PresentationGates.showcase_flourish_enabled:
		return
	if _flourish != null:
		return
	_flourish = SHOWCASE_FLOURISH.new()
	_flourish.name = "ShowcaseFlourish"
	add_child(_flourish)
	if _preview_model != null:
		_flourish.bind_model(_preview_model)


func _ensure_flourish_controls() -> void:
	if not _PresentationGates.showcase_flourish_enabled:
		return
	if _flourish_btn != null:
		return
	_flourish_btn = Button.new()
	_flourish_btn.name = "Showcase"
	_flourish_btn.text = "Showcase"
	_flourish_btn.custom_minimum_size = Vector2(0, 32)
	_flourish_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_flourish_btn.pressed.connect(func(): _try_showcase_flourish("touch"))
	var body_row := _preview_chrome.get_node_or_null("BodyVariantControls/BodyVariantRow") if _preview_chrome != null else null
	var parent: Control = body_row if body_row != null else (_preview_chrome if _preview_chrome != null else self)
	parent.add_child(_flourish_btn)


func _try_showcase_flourish(source: String) -> void:
	if not _PresentationGates.showcase_flourish_enabled:
		return
	if _flourish == null or _roster.is_empty():
		return
	var fid := str(_roster[_cursor])
	_flourish.bind_model(_preview_model)
	_flourish.set_fighter(fid)
	_flourish.trigger(source, fid)


func _process(_delta: float) -> void:
	# Godot 4 has no InputEventAccelerometer — poll Input.get_accelerometer() instead.
	if not _PresentationGates.showcase_flourish_enabled:
		return
	if not GameState.motion_gestures_enabled:
		return
	var acc := Input.get_accelerometer()
	if acc == Vector3.ZERO and _last_accel == Vector3.ZERO:
		return
	var delta_v := acc - _last_accel
	_last_accel = acc
	if Time.get_ticks_msec() < _shake_cooldown_ms:
		return
	if delta_v.length() >= SHAKE_THRESHOLD:
		_shake_cooldown_ms = Time.get_ticks_msec() + 1200
		_try_showcase_flourish("motion_shake")


func _unhandled_input(event: InputEvent) -> void:
	if not _PresentationGates.showcase_flourish_enabled:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F:
			_try_showcase_flourish("keyboard")
			get_viewport().set_input_as_handled()
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_LEFT_STICK or event.button_index == JOY_BUTTON_Y:
			_try_showcase_flourish("controller")
			get_viewport().set_input_as_handled()


func _ensure_select_move_list_button() -> void:
	if _move_list_btn != null:
		return
	_move_list_btn = Button.new()
	_move_list_btn.name = "CommandGuide"
	_move_list_btn.text = "Command Guide"
	_move_list_btn.custom_minimum_size = Vector2(150, 52)
	_move_list_btn.pressed.connect(_open_select_move_list)
	if action_bar != null:
		action_bar.add_child(_move_list_btn)
		action_bar.move_child(_move_list_btn, 0)
	else:
		add_child(_move_list_btn)


func _open_select_move_list() -> void:
	if _move_list_panel == null or not is_instance_valid(_move_list_panel):
		_move_list_panel = MOVE_LIST_PANEL.new()
		_move_list_panel.name = "SelectMoveList"
		add_child(_move_list_panel)
	var fid := str(_roster[_cursor]) if _roster.size() > 0 else "ember-vale"
	_move_list_panel.open_for_fighter(fid)


func _exit_tree() -> void:
	# Tear down preview so battle never inherits a stale SubViewport/cache.
	_teardown_preview()


func _teardown_preview() -> void:
	_preview_generation += 1
	if _preview_model != null and is_instance_valid(_preview_model):
		_preview_model.queue_free()
	_preview_model = null
	_preview_fighter_id = ""


func _ensure_preview_host() -> void:
	var host := _preview_host()
	if host == null:
		host = Control.new()
		host.name = "PreviewHost"
		host.unique_name_in_owner = true
		host.custom_minimum_size = Vector2(240, 210)
		host.size_flags_vertical = Control.SIZE_EXPAND_FILL
		host.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var column := _ensure_preview_column()
		column.add_child(host)
		column.move_child(host, 0)
	else:
		host.custom_minimum_size = Vector2(240, 210)
		host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.clip_contents = true
	_preview_model = host.get_node_or_null("SelectModel") as Node2D
	if _preview_model == null or not is_instance_valid(_preview_model):
		_preview_model = MODEL_SCRIPT.new()
		_preview_model.name = "SelectModel"
		host.add_child(_preview_model)
	_place_preview_model()


func _place_preview_model() -> void:
	var host := _preview_host()
	if host == null or _preview_model == null or not is_instance_valid(_preview_model):
		return
	host.clip_contents = true
	var size := host.size
	if size.y < 32.0:
		size = host.custom_minimum_size
	if size.y < 32.0:
		size = Vector2(240, 200)
	# Select preview sprite is a 256x320 viewport at 0.48, offset +18 on Y.
	var sprite := Vector2(256.0, 320.0) * 0.48
	var fit := minf((size.x - 16.0) / sprite.x, (size.y - 16.0) / sprite.y)
	fit = clampf(fit, 0.45, 1.35)
	_preview_model.z_index = 1
	_preview_model.scale = Vector2(fit, fit)
	_preview_model.position = Vector2(size.x * 0.5, size.y * 0.5 - 18.0 * fit)


func _build_grid() -> void:
	_tiles.clear()
	for c in grid.get_children():
		c.queue_free()
	for i in _roster.size():
		var id: String = _roster[i]
		var data: Dictionary = GameState.load_fighter(id)
		var life: Dictionary = _CharacterLife.for_id(id)
		var profile = _Presentation.from_life_dict(id, life, data)
		var tile: Button = FIGHTER_BUTTON_SCENE.instantiate()
		var name_l := tile.get_node_or_null("VBox/NameLabel") as Label
		var arch_l := tile.get_node_or_null("VBox/ArchetypeLabel") as Label
		var sil := tile.get_node_or_null("VBox/Silhouette") as Control
		if name_l:
			name_l.text = GameState.public_fighter_name(id)
		if arch_l:
			arch_l.text = str(profile.select_archetype)
		if sil and sil.has_method("configure"):
			sil.configure(id, profile.primary_color, profile.accent_color)
		_apply_tile_identity_chrome(tile, id, profile)
		_apply_dual_form_tile_preview(tile, id)
		tile.pressed.connect(_on_tile_pressed.bind(i))
		tile.focus_entered.connect(_on_tile_focused.bind(i))
		tile.mouse_entered.connect(_on_tile_focused.bind(i))
		grid.add_child(tile)
		_tiles.append(tile)


func _apply_tile_identity_chrome(tile: Button, fighter_id: String, profile) -> void:
	var identity: Dictionary = {}
	var contract := load("res://scripts/visual/elemental_material_contract.gd")
	if contract != null and contract.has_method("identity_colors"):
		identity = contract.identity_colors(fighter_id)
	var primary: Color = identity.get("tile_primary", profile.primary_color)
	var accent: Color = identity.get("tile_accent", profile.accent_color)
	var depth: Color = identity.get("tile_depth", primary)
	var plate_alpha := float(identity.get("tile_plate_alpha", -1.0))
	var strong := plate_alpha >= 0.5
	if plate_alpha < 0.0:
		plate_alpha = 0.28
	var plate := tile.get_node_or_null("IdentityPlate") as ColorRect
	if plate == null:
		plate = ColorRect.new()
		plate.name = "IdentityPlate"
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.set_anchors_preset(Control.PRESET_FULL_RECT)
		tile.add_child(plate)
		tile.move_child(plate, 0)
	plate.color = Color(primary.r, primary.g, primary.b, plate_alpha)
	var wash := tile.get_node_or_null("IdentityDepth") as ColorRect
	if wash == null:
		wash = ColorRect.new()
		wash.name = "IdentityDepth"
		wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wash.set_anchors_preset(Control.PRESET_TOP_WIDE)
		wash.anchor_bottom = 0.46
		wash.offset_bottom = 0.0
		tile.add_child(wash)
		tile.move_child(wash, 1)
	wash.visible = strong
	wash.color = Color(depth.r, depth.g, depth.b, plate_alpha)
	var rail := tile.get_node_or_null("IdentityRail") as ColorRect
	if rail == null:
		rail = ColorRect.new()
		rail.name = "IdentityRail"
		rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rail.set_anchors_preset(Control.PRESET_LEFT_WIDE)
		rail.offset_right = 7.0
		tile.add_child(rail)
	rail.visible = strong
	rail.color = Color(accent.r, accent.g, accent.b, 0.95)
	var rule := tile.get_node_or_null("IdentityAccent") as ColorRect
	if rule == null:
		rule = ColorRect.new()
		rule.name = "IdentityAccent"
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rule.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		tile.add_child(rule)
	rule.offset_top = -10.0 if strong else -6.0
	rule.color = Color(accent.r, accent.g, accent.b, 0.96 if strong else 0.92)
	var ink := accent.lerp(Color.WHITE, 0.15)
	if fighter_id == "yin":
		ink = Color(0.968627, 0.952941, 0.909804)
	elif fighter_id == "yang":
		ink = Color(0.968627, 0.952941, 0.909804)
	elif fighter_id == "rosamere":
		ink = Color(1.0, 0.95, 0.97)
	tile.add_theme_color_override("font_color", ink)
	var name_l := tile.get_node_or_null("VBox/NameLabel") as Label
	if name_l != null:
		name_l.add_theme_color_override("font_color", ink)


func _on_tile_focused(index: int) -> void:
	_cursor = index
	_refresh()
	_schedule_preview_update(index, false)
	_set_tile_focus_visuals(index)


func _schedule_preview_update(index: int, lock_in: bool) -> void:
	_preview_pending_index = index
	_preview_pending_lock = lock_in
	if not is_node_ready():
		return
	call_deferred("_flush_preview_update")


func _flush_preview_update() -> void:
	if _preview_pending_index < 0:
		return
	var idx := _preview_pending_index
	var lock := _preview_pending_lock
	_preview_pending_index = -1
	_update_preview(idx, lock)


func _on_tile_pressed(index: int) -> void:
	_cursor = index
	var id: String = _roster[index]
	if _selecting_p2:
		_p2_pick = index
		_p2_body_variant = _allocate_body_variant_for_seat(id, 2)
	else:
		_p1_pick = index
		_p1_body_variant = _allocate_body_variant_for_seat(id, 1)
		_locked_p1 = true
	_refresh()
	_update_preview(index, true)


func _set_tile_focus_visuals(index: int) -> void:
	for i in _tiles.size():
		var tile: Button = _tiles[i]
		var sil := tile.get_node_or_null("VBox/Silhouette") as Control
		if sil and sil.has_method("set_focused"):
			sil.set_focused(i == index)
		tile.modulate = Color(1.15, 1.15, 1.2, 1.0) if i == index else Color(1, 1, 1, 1)


func _update_preview(index: int, lock_in: bool) -> void:
	_preview_generation += 1
	var gen := _preview_generation
	_preview_browse_count += 1
	_ensure_preview_host()
	if _preview_model == null or not is_instance_valid(_preview_model):
		_preview_failures += 1
		push_warning("SelectPreview: model host missing gen=%d" % gen)
		return
	if index < 0 or index >= _roster.size():
		return
	var id: String = _roster[index]
	# Wave020: after each full-roster sweep, hard-recycle preview host (owner P0 after ~6 browses).
	if _preview_browse_count > 0 and _preview_browse_count % 7 == 0:
		_recreate_preview_model()
		if gen != _preview_generation:
			return
		if _preview_model.has_method("refresh_viewport_texture"):
			_preview_model.refresh_viewport_texture(true)
	var data: Dictionary = GameState.load_fighter(id).duplicate()
	data["body_variant"] = _pending_body_variant
	data["collectible_review_form"] = _pending_story_skin if id in CampaignRuntime.progress.get("gray_routes", []) else "BASE"
	# Reuse cache when same fighter + same form + already renderable (hold/reselect).
	var same: bool = id == _preview_fighter_id
	var variant_same: bool = _preview_body_variant == _pending_body_variant
	var already_ok: bool = same and variant_same and _preview_model.has_method("is_visible_renderable_body") and bool(_preview_model.is_visible_renderable_body())
	if not already_ok:
		var ok := false
		if _preview_model.has_method("configure"):
			ok = bool(_preview_model.configure(data))
		if gen != _preview_generation:
			return  # superseded by newer cursor/select
		if not ok:
			_preview_failures += 1
			push_warning("SelectPreview: configure failed fighter=%s gen=%d — attempting heal/fallback" % [id, gen])
			if _preview_model.has_method("heal_visibility_if_needed"):
				_preview_model.heal_visibility_if_needed()
			# One hard recreate if still dead (corrupted SubViewport / stuck false).
			if not (_preview_model.has_method("is_visible_renderable_body") and _preview_model.is_visible_renderable_body()):
				_recreate_preview_model()
				if gen != _preview_generation:
					return
				if _preview_model.has_method("configure"):
					ok = bool(_preview_model.configure(data))
				if not ok:
					push_warning("SelectPreview: recoverable fallback still failed fighter=%s" % id)
	if gen != _preview_generation:
		return
	_preview_fighter_id = id
	_preview_body_variant = _pending_body_variant
	if _preview_model.has_method("set_presentation_context"):
		_preview_model.set_presentation_context("SELECT_PREVIEW")
	elif _preview_model.has_method("set_select_mode"):
		_preview_model.set_select_mode(true)
	if _preview_model.has_method("heal_visibility_if_needed"):
		_preview_model.heal_visibility_if_needed()
	if _preview_model.has_method("_enforce_exactly_one_visible_body"):
		_preview_model._enforce_exactly_one_visible_body()
	_emit_preview_visibility_telemetry()
	if lock_in and _preview_model.has_method("play_lock_in"):
		if _flourish != null and _flourish.is_active():
			_flourish.cancel_flourish()
		_preview_model.play_lock_in()
	elif _preview_model.has_method("play_selection_focus"):
		_preview_model.play_selection_focus()
	if _PresentationGates.showcase_flourish_enabled and _flourish != null:
		_flourish.bind_model(_preview_model)
		_flourish.set_fighter(id)
	if _motion_label != null:
		_motion_label.text = "Motion: %s" % ("ON" if GameState.motion_gestures_enabled else "OFF")
	_place_preview_model()


func _recreate_preview_model() -> void:
	var host := _preview_host()
	if host == null:
		return
	if _preview_model != null and is_instance_valid(_preview_model):
		_preview_model.free()
	_preview_model = MODEL_SCRIPT.new()
	_preview_model.name = "SelectModel"
	_preview_model.position = Vector2(150, 240)
	if _preview_model.has_method("set_presentation_context"):
		_preview_model.set_presentation_context("SELECT_PREVIEW")
	host.add_child(_preview_model)
	_preview_fighter_id = ""
	if _flourish != null:
		_flourish.bind_model(_preview_model)



func _emit_preview_visibility_telemetry() -> void:
	var telem = get_node_or_null("/root/Wave018VisibilityTelemetry")
	if telem == null or not telem.has_method("emit_select_row"):
		return
	var snap: Dictionary = {}
	if telem.has_method("snapshot_model"):
		snap = telem.snapshot_model(_preview_model)
	var expected: bool = visible and is_inside_tree() and _roster.size() > 0
	var inv: Dictionary = assert_preview_visibility_invariant()
	var rid: String = str(telem.emit_select_row({
		"selected_fighter_id": _preview_fighter_id,
		"preview_generation": _preview_generation,
		"preview_expected_visible": expected,
		"preview_root_valid": bool(snap.get("model_root_valid", _preview_model != null and is_instance_valid(_preview_model))),
		"preview_visible_in_tree": bool(snap.get("model_visible_in_tree", false)),
		"renderable_mesh_count": int(snap.get("renderable_mesh_count", 0)),
		"visible_renderable_mesh_count": int(snap.get("visible_renderable_mesh_count", 0)),
		"skeleton_valid": bool(snap.get("skeleton_valid", false)),
		"controller_valid": bool(snap.get("controller_valid", false)),
		"fallback_active": bool(snap.get("fallback_active", false)),
		"visibility_invariant_pass": bool(inv.get("PASS", false)),
	}))
	# Stash last record id for screenshot binding.
	set_meta("wave018_last_telemetry_record_id", rid)


func assert_preview_visibility_invariant() -> Dictionary:
	var expected := visible and is_inside_tree() and _roster.size() > 0
	var body_ok: bool = false
	if _preview_model != null and is_instance_valid(_preview_model) and _preview_model.has_method("is_visible_renderable_body"):
		body_ok = bool(_preview_model.is_visible_renderable_body())
	var bodies := 0
	if _preview_model != null and _preview_model.has_method("count_visible_bodies"):
		bodies = int(_preview_model.count_visible_bodies())
	var ghost: bool = expected and not body_ok
	var dup: bool = bodies > 1
	return {
		"FIGHTER_SHOULD_BE_PRESENT": expected,
		"VISIBLE_RENDERABLE_BODY": body_ok,
		"VISIBLE_BODY_COUNT": bodies,
		"GHOST": ghost,
		"DUPLICATE_BODY": dup,
		"PASS": (not expected) or (body_ok and not dup),
		"preview_fighter_id": _preview_fighter_id,
		"preview_failures": _preview_failures,
	}


func _refresh() -> void:
	_sync_gray_route_visibility()
	_sync_collection_controls()
	var p1: Dictionary = GameState.load_fighter(_roster[_p1_pick])
	var p2: Dictionary = GameState.load_fighter(_roster[_p2_pick])
	var focus_id: String = _roster[_cursor]
	var life: Dictionary = _CharacterLife.for_id(focus_id)
	var focus: Dictionary = GameState.load_fighter(focus_id)
	var profile = _Presentation.from_life_dict(focus_id, life, focus)
	if p1_name:
		var lock := " ✓" if _locked_p1 else ""
		p1_name.text = "P1: %s [%s]%s" % [p1.get("displayName", "?"), _p1_body_variant, lock]
	if p2_name:
		var lock2 := " ✓" if _locked_p2 else ""
		p2_name.text = "P2: %s [%s]%s%s" % [
			p2.get("displayName", "?"),
			_p2_body_variant,
			" (CPU)" if GameState.p2_is_cpu else "",
			lock2,
		]
	if detail:
		var traits: PackedStringArray = profile.personality_traits
		var element := str(focus.get("element", "")).capitalize()
		var element_mark := "◆"
		match element.to_lower():
			"fire", "ember":
				element_mark = "▲"
			"ice", "water":
				element_mark = "●"
			"wind", "air":
				element_mark = "◇"
			"void", "dark":
				element_mark = "■"
			"earth", "metal":
				element_mark = "■"
			"electric", "lightning":
				element_mark = "⚡"
			_:
				element_mark = "◆"
		detail.text = "%s  ·  %s\n%s\n\"%s\"\n%s %s | Wt %d · Run %d · Jump %d\nSig: %s" % [
			profile.power_identity,
			profile.select_archetype,
			" · ".join(traits),
			profile.selection_line,
			element_mark,
			element,
			int(focus.get("weight", 0)),
			int(focus.get("runSpeed", 0)),
			int(focus.get("jumpStrength", 0)),
			focus.get("signatureMove", ""),
		]
	if ready_label:
		ready_label.text = _readiness_message(p1, p2, profile)
	_update_start_match_cta()
	if _art_overlay and _art_overlay.has_method("set_fighter") and _roster.size() > _cursor:
		_art_overlay.set_fighter(_roster[_cursor], focus)


func _readiness_message(p1: Dictionary, p2: Dictionary, profile) -> String:
	var missing: PackedStringArray = PackedStringArray()
	if not _locked_p1:
		missing.append("Lock In P1")
	if not _locked_p2:
		if GameState.p2_is_cpu:
			missing.append("Lock In CPU opponent")
		else:
			missing.append("Lock In P2")
	if missing.is_empty():
		return "Ready — %s  vs  %s. Press CONTINUE TO STAGE." % [
			p1.get("displayName", "?"),
			p2.get("displayName", "?"),
		]
	if _selecting_p2:
		return "Selecting P2 — %s. Missing: %s" % [profile.display_name, ", ".join(missing)]
	return "%s — %s. Missing: %s" % [profile.display_name, profile.combat_fantasy, ", ".join(missing)]


func _update_start_match_cta() -> void:
	var ready := can_start_match()
	if start_match_btn:
		start_match_btn.disabled = not ready
		start_match_btn.visible = true
		start_match_btn.modulate = Color(1.15, 1.05, 0.75, 1.0) if ready else Color(0.7, 0.7, 0.75, 0.85)
		start_match_btn.text = "CONTINUE TO STAGE" if ready else "CONTINUE TO STAGE — lock in both"
	if lock_in_btn:
		if not _locked_p1:
			lock_in_btn.text = "Lock In P1"
		elif not _locked_p2:
			lock_in_btn.text = "Lock In P2" if not GameState.p2_is_cpu else "Lock In CPU"
		else:
			lock_in_btn.text = "Re-lock"


func can_start_match() -> bool:
	return _locked_p1 and _locked_p2 and _roster.size() >= 2


func assert_start_match_cta() -> Dictionary:
	## Kept name for PR #102 harness compatibility; CTA is now CONTINUE TO STAGE.
	_layout_action_bar_safe()
	var btn := start_match_btn
	var bar := action_bar
	var vp := get_viewport().get_visible_rect()
	var btn_rect := Rect2()
	var bar_rect := Rect2()
	if btn:
		btn_rect = btn.get_global_rect()
	if bar:
		bar_rect = bar.get_global_rect()
	var in_safe := btn != null and btn.visible and btn_rect.position.y + btn_rect.size.y <= vp.size.y - 8.0
	var not_below := bar != null and bar_rect.position.y >= 0.0
	var text := str(btn.text) if btn else ""
	var truthful := text.contains("CONTINUE TO STAGE") or text.contains("CHOOSE STAGE")
	var no_false_start := not text.contains("START MATCH")
	return {
		"START_MATCH_VISIBLE": btn != null and btn.visible,
		"START_MATCH_IN_SAFE_AREA": in_safe and not_below,
		"FIGHTER_SELECT_CTA_TEXT": text,
		"FIGHTER_SELECT_CTA_TRUTHFUL": truthful and no_false_start,
		"FIGHTER_SELECT_CTA_ROUTES_TO_STAGE_SELECT": true,
		"CAN_START": can_start_match(),
		"LOCKED_P1": _locked_p1,
		"LOCKED_P2": _locked_p2,
		"PASS": btn != null and btn.visible and in_safe and truthful and no_false_start,
	}


func _on_toggle_cpu_pressed() -> void:
	GameState.p2_is_cpu = not GameState.p2_is_cpu
	if GameState.p2_is_cpu and _locked_p1 and not _locked_p2:
		# CPU opponent can be locked immediately after P1.
		pass
	_refresh()


func _on_lock_in_pressed() -> void:
	_on_next_player_pressed()


func _on_next_player_pressed() -> void:
	if not _locked_p1:
		_p1_pick = _cursor
		_p1_story_skin = _pending_story_skin
		_p1_body_variant = _allocate_body_variant_for_seat(_roster[_p1_pick], 1)
		_locked_p1 = true
		_selecting_p2 = true
		if GameState.p2_is_cpu:
			# Auto-offer CPU lock on same confirm path clarity via label; still require Lock In CPU.
			pass
		_announce_lock(1, _roster[_p1_pick])
		_refresh()
		_update_preview(_cursor, true)
		return
	if not _locked_p2:
		_p2_pick = _cursor
		_p2_story_skin = _pending_story_skin
		_p2_body_variant = _allocate_body_variant_for_seat(_roster[_p2_pick], 2)
		_locked_p2 = true
		_selecting_p2 = false
		_announce_lock(2, _roster[_p2_pick])
		_refresh()
		_update_preview(_cursor, true)
		if start_match_btn and can_start_match():
			start_match_btn.grab_focus()
		return
	# Already fully locked — Lock In re-opens P2 for change.
	_locked_p2 = false
	_selecting_p2 = true
	_refresh()


func _on_start_match_pressed() -> void:
	if not can_start_match():
		_refresh()
		return
	GameState.p1_fighter_id = _roster[_p1_pick]
	GameState.p2_fighter_id = _roster[_p2_pick]
	GameState.p1_story_skin = _p1_story_skin
	GameState.p2_story_skin = _p2_story_skin
	GameState.p1_body_variant = _p1_body_variant
	GameState.p2_body_variant = _p2_body_variant
	GameState.p1_ready = true
	GameState.p2_ready = true
	_teardown_preview()
	SceneRouter.go("stage_select")


func match_setup_payload() -> Dictionary:
	## Godot / PartyLink seat payload: fighter_id + body_variant + seat_id.
	return {
		"seats": [
			{"fighter_id": _roster[_p1_pick] if _roster.size() else "", "body_variant": _p1_body_variant, "seat_id": 0},
			{"fighter_id": _roster[_p2_pick] if _roster.size() else "", "body_variant": _p2_body_variant, "seat_id": 1},
		],
	}

func get_showcase_flourish_counters() -> Dictionary:
	if _flourish == null:
		return {}
	return _flourish.counters()


func _ensure_lockin_callout() -> void:
	if _lockin_callout != null:
		return
	_lockin_callout = _Callout.new()
	_lockin_callout.name = "LockinNameCallout"
	add_child(_lockin_callout)


func _announce_lock(slot: int, fighter_id: String) -> Dictionary:
	preload("res://scripts/audio/v1_candidate_sfx.gd").play_event(fighter_id, "select", self)
	var announced := _Announcer.announce_lock(slot, fighter_id, self, false)
	if _lockin_callout != null and _lockin_callout.has_method("play") and bool(announced.get("announced", false)):
		_lockin_callout.play(fighter_id)
	return announced


func _ensure_art_review_overlay() -> void:
	## ART SOURCE counts stay behind explicit dev chrome.
	## Roster Art Review remains the door into that surface.
	if not _AssetResolver.staging_review_enabled():
		return
	if action_bar != null and action_bar.get_node_or_null("RosterArtReview") == null:
		var review_btn := Button.new()
		review_btn.name = "RosterArtReview"
		review_btn.text = "Roster Art Review"
		review_btn.pressed.connect(func() -> void: SceneRouter.go_roster_art_review())
		action_bar.add_child(review_btn)
	if not _AssetResolver.player_dev_chrome_enabled():
		return
	if _art_overlay != null:
		return
	_art_overlay = _ArtOverlay.new()
	_art_overlay.name = "ArtSourceReviewOverlay"
	add_child(_art_overlay)


func on_back() -> void:
	if _locked_p2:
		_locked_p2 = false
		_selecting_p2 = true
		_refresh()
	elif _selecting_p2 or _locked_p1:
		_selecting_p2 = false
		_locked_p1 = false
		_refresh()
	else:
		_teardown_preview()
		SceneRouter.go("ruleset")
