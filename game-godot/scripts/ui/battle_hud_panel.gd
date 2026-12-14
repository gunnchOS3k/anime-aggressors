extends Control
class_name BattleHudPanel

## Compact stock / % / aura meters — VXP-2 AURA FORGE skin alignment.

const Vxp2BrandScript = preload("res://scripts/vxp2/vxp2_brand.gd")

var _name_label: Label
var _pct_label: Label
var _stock_row: HBoxContainer
var _aura_bar: ProgressBar
var _shield_bar: ProgressBar
var _shield_label: Label
var _stock_pips: Array = []
var _max_stocks: int = 3
var _accent: Color = Color(0.95, 0.55, 0.2)
var _panel_bg: PanelContainer

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()

func _build() -> void:
	_panel_bg = PanelContainer.new()
	_panel_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.05, 0.08, 0.14, 0.94)
	panel_style.border_color = Vxp2BrandScript.COLOR_GOLD
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(6)
	panel_style.content_margin_left = 10
	panel_style.content_margin_right = 10
	panel_style.content_margin_top = 8
	panel_style.content_margin_bottom = 8
	_panel_bg.add_theme_stylebox_override("panel", panel_style)
	_panel_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_panel_bg)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 4)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel_bg.add_child(root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	root.add_child(top)

	_name_label = Label.new()
	_name_label.add_theme_font_size_override("font_size", Vxp2BrandScript.TYPE_HUD)
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_name_label)

	_pct_label = Label.new()
	_pct_label.add_theme_font_size_override("font_size", Vxp2BrandScript.TYPE_HUD_PCT)
	_pct_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(_pct_label)

	_stock_row = HBoxContainer.new()
	_stock_row.add_theme_constant_override("separation", 6)
	root.add_child(_stock_row)

	_aura_bar = ProgressBar.new()
	_aura_bar.max_value = 100.0
	_aura_bar.show_percentage = false
	_aura_bar.custom_minimum_size = Vector2(0, 10)
	_aura_bar.tooltip_text = "Aura"
	var aura_lbl := Label.new()
	aura_lbl.text = "AURA"
	aura_lbl.add_theme_font_size_override("font_size", 9)
	aura_lbl.modulate = Color(1, 1, 1, 0.95)
	aura_lbl.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0))
	root.add_child(aura_lbl)
	root.add_child(_aura_bar)

	_shield_bar = ProgressBar.new()
	_shield_bar.max_value = 100.0
	_shield_bar.show_percentage = false
	_shield_bar.custom_minimum_size = Vector2(0, 6)
	_shield_bar.modulate = Color(0.45, 0.75, 1.0, 0.85)
	root.add_child(_shield_bar)
	_shield_label = Label.new()
	_shield_label.add_theme_font_size_override("font_size", 9)
	root.add_child(_shield_label)

func configure(display_name: String, accent: Color, max_stocks: int, align_right: bool = false) -> void:
	_accent = accent
	_max_stocks = maxi(1, max_stocks)
	if _name_label:
		_name_label.text = display_name
		var name_color := accent.lerp(Color.WHITE, 0.82)
		_name_label.add_theme_color_override("font_color", name_color)
		_name_label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 1))
		_name_label.add_theme_constant_override("outline_size", 6)
		_pct_label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 1))
		_pct_label.add_theme_constant_override("outline_size", 6)
	if align_right and _name_label:
		_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_rebuild_pips()

func _rebuild_pips() -> void:
	for c in _stock_row.get_children():
		c.queue_free()
	_stock_pips.clear()
	for i in _max_stocks:
		# Diamond pip — shape cue beyond color-only stock count.
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(12, 12)
		pip.color = _accent
		pip.rotation_degrees = 45.0
		_stock_row.add_child(pip)
		_stock_pips.append(pip)

func update_from_fighter(f: Node) -> void:
	if f == null:
		return
	var pct: float = float(f.damage_percent) if "damage_percent" in f else 0.0
	var stocks: int = int(f.stocks) if "stocks" in f else 0
	var aura: float = float(f.aura) if "aura" in f else 0.0
	var shield: float = float(f.shield_health) if "shield_health" in f else 100.0
	if _pct_label:
		_pct_label.text = "%.1f%%" % pct
		var heat := clampf(pct / 120.0, 0.0, 1.0)
		_pct_label.add_theme_color_override("font_color", Color(1.0, 1.0 - heat * 0.55, 1.0 - heat * 0.7))
	if _aura_bar:
		_aura_bar.value = aura
		var fill := StyleBoxFlat.new()
		fill.bg_color = _accent
		_aura_bar.add_theme_stylebox_override("fill", fill)
	if _shield_bar:
		var maximum: float = float(f.data.get("shieldProfile", {}).get("maxHealth",100)) if "data" in f else 100.0
		var ratio := clampf(shield/maxf(.001,maximum),0,1)
		_shield_bar.value = ratio*100.0
		_shield_bar.visible = ratio < .995 or bool(f.shielding)
		var status := "HEALTHY"
		if "_guard_presentation" in f and f._guard_presentation != null:status = str(f._guard_presentation.snapshot().stage).to_upper()
		if f.state_machine.current_state == "shield_break":status = "BROKEN · RECOVERING"
		elif "shield_break_8c" in f and not f.shield_break_8c.guard_allowed():status = "RELEASE GUARD"
		_shield_label.text = "GUARD %d%% · %s" % [roundi(ratio*100),status]
		_shield_label.visible = _shield_bar.visible
	for i in _stock_pips.size():
		var pip: ColorRect = _stock_pips[i]
		pip.modulate = Color(1, 1, 1, 1) if i < stocks else Color(1, 1, 1, 0.18)
