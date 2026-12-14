extends Node

## When true, BootScene skips the title CTA and routes straight to main menu / mobile playtest.
var skip_boot_title := false

const SCENES := {
	"boot": "res://scenes/boot/BootScene.tscn",
	"main_menu": "res://scenes/menus/MainMenuScene.tscn",
	"story": "res://scenes/menus/StoryCampaignScene.tscn",
	"ova": "res://scenes/story/OVAWatchScene.tscn",
	"mode_select": "res://scenes/menus/ModeSelectScene.tscn",
	"arcade": "res://scenes/menus/ArcadeScene.tscn",
	"tutorial": "res://scenes/menus/TutorialScene.tscn",
	"tutorial_battle": "res://scenes/training/TutorialBattleScene.tscn",
	"hazards": "res://scenes/menus/HazardsScene.tscn",
	"team": "res://scenes/menus/TeamScene.tscn",
	"challenges": "res://scenes/menus/ChallengesScene.tscn",
	"online_hub": "res://scenes/menus/OnlineHubScene.tscn",
	"tournament": "res://scenes/menus/TournamentScene.tscn",
	"online_private": "res://scenes/menus/OnlinePrivateScene.tscn",
	"ruleset": "res://scenes/menus/RulesetScene.tscn",
	"fighter_select": "res://scenes/menus/FighterSelectScene.tscn",
	"stage_select": "res://scenes/menus/StageSelectScene.tscn",
	"versus": "res://scenes/menus/VersusScene.tscn",
	"battle": "res://scenes/battle/BattleScene.tscn",
	"pause": "res://scenes/ui/PauseMenuScene.tscn",
	"results": "res://scenes/ui/ResultsScene.tscn",
	"training": "res://scenes/training/TrainingMenuScene.tscn",
	"training_battle": "res://scenes/training/TrainingBattleScene.tscn",
	"settings": "res://scenes/menus/SettingsScene.tscn",
	"controls": "res://scenes/menus/ControlsScene.tscn",
	"labs": "res://scenes/menus/LabsScene.tscn",
	"trials": "res://scenes/menus/TrialsHubScene.tscn",
	"trial_resonance": "res://scenes/trials/ResonanceTrialScene.tscn",
	"trial_fractured_accord": "res://scenes/trials/FracturedAccordScene.tscn",
	"trial_prism_weave": "res://scenes/trials/PrismWeaveScene.tscn",
	"trial_riftline": "res://scenes/trials/RiftlineDefenseScene.tscn",
	"trial_echoes": "res://scenes/trials/EchoesGauntletScene.tscn",
	"trial_unbound": "res://scenes/trials/ConvergenceUnboundScene.tscn",
	"build_info": "res://scenes/menus/BuildInfoScene.tscn",
	"roster_art_review": "res://scenes/labs/FullRosterArtReviewScene.tscn",
	"launch_feedback_review": "res://scenes/labs/LaunchFeedbackReviewScene.tscn",
	"selection_review": "res://scenes/labs/SelectionReviewScene.tscn",
	"mobile_playtest": "res://scenes/menus/MobilePlaytestScene.tscn",
	"credits": "res://scenes/menus/CreditsScene.tscn",
	"achievements": "res://scenes/menus/AchievementsScene.tscn",
	"crash_recovery": "res://scenes/ui/CrashRecoveryScene.tscn",
}

func mark_boot_title_shown() -> void:
	skip_boot_title = true

func go(scene_key: String) -> void:
	if scene_key != "boot":
		mark_boot_title_shown()
	if not SCENES.has(scene_key):
		push_error("Unknown scene key: %s" % scene_key)
		return
	var path: String = SCENES[scene_key]
	if not ResourceLoader.exists(path):
		push_error("Scene missing: %s" % path)
		return
	get_tree().change_scene_to_file(path)

func go_battle_setup() -> void:
	go("ruleset")

func go_story() -> void:
	go("story")

func go_training() -> void:
	if GameState.has_method("begin_training"):
		GameState.begin_training()
	go("training")

func go_arcade() -> void:
	go("arcade")

func go_tutorial() -> void:
	go("tutorial")

func go_hazards() -> void:
	go("hazards")

func go_online_private() -> void:
	go("online_private")

func go_mobile_playtest() -> void:
	go("mobile_playtest")

func go_roster_art_review() -> void:
	go("roster_art_review")


func go_launch_feedback_review() -> void:
	go("launch_feedback_review")


func go_selection_review() -> void:
	go("selection_review")


func go_trials() -> void:
	go("trials")


func go_build_info(return_scene: String = "settings") -> void:
	var identity := get_node_or_null("/root/BuildIdentity")
	if identity != null:
		identity.return_scene = return_scene
	go("build_info")


var _quitting := false

func _ready() -> void:
	get_tree().set_auto_accept_quit(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()


## Ordinary exit. Stops bank audio, kills tree tweens and unloads the scene,
## then waits for the audio server to free stopped playbacks before quitting.
func quit_game(exit_code: int = 0) -> void:
	if _quitting:
		return
	_quitting = true
	var tree := get_tree()
	preload("res://scripts/audio/procedural_audio_bank.gd").release_all()
	for tween in tree.get_processed_tweens():
		tween.kill()
	if tree.current_scene != null:
		tree.unload_current_scene()
	# The mixer thread retires stopped voices on its own clock; headless frames
	# can finish faster than one mix period.
	var deadline := Time.get_ticks_msec() + 150
	var waited := 0
	while waited < 3 or Time.get_ticks_msec() < deadline:
		await tree.process_frame
		waited += 1
	tree.quit(exit_code)
