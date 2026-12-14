extends "res://scripts/ui/console_menu_base.gd"

## Wave020 CP2: Victory / Results uses canonical fighter portrait (baked Model3D).
## VXP-2: AURA FORGE victory chrome + a11y-aware celebration.

const PORTRAIT_SCRIPT = preload("res://scripts/ui/fighter_card_portrait.gd")
const _AssetResolver = preload("res://scripts/visual/fighter_asset_resolver.gd")
const _PresentationContext = preload("res://scripts/visual/presentation_context.gd")
const Vxp2BrandScript = preload("res://scripts/vxp2/vxp2_brand.gd")
const Vxp2A11yScript = preload("res://scripts/vxp2/vxp2_accessibility_chrome.gd")
const Vxp2GlyphScript = preload("res://scripts/vxp2/vxp2_glyph_strip.gd")

@onready var rematch_btn: Button = $VBox/Rematch
@onready var change_fighters_btn: Button = $VBox/ChangeFighters
@onready var change_stage_btn: Button = $VBox/ChangeStage
@onready var victory_portrait: TextureRect = $VBox/VictoryPortrait

var _victory_fighter_id: String = ""
var _victory_canonical: bool = false


func _ready() -> void:
	# Navigation out of a paused BattleScene must not leave Results inert.
	if get_tree() != null and get_tree().paused:
		get_tree().paused = false
	_ensure_results_feedback_button()
	super._ready()
	Vxp2BrandScript.apply_surface_chrome(self, {"title_size": Vxp2BrandScript.TYPE_HERO})
	_ready_display()
	if not LanSession.role.is_empty():
		rematch_btn.text = "Ready for LAN rematch"
		change_fighters_btn.visible = false
		change_stage_btn.visible = false
	Vxp2GlyphScript.attach(self, ["confirm", "back"])
	Vxp2A11yScript.apply(self)


func _ready_display() -> void:
	var winner := GameState.last_winner_slot
	var name := "P%d" % winner
	var fid := ""
	var variant := "male"
	if winner == 1:
		fid = str(GameState.p1_fighter_id)
		variant = str(GameState.p1_body_variant)
		name = GameState.load_fighter(fid).get("displayName", name)
	elif winner == 2:
		fid = str(GameState.p2_fighter_id)
		variant = str(GameState.p2_body_variant)
		name = GameState.load_fighter(fid).get("displayName", name)
	elif not str(GameState.p1_fighter_id).is_empty():
		# Fallback when slot unset — still show P1 canonical art for harness paths.
		fid = str(GameState.p1_fighter_id)
		name = GameState.load_fighter(fid).get("displayName", name)
	_configure_victory_portrait(fid, variant)
	if GameState.mode == "story":
		var receipt: Dictionary = CampaignRuntime.last_result
		if winner == 1 and receipt.get("objective_contract") == "FIRST_LOSS":
			for chapter in CampaignRuntime.route_data(str(receipt.get("route_id",""))).get("nodes", []):
				if chapter["id"] == receipt.get("node_id"):
					var aftermath := Label.new()
					aftermath.name = "FirstLossAftermath"
					aftermath.position = Vector2(80, 570)
					aftermath.size = Vector2(1120, 95)
					aftermath.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					aftermath.text = "Draft Story · " + str(chapter.get("consequence",{}).get("aftermath","")) + "\nRoute-local loss. Ultimate fate remains under owner review."
					add_child(aftermath)

		if title_label:
			title_label.text = "Encounter Complete" if winner == 1 else "Encounter Lost — Try Again"
		if rematch_btn:
			rematch_btn.text = "Return to Story" if winner == 1 else "Retry Encounter"
		if change_fighters_btn:
			change_fighters_btn.visible = false
		if change_stage_btn:
			change_stage_btn.visible = false
		if not bool(receipt.get("advanced", false)) and winner == 1 and not bool(receipt.get("replay", false)) and title_label:
			title_label.text = "Progress could not be saved — Return to Story"
	elif GameState.arcade_active or GameState.mode == "arcade":
		var bout := GameState.arcade_index + 1
		var total := GameState.ARCADE_LADDER.size()
		if GameState.arcade_complete:
			if title_label:
				title_label.text = "Arcade Clear! (%d/%d)" % [GameState.arcade_wins, total]
		elif GameState.arcade_failed:
			if title_label:
				title_label.text = "Arcade Fail — %s wins bout" % name
		elif winner == 1:
			if title_label:
				title_label.text = "%s wins! Next bout %d/%d" % [name, mini(bout + 1, total), total]
			if rematch_btn:
				rematch_btn.text = "Continue Ladder"
		else:
			if title_label:
				title_label.text = "Defeated by %s (bout %d/%d)" % [name, bout, total]
			if rematch_btn:
				rematch_btn.text = "Retry Bout"
		if change_fighters_btn:
			change_fighters_btn.visible = false
		if change_stage_btn:
			change_stage_btn.visible = false
	elif GameState.mode == "challenges":
		var done := GameState.completed_challenges.has(GameState.challenge_id)
		if title_label:
			if done:
				title_label.text = "Challenge Complete — %s" % GameState.challenge_id
			else:
				title_label.text = "Challenge Result — %s" % name
		if rematch_btn and GameState.challenge_objective == "wins" and not done:
			rematch_btn.text = "Continue Challenge"
	elif title_label:
		title_label.text = "%s Wins!" % name
	_play_results_celebration()


func _configure_victory_portrait(fighter_id: String, body_variant: String = "male") -> void:
	_victory_fighter_id = fighter_id
	_victory_canonical = false
	if victory_portrait == null or fighter_id.is_empty():
		return
	var presentation: Dictionary = _AssetResolver.resolve_presentation(
		fighter_id, _AssetResolver.CTX_VICTORY
	)
	_victory_canonical = bool(presentation.get("is_current_canonical", false))
	if not _victory_canonical:
		_AssetResolver.PLAYER_VISIBLE_LEGACY_VICTORY_OCCURRENCES += 1
	var accent := Color(1.0, 0.85, 0.3)
	var data: Dictionary = GameState.load_fighter(fighter_id)
	accent = Color(data.get("color", accent))
	if victory_portrait.has_method("set_body_variant"):
		victory_portrait.set_body_variant(body_variant)
	if victory_portrait.has_method("configure_for_context"):
		victory_portrait.configure_for_context(fighter_id, Color(data.get("color", accent)), accent, _PresentationContext.CTX_VICTORY)
	elif victory_portrait.has_method("configure"):
		victory_portrait.configure(fighter_id, Color(data.get("color", accent)), accent)
	elif victory_portrait.get_script() == null and PORTRAIT_SCRIPT:
		victory_portrait.set_script(PORTRAIT_SCRIPT)
		if victory_portrait.has_method("configure_for_context"):
			victory_portrait.configure_for_context(fighter_id, Color(data.get("color", accent)), accent, _PresentationContext.CTX_VICTORY)
		elif victory_portrait.has_method("configure"):
			victory_portrait.configure(fighter_id, Color(data.get("color", accent)), accent)
	victory_portrait.visible = true
	victory_portrait.custom_minimum_size = Vector2(220, 220)


func victory_presentation_snapshot() -> Dictionary:
	var tex_ok := false
	if victory_portrait != null:
		tex_ok = victory_portrait.texture != null
		if not tex_ok and victory_portrait.has_method("get"):
			# Wait for async bake — caller may re-check after frames.
			pass
	return {
		"fighter_id": _victory_fighter_id,
		"is_current_canonical": _victory_canonical,
		"portrait_texture_present": tex_ok or (victory_portrait != null and victory_portrait.visible),
		"representation_id": "%s::PROCEDURAL_PRODUCTION_PROXY" % _victory_fighter_id,
	}


func _play_results_celebration() -> void:
	## Wave017 + VXP-2: winner theme pulse; honor reduce-motion.
	if title_label == null:
		return
	title_label.pivot_offset = title_label.size * 0.5
	var accent := Color(1.0, 0.55, 0.25)
	var winner := GameState.last_winner_slot
	var fid := GameState.p1_fighter_id if winner == 1 else GameState.p2_fighter_id
	if fid.is_empty():
		fid = _victory_fighter_id
	var fdata: Dictionary = GameState.load_fighter(fid) if not fid.is_empty() else {}
	accent = Color(fdata.get("color", accent))
	title_label.add_theme_color_override("font_color", accent.lightened(0.2) if not Vxp2BrandScript.high_contrast_active() else Vxp2BrandScript.COLOR_HC_ACCENT)
	var spark := ColorRect.new()
	spark.name = "VictoryAccent"
	spark.color = Color(accent.r, accent.g, accent.b, 0.35)
	spark.size = Vector2(640, 8)
	spark.position = Vector2(40, 120)
	spark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(spark)
	# Non-color victory cue: second rule + "WIN" chip.
	var chip := Label.new()
	chip.name = "VictoryChip"
	chip.text = "DEFEAT" if GameState.mode == "story" and winner != 1 else "WIN"
	chip.add_theme_font_size_override("font_size", Vxp2BrandScript.TYPE_META)
	chip.add_theme_color_override("font_color", Vxp2BrandScript.COLOR_GOLD_BRIGHT)
	chip.position = Vector2(40, 96)
	add_child(chip)
	if Vxp2BrandScript.reduce_motion_active():
		title_label.scale = Vector2.ONE
		return
	title_label.scale = Vector2(0.86, 0.86)
	var tw := create_tween()
	tw.tween_property(title_label, "scale", Vector2(1.08, 1.08), 0.18).set_trans(Tween.TRANS_BACK)
	tw.tween_property(title_label, "scale", Vector2.ONE, 0.12)
	var tw2 := create_tween()
	tw2.tween_property(spark, "modulate:a", 0.0, 0.8)


func _on_rematch_pressed() -> void:
	if not LanSession.role.is_empty():
		if LanSession.request_rematch():
			rematch_btn.text = "Waiting for both players…"
			rematch_btn.disabled = true
		return
	if GameState.mode == "story":
		if GameState.last_winner_slot != 1:
			var replay_id := str(CampaignRuntime.last_result.get("node_id", "")) if bool(CampaignRuntime.last_result.get("replay", false)) else ""
			if CampaignRuntime.begin_encounter(replay_id):
				SceneRouter.go("battle")
				return
		CampaignRuntime.abandon_encounter()
		StoryDialogue.cancel()
		SceneRouter.go("story")
		return
	if GameState.mode == "arcade" or GameState.arcade_active or GameState.arcade_complete or GameState.arcade_failed:
		var next := GameState.advance_arcade_after_result()
		match next:
			"battle":
				SceneRouter.go("versus")
			"arcade_clear":
				# Stay on results with clear banner; home exits.
				_ready_display()
			"arcade_fail":
				_ready_display()
			_:
				GameState.reset_match()
				SceneRouter.go("battle")
		return
	if GameState.mode == "challenges" and GameState.challenge_objective == "wins" and not GameState.completed_challenges.has(GameState.challenge_id):
		GameState.reset_match()
		SceneRouter.go("battle")
		return
	GameState.reset_match()
	SceneRouter.go("battle")


func _on_change_fighters_pressed() -> void:
	GameState.arcade_active = false
	GameState.mode = "versus"
	SceneRouter.go("fighter_select")


func _on_change_stage_pressed() -> void:
	GameState.arcade_active = false
	GameState.mode = "versus"
	SceneRouter.go("stage_select")


func _on_home_pressed() -> void:
	if not LanSession.role.is_empty(): LanSession.stop()
	if GameState.mode == "story":
		CampaignRuntime.abandon_encounter()
		StoryDialogue.cancel()
		SceneRouter.go("story")
		return
	GameState.arcade_active = false
	GameState.arcade_complete = false
	GameState.arcade_failed = false
	GameState.mode = "versus"
	SceneRouter.go("main_menu")


func on_back() -> void:
	_on_home_pressed()

func _ready_feedback_link() -> void:
	# Safe on results only — never during combat.
	pass

func open_public_feedback() -> void:
	OS.shell_open("https://github.com/gunnchOS3k/gunnchos-research-portal/blob/main/FEEDBACK.md?component=Anime%20Aggressors")

func _ensure_results_feedback_button() -> void:
	if has_node("FeedbackBtn"):
		return
	var fb := Button.new()
	fb.name = "FeedbackBtn"
	fb.text = "Feedback & Suggestions"
	fb.pressed.connect(open_public_feedback)
	add_child(fb)
