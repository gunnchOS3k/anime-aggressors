extends SceneTree
## Fighter Select keeps the heading, description, preview, skin controls, and prompts
## in separate bands. Review geometry only. Does not approve art.

const SCENE := "res://scenes/menus/FighterSelectScene.tscn"

var failures: Array = []


func _init() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)


func _run() -> void:
	var packed := load(SCENE) as PackedScene
	check(packed != null, "scene_loads")
	if packed == null:
		_finish()
		return
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1280, 800)]:
		var viewport := SubViewport.new()
		viewport.size = size
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		root.add_child(viewport)
		var scene := packed.instantiate()
		viewport.add_child(scene)
		scene.set_anchors_preset(Control.PRESET_FULL_RECT)
		for _i in 4:
			await process_frame
		if scene.has_method("_layout_select"):
			scene._layout_select()
		await process_frame
		var audit: Dictionary = scene.layout_audit() if scene.has_method("layout_audit") else {}
		var tag := "%dx%d" % [size.x, size.y]
		check(bool(audit.get("title_visible", false)), tag + ":title")
		check(bool(audit.get("detail_above_actions", false)), tag + ":detail")
		check(bool(audit.get("chrome_above_actions", false)), tag + ":chrome")
		check(bool(audit.get("prompt_below_actions", false)), tag + ":prompts")
		check(bool(audit.get("preview_tall_enough", false)), tag + ":preview")
		var chrome := scene.get_node_or_null("VBox/SelectRow/PreviewColumn/PreviewChromeScroll/PreviewChrome")
		check(chrome != null, tag + ":chrome_in_column")
		if chrome == null:
			var host := scene.get_node_or_null("%PreviewHost")
			var where := str(host.get_path()) if host != null else "missing-host"
			var chrome_where := "no-chrome"
			if scene.get("_preview_chrome") != null:
				var node: Node = scene.get("_preview_chrome")
				chrome_where = str(node.get_path()) if node.get_parent() != null else "orphan"
			print("SELECT_TREE ", tag, " host=", where, " chrome=", chrome_where)
		print("SELECT_LAYOUT ", tag, " ", audit)
		scene.free()
		viewport.free()
		await process_frame
	_finish()


func _finish() -> void:
	var line := "SELECT_LAYOUT " + ("PASS" if failures.is_empty() else "FAIL")
	line += " checks_failed=" + str(failures.size())
	if not failures.is_empty():
		line += " " + str(failures)
	print(line)
	quit(0 if failures.is_empty() else 1)
