extends SceneTree
## Headless: collectible_v1 ember-vale whiff must load from source WAV when .godot/imported sample is absent.

const Bank = preload("res://scripts/audio/procedural_audio_bank.gd")
const WHIFF := "res://assets/audio/collectible_v1/ember-vale/whiff.wav"

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	Bank._cache.clear()
	var dest := Bank._import_remap_dest(WHIFF)
	var imported_missing := not dest.is_empty() and not FileAccess.file_exists(dest)
	var stream := Bank.load_stream(WHIFF)
	var ok := stream != null and (not imported_missing or stream is AudioStreamWAV)
	print(
		"COLLECTIBLE_WHIFF_IMPORT_FALLBACK ",
		"PASS" if ok else "FAIL",
		" imported_missing=",
		imported_missing
	)
	quit(0 if ok else 1)