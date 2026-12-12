extends Node2D
const _FrameDataTable = preload("res://scripts/combat/frame_data_table.gd")
const _DataLoader = preload("res://scripts/data/data_loader.gd")
const _BattleSim = preload("res://scripts/battle/battle_sim.gd")
const _FighterStates = preload("res://scripts/fighters/fighter_states.gd")

@onready var fighters_root: Node2D = $Fighters
@onready var stage_root: Node2D = $Stage
@onready var hud: CanvasLayer = $HUD

var fighter1
var fighter2
var _debug_hud
var _battle_sim
var _hit_log: Label
var _combo_p1: int = 0
var _combo_activation := -1
var _combo_seen:Dictionary={}
var _paused := false
var _slow_mo := false
var _freeze := false
var _frame_overlay: Label

const FIGHTER_SCENE := preload("res://scenes/fighters/Fighter.tscn")
const DEBUG_HUD_SCENE := preload("res://scenes/ui/DebugHud.tscn")
const MOVE_LIST_PANEL := preload("res://scripts/ui/move_list_panel.gd")
const MOVE_BROWSER := preload("res://scripts/training/move_browser.gd")
const _PinSuccess := preload("res://scripts/training/pin_success.gd")

var _move_list_panel: Control
var _move_browser: Control
var _pin_reminder: Label
var _pinned_entry: Dictionary = {}
var _move_list_btn: Button
var _pause_panel: PanelContainer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if GameState.has_method("begin_training") and str(GameState.mode) != "training":
		GameState.begin_training()
	_build_stage()
	_spawn_fighters()
	_battle_sim = _BattleSim.new()
	add_child(_battle_sim)
	_battle_sim.bind_fighters([fighter1, fighter2])
	var rules = load("res://scripts/combat/competitive_rules.gd")
	var show_debug := true
	if rules != null:
		show_debug = bool(rules.show_debug_hud(GameState))
	if show_debug:
		_debug_hud = DEBUG_HUD_SCENE.instantiate()
		add_child(_debug_hud)
		_debug_hud.bind_fighters([fighter1, fighter2])
		_debug_hud.visible_debug = true
		if _debug_hud.has_node("Panel"):
			_debug_hud.get_node("Panel").visible = true
	_hit_log = get_node_or_null("%HitLog") as Label
	_update_help()
	_ensure_frame_overlay()
	_ensure_move_list_access()
	_ensure_move_browser()


func _ensure_move_list_access() -> void:
	if _move_list_btn != null:
		return
	_move_list_btn = Button.new()
	_move_list_btn.text = "Move List / Command Guide"
	_move_list_btn.position = Vector2(24, 48)
	_move_list_btn.process_mode = Node.PROCESS_MODE_ALWAYS
	_move_list_btn.pressed.connect(_open_training_move_list)
	if hud:
		hud.add_child(_move_list_btn)
	_pin_reminder = Label.new()
	_pin_reminder.position = Vector2(24, 88)
	_pin_reminder.add_theme_font_size_override("font_size", 15)
	_pin_reminder.modulate = Color(1.0, 0.88, 0.4)
	_pin_reminder.process_mode = Node.PROCESS_MODE_ALWAYS
	if hud:
		hud.add_child(_pin_reminder)


func _ensure_move_browser() -> void:
	if _move_browser != null:
		return
	_move_browser = MOVE_BROWSER.new()
	_move_browser.name = "TrainingMoveBrowser"
	_move_browser.process_mode = Node.PROCESS_MODE_ALWAYS
	if hud:
		hud.add_child(_move_browser)
	else:
		add_child(_move_browser)
	if _move_browser.has_signal("play_requested"):
		_move_browser.play_requested.connect(_on_browser_play)
	if fighter1 != null and "fighter_id" in fighter1 and _move_browser.has_method("bind_fighter"):
		_move_browser.bind_fighter(str(fighter1.fighter_id))


func _on_browser_play(fid: String, move_id: String, aura_amount: float, facing: int) -> void:
	if fighter1 == null:
		return
	if fighter1.has_method("training_play_move"):
		var played: Dictionary = fighter1.training_play_move(move_id, aura_amount, facing)
		if _move_browser != null and _move_browser.has_method("report_result"):
			var move: Dictionary = fighter1._current_move if "_current_move" in fighter1 else {}
			var fb: Dictionary = move.get("feedback", {})
			_move_browser.report_result({
				"result": played.get("active", move_id),
				"hitstop_frames": fb.get("hitstop_frames", move.get("hitstop_frames", 0)),
				"damage": move.get("damage", 0),
				"base_knockback": move.get("base_knockback", 0),
				"vfx_event": fb.get("vfx_event", ""),
				"sfx_event": fb.get("sfx_event", ""),
				"particle_profile": fb.get("particle_profile", ""),
			})


func _open_training_move_list() -> void:
	TouchInputManager._sync_overlay()
	if _move_list_panel == null or not is_instance_valid(_move_list_panel):
		_move_list_panel = MOVE_LIST_PANEL.new()
		_move_list_panel.name = "TrainingMoveList"
		_move_list_panel.process_mode = Node.PROCESS_MODE_ALWAYS
		if hud:
			hud.add_child(_move_list_panel)
		else:
			add_child(_move_list_panel)
		_move_list_panel.pin_requested.connect(_on_training_pin)
	var fid := str(GameState.p1_fighter_id) if GameState.p1_fighter_id else "ember-vale"
	if fighter1 != null and "fighter_id" in fighter1:
		fid = str(fighter1.fighter_id)
	_move_list_panel.open_for_fighter(fid)


func _on_training_pin(entry: Dictionary) -> void:
	_pinned_entry = entry.duplicate(true)
	_bind_resolved_move_pin()
	if _pin_reminder:
		_pin_reminder.text = _PinSuccess.pinned_prompt(_pinned_entry)
		_pin_reminder.visible = true


func _bind_resolved_move_pin() -> void:
	if fighter1 == null or not ("move_runner" in fighter1):
		return
	var runner = fighter1.move_runner
	if runner == null or not runner.has_signal("move_started"):
		return
	if not runner.move_started.is_connected(_on_resolved_move_started):
		runner.move_started.connect(_on_resolved_move_started)


func _on_resolved_move_started(move_id: String) -> void:
	if _pinned_entry.is_empty() or _pin_reminder == null:
		return
	if not _PinSuccess.matches(_pinned_entry, move_id):
		return
	_pin_reminder.text = _PinSuccess.success_line(_pinned_entry)
	_pin_reminder.visible = true

func _build_stage() -> void:
	var stage_id := GameState.stage_id if GameState.stage_id != "" else "training-grid"
	var stage_data: Dictionary = GameState.load_stage(stage_id)
	if str(stage_data.get("id", "")) == "":
		stage_data["id"] = stage_id
	var builder = load("res://scripts/battle/stage_procedural_builder.gd")
	builder.build(stage_root, stage_data, false)

func _spawn_fighters() -> void:
	var stage_data: Dictionary = GameState.load_stage(GameState.stage_id if GameState.stage_id != "" else "training-grid")
	var main: Dictionary = stage_data.get("mainPlatform", {})
	var s1 := Vector2(-180, 200)
	var s2 := Vector2(180, 200)
	fighter1 = FIGHTER_SCENE.instantiate()
	fighter2 = FIGHTER_SCENE.instantiate()
	fighters_root.add_child(fighter1)
	fighters_root.add_child(fighter2)
	fighter1.configure(GameState.p1_fighter_id, 1, false, 99, s1)
	fighter2.configure(GameState.p2_fighter_id, 2, false, 99, s2)
	fighter2.dummy_mode = GameState.training_dummy_mode
	fighter2.is_cpu = GameState.training_dummy_mode == "cpu"
	if fighter2.is_cpu:
		fighter2.cpu.setup(fighter2, GameState.cpu_level)
	fighter1.global_position = s1
	fighter2.global_position = s2
	for f in [fighter1, fighter2]:
		f.platform_half_width = float(main.get("width", 800)) / 2.0
		f.platform_center_x = float(main.get("x", 0))
		if f.has_method("ensure_visible_presentation"):
			f.ensure_visible_presentation()
		if f.model_3d != null and f.model_3d.has_method("heal_visibility_if_needed"):
			f.model_3d.heal_visibility_if_needed()
	_connect_hits(fighter1, fighter2)
	_connect_hits(fighter2, fighter1)
	fighter2.hit_landed.connect(_on_dummy_hit)
	fighter2.state_machine.state_changed.connect(_on_dummy_control_state)
	fighter1.grab_event.connect(_on_grab)
	fighter2.grab_event.connect(_on_grab)

func _connect_hits(attacker, defender) -> void:
	var hb: Area2D = attacker.get_node("Hitbox")
	var hurt: Area2D = defender.get_node("Hurtbox")
	hb.area_entered.connect(func(area: Area2D):
		if area != hurt or not hb.monitoring or not attacker.move_runner.is_active_phase():
			return
		var move = attacker._current_move
		if move.is_empty():
			move = _DataLoader.find_move(attacker.move_manifest, attacker.move_runner.current_move_id())
		if move.is_empty() or move.get("move_id") == "grab":
			return
		attacker.hit_resolver.resolve(attacker, defender, move, attacker.damage_percent)
	)

func _on_dummy_hit(info: Dictionary) -> void:
	var event_id:=str(info.get("combat_event_id",""))
	if not bool(info.get("confirmed_contact",false)) or event_id.is_empty() or _combo_seen.has(event_id):return
	_combo_seen[event_id]=true
	if _combo_seen.size()>64:_combo_seen.erase(_combo_seen.keys()[0])
	var result:=str(info.get("contact_result",""))
	if result!="hit" or bool(info.get("blocked",false)) or bool(info.get("armor_block",false)):
		_combo_p1 = 0
		_combo_activation=-1
		_log("%s %s" % [result.to_upper(),str(info.get("move_id",""))])
		return
	var activation:=int(info.get("attack_activation_id",-1))
	if not bool(info.get("defender_in_hitstun_before",false)) or _combo_p1==0:
		_combo_p1=1
	elif activation>=0 and activation!=_combo_activation:
		_combo_p1 += 1
	_combo_activation=activation
	var hint:=_authored_link_hint(info)
	_log("HIT %s combo:%d%s" % [info.get("move_id", "?"), _combo_p1," · "+hint if not hint.is_empty() else ""])

func _on_dummy_control_state(_from:String,to:String) -> void:
	if _combo_p1>0 and not _FighterStates.locks_actions(to):
		_combo_p1=0;_combo_activation=-1
		_log("Opponent recovered. Combo ended.")

func _authored_link_hint(info:Dictionary) -> String:
	if not is_instance_valid(fighter1) or fighter1.move_runner==null:return ""
	var runner=fighter1.move_runner
	if not runner.active or int(info.get("attack_activation_id",-1))!=runner.activation_id or str(info.get("contact_owner",""))!="melee":return ""
	for window in runner.move_data.get("cancel_windows",[]):
		if str(window.get("requires",""))!="hit_confirm" or str(window.get("to","")).is_empty() or runner.total_frame>int(window.get("end",-1)):continue
		var next_move:Dictionary=_DataLoader.find_move(fighter1.move_manifest,str(window.to))
		var command:=str(next_move.get("input_command",""))
		var input_label:=str({"attack_neutral":"Attack","attack_up":"Up + Attack","attack_down":"Down + Attack","attack_forward":"Side + Attack","attack_dash":"Dash + Attack"}.get(command,""))
		if not input_label.is_empty():return "On-hit link: "+input_label
	return ""

func _on_grab(info: Dictionary) -> void:
	_log("GRAB %s" % info.get("result", "?"))

func _log(msg: String) -> void:
	if _hit_log:
		_hit_log.text = msg
	if _debug_hud:
		_debug_hud.push_log(msg)

func _update_help() -> void:
	if _hit_log:
		_hit_log.text = "Training — F1 HUD F2 hit | Pause: Esc/Back/Touch II | Move List | F3 pos F4 dmg F5 aura F7 clear F8 dummy F9 pause F10 slow F11 freeze F12 step"


func _toggle_pause() -> void:
	_paused = not _paused
	get_tree().paused = _paused
	if _battle_sim:
		_battle_sim.set_paused(_paused)
	if fighter1:
		fighter1.controls_enabled = not _paused
		if _paused:
			fighter1.velocity = Vector2.ZERO
	if fighter2:
		fighter2.controls_enabled = not _paused
		if _paused:
			fighter2.velocity = Vector2.ZERO
	_ensure_pause_panel()
	if _pause_panel:
		_pause_panel.process_mode = Node.PROCESS_MODE_ALWAYS
		_pause_panel.visible = _paused
	if _move_list_panel != null and is_instance_valid(_move_list_panel) and _move_list_panel.visible and _paused:
		_move_list_panel.close_panel()
	process_mode = Node.PROCESS_MODE_ALWAYS
	TouchInputManager._sync_overlay()
	_log("PAUSED" if _paused else "RESUMED")


func _ensure_pause_panel() -> void:
	if _pause_panel:
		return
	_pause_panel = PanelContainer.new()
	_pause_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_pause_panel.custom_minimum_size = Vector2(420, 220)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.09, 0.16, 0.94)
	style.border_color = Color(0.95, 0.75, 0.2, 1.0)
	style.set_border_width_all(3)
	style.set_content_margin_all(18)
	_pause_panel.add_theme_stylebox_override("panel", style)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	var title := Label.new()
	title.text = "Training Paused"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	v.add_child(title)
	var resume_btn := Button.new()
	resume_btn.text = "Resume"
	resume_btn.pressed.connect(_toggle_pause)
	v.add_child(resume_btn)
	var move_list_btn := Button.new()
	move_list_btn.text = "Move List / Command Guide"
	move_list_btn.pressed.connect(_open_training_move_list)
	v.add_child(move_list_btn)
	var menu_btn := Button.new()
	menu_btn.text = "Return to Training Menu"
	menu_btn.pressed.connect(_on_training_pause_return)
	v.add_child(menu_btn)
	_pause_panel.add_child(v)
	if hud:
		hud.add_child(_pause_panel)
	else:
		add_child(_pause_panel)
	_pause_panel.visible = false


func _on_training_pause_return() -> void:
	_paused = false
	get_tree().paused = false
	if _battle_sim:
		_battle_sim.set_paused(false)
	Engine.time_scale = 1.0
	if _pause_panel:
		_pause_panel.visible = false
	process_mode = Node.PROCESS_MODE_INHERIT
	TouchInputManager._sync_overlay()
	SceneRouter.go("training")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_F3:
				fighter1.reset_position()
				fighter2.reset_position()
			KEY_F4:
				fighter1.reset_damage()
				fighter2.reset_damage()
				_combo_p1 = 0
			KEY_F5:
				fighter1.fill_aura()
			KEY_F7:
				fighter1.clear_aura()
			KEY_F8:
				_cycle_dummy()
			KEY_F9:
				_toggle_pause()
			KEY_F10:
				_slow_mo = not _slow_mo
				Engine.time_scale = 0.35 if _slow_mo else 1.0
				_log("SLOW-MO" if _slow_mo else "NORMAL SPEED")
			KEY_F11:
				_freeze = not _freeze
				_battle_sim.set_freeze(_freeze)
				fighter1.controls_enabled = not _freeze
				fighter2.controls_enabled = not _freeze
				_log("FREEZE" if _freeze else "UNFREEZE")
			KEY_F12:
				if _freeze or _paused:
					_battle_sim.step_frame()
					_log("STEP 1 FRAME")
	if event.is_action_pressed("ui_cancel"):
		_ensure_pause_panel()
		_toggle_pause()
		get_viewport().set_input_as_handled()
		return
	if _paused and event.is_action_pressed("ui_accept"):
		_toggle_pause()
		get_viewport().set_input_as_handled()

func _cycle_dummy() -> void:
	var modes := ["idle", "shield", "jump", "attack", "cpu", "di_in", "di_out"]
	var idx := modes.find(fighter2.dummy_mode)
	idx = (idx + 1) % modes.size()
	fighter2.dummy_mode = modes[idx]
	fighter2.is_cpu = fighter2.dummy_mode == "cpu"
	_log("Dummy: %s" % fighter2.dummy_mode)


func _ensure_frame_overlay() -> void:
	if _frame_overlay != null:
		return
	_frame_overlay = Label.new()
	_frame_overlay.name = "FrameDataOverlay"
	_frame_overlay.position = Vector2(24, 86)
	_frame_overlay.add_theme_font_size_override("font_size", 16)
	if hud:
		hud.add_child(_frame_overlay)
	else:
		add_child(_frame_overlay)


func _process(_delta: float) -> void:
	if _frame_overlay == null or fighter1 == null:
		return
	var move: Dictionary = fighter1._current_move if "_current_move" in fighter1 else {}
	if move.is_empty() and fighter1.move_manifest:
		move = _DataLoader.find_move(fighter1.move_manifest, fighter1.move_runner.current_move_id() if fighter1.move_runner else "")
	_frame_overlay.text = _FrameDataTable.overlay_line(move, fighter1.move_runner)
