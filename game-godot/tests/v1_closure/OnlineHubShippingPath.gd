extends SceneTree
## Headless: Mode Select -> Online opens a compiled Online hub whose dev queue
## buttons answer, and Back leaves it. A parse error in online_hub_scene.gd
## leaves the scene without its script, which this catches.

var failures: Array = []


func _init() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)
		push_error(label)


func wait_scene(suffix: String, maximum: int = 300) -> bool:
	for i in range(maximum):
		await process_frame
		if current_scene != null and current_scene.scene_file_path.ends_with(suffix):
			for j in range(5):
				await process_frame
			return true
	return false


func _press(name: String) -> void:
	var button := current_scene.find_child(name, true, false) as Button
	check(button != null, "button_present:" + name)
	if button != null:
		button.pressed.emit()
	for i in range(3):
		await process_frame


func _status_text() -> String:
	var status = current_scene.get("_status")
	return status.text if status is Label else ""


func _run() -> void:
	if not OS.get_user_data_dir().get_file().begins_with("aa-native-"):
		push_error("Refusing non-isolated profile")
		quit(2)
		return
	var router = root.get_node("SceneRouter")
	router.go("mode_select")
	check(await wait_scene("ModeSelectScene.tscn"), "mode_select_loads")
	current_scene._on_online_pressed()
	check(await wait_scene("OnlineHubScene.tscn"), "online_hub_loads")
	check(current_scene.get_script() != null and current_scene.has_method("_on_unranked"), "online_hub_script_compiled")
	await _press("UnrankedBtn")
	check(_status_text().begins_with("Unranked:"), "unranked_queue_answers")
	await _press("RankedBtn")
	check(_status_text().begins_with("Ranked:"), "ranked_queue_answers")
	await _press("SelfTestBtn")
	check(_status_text().contains("public_deploy=false"), "self_test_stays_private")
	await _press("BackBtn")
	check(await wait_scene("ModeSelectScene.tscn"), "back_returns_to_mode_select")
	print("ONLINE_HUB_SHIPPING_PATH ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	router.quit_game(0 if failures.is_empty() else 1)
