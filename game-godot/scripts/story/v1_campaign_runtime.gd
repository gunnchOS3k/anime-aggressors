extends Node

## Shipping Story session. Open canon and unimplemented nodes cannot advance.
## Chapter completion comes from BattleScene's outcome, never the menu's Advance button.

const DATA_PATH := "res://data/story/v1_campaign.json"
const SAVE_PATH := "user://anime_v1_campaign.json"
const SCHEMA := "anime_v1.progress.v2"
const Contract = preload("res://scripts/story/v1_progression_contract.gd")

const APPROVED_FIRST_LOSS := {"kaia-windrow":"rook-ironside", "ember-vale":"nix-calder", "rook-ironside":"juno-spark", "juno-spark":"orion-vell", "nix-calder":"vesper-nyx", "orion-vell":"kaia-windrow", "vesper-nyx":"ember-vale"}

var campaign: Dictionary = {}
var progress: Dictionary = {}
var active_encounter: Dictionary = {}
var last_result: Dictionary = {}
var last_error: String = ""
var _attempt_serial: int = 0
var _battle_producer: Node = null
var _save_key := PackedByteArray()
var save_path: String = SAVE_PATH
var watch_route_id := "kaia-windrow"
var watch_presentation := "female"
var _loaded_legacy_cosmic := false
var _reveal_session: Dictionary = {}


func _ready() -> void:
	campaign = _read_json(DATA_PATH)
	if not validate_canon():
		last_error = "Campaign First Loss authority mismatch."
		campaign.clear()
	load_progress()


func _read_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return parsed if parsed is Dictionary else {}


func new_progress() -> Dictionary:
	var routes := {}
	for route in campaign.get("routes", []):
		routes[str(route["id"])] = {"cursor": str(route["nodes"][0]["id"]), "completed": [], "receipts": {}, "recruited": [], "essence": 0, "essence_fighters": [], "released": [], "form": "BASE", "complete": false, "earned": false}
	return {"schema": SCHEMA, "canon_decision": campaign.get("canon_decision", ""), "selected_route": "kaia-windrow", "presentation": "female",
		"routes": routes, "gray_routes": [], "review_gray_routes": [], "yin_unlocked": false, "yang_unlocked": false,
		"rosamere_unlocked": false, "entitlements": Contract.blank_entitlements(), "variation_bonuses": {},
		"secret_reveal": Contract.blank_reveal(),
		"prerequisite_sets": {"version": Contract.PREREQUISITE_SET_VERSION, "rosamere_routes": Contract.ROSAMERE_ROUTES.duplicate(), "yin_yang_routes": [Contract.YIN_YANG_ROUTE]}}


func _key() -> PackedByteArray:
	# A separate local key prevents edited flags/prefixes/receipts from minting unlocks.
	# This protects save integrity, not against a user replacing executable code or stealing the key.
	if not _save_key.is_empty():
		return _save_key
	var key_path := save_path + ".key"
	if FileAccess.file_exists(key_path):
		_save_key = FileAccess.get_file_as_bytes(key_path)
	else:
		_save_key = Crypto.new().generate_random_bytes(32)
		var file := FileAccess.open(key_path, FileAccess.WRITE)
		if file != null:
			file.store_buffer(_save_key)
			file.close()
	return _save_key if _save_key.size() == 32 else PackedByteArray()


func load_progress() -> void:
	var envelope := _read_json(save_path)
	progress = new_progress()
	_save_key = PackedByteArray()
	_loaded_legacy_cosmic = false
	_reveal_session = {}
	var payload: Variant = envelope.get("payload", "")
	var saved := {}
	if payload is String and not payload.is_empty() and not _key().is_empty():
		var signature := Crypto.new().hmac_digest(HashingContext.HASH_SHA256, _key(), payload.to_utf8_buffer()).hex_encode()
		if signature == envelope.get("hmac_sha256", ""):
			var parsed: Variant = JSON.parse_string(payload)
			if parsed is Dictionary:
				saved = parsed
	if saved.get("schema") == SCHEMA and saved.get("canon_decision") == campaign.get("canon_decision"):
		# Only an authenticated, compatible restore retires an earlier write
		# failure. Invalid/legacy envelopes keep their existing warning below.
		last_error = ""
		progress["presentation"] = "male" if saved.get("presentation") == "male" else "female"
		var tokens := []
		# Root first, then variations, then Convergence; recompute every derived unlock.
		var ids: Array = ["kaia-windrow"]
		for id in campaign.get("spectral_order", []):
			if id != "kaia-windrow": ids.append(id)
		ids.append("sevenfold-convergence")
		for id in ids:
			var entry: Variant = saved.get("routes", {}).get(id, {}) if saved.get("routes") is Dictionary else {}
			if not entry is Dictionary or not entry.get("completed", []) is Array or not entry.get("receipts", {}) is Dictionary:
				continue
			if id == "sevenfold-convergence" and _spectral_earned_ids().size() != Contract.SPECTRAL_ROUTES.size() and not (route_review_enabled() and progress["review_gray_routes"].size() == 7):
				continue
			var index := 0
			for node in route_data(id).get("nodes", []):
				var node_id: String = node["id"]
				if not node.get("implemented", false) or index >= entry["completed"].size() or entry["completed"][index] != node_id:
					break
				if node.get("kind") == "STORY_BATTLE":
					var receipt: Variant = entry["receipts"].get(node_id, {})
					if not receipt is Dictionary or receipt.get("node_id") != node_id or receipt.get("winner") != 1 or not receipt.get("token", "") is String or str(receipt.get("token", "")).is_empty() or receipt["token"] in tokens or not validate_objective(node, receipt.get("objective_evidence", {})):
						break
					tokens.append(receipt["token"])
					progress["routes"][id]["receipts"][node_id] = receipt
				progress["routes"][id]["completed"].append(node_id)
				index += 1
			_rebuild_cursor(id)
		var selected := str(saved.get("selected_route", "kaia-windrow"))
		if route_available(selected): progress["selected_route"] = selected
		_loaded_legacy_cosmic = bool(saved.get("yin_unlocked", false)) and bool(saved.get("yang_unlocked", false)) and not saved.has("entitlements") and not saved.has("prerequisite_sets")
		var reveal: Variant = saved.get("secret_reveal", {})
		if reveal is Dictionary and bool(reveal.get("presented", false)):
			progress["secret_reveal"]["presented"] = true
		var ent: Variant = saved.get("entitlements", {})
		if ent is Dictionary and ent.get("rosamere") is Dictionary:
			var rosa: Dictionary = ent["rosamere"]
			var stamped := str(rosa.get("prerequisite_set_version", ""))
			if bool(rosa.get("earned", false)) and Contract.has_set(stamped):
				progress["entitlements"]["rosamere"]["prerequisite_set_version"] = stamped
				progress["entitlements"]["rosamere"]["routes"] = Contract.routes_for_version(stamped)
				progress["secret_reveal"]["presented"] = true
		_rebuild_unlocks()
	elif not envelope.is_empty():
		last_error = "Unverified or legacy save retained. Authenticated Story encounters must be replayed."
	_restore_checkpoint_document(saved)
	active_encounter.clear()
	_battle_producer = null
	last_result.clear()


func save_progress() -> bool:
	var key := _key()
	if key.is_empty():
		last_error = "Could not verify Story save key."
		return false
	# Preserve the original unsigned checkpoint before the first migration write.
	if FileAccess.file_exists(save_path) and not FileAccess.file_exists(save_path + ".legacy"):
		var old := _read_json(save_path)
		if old.get("schema") == "anime_v1.progress.v1":
			if DirAccess.copy_absolute(save_path, save_path + ".legacy") != OK:
				last_error = "Could not preserve legacy Story checkpoint."
				return false
	var payload := JSON.stringify(progress)
	var envelope := {"payload": payload, "hmac_sha256": Crypto.new().hmac_digest(HashingContext.HASH_SHA256, key, payload.to_utf8_buffer()).hex_encode()}
	var temp := save_path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		last_error = "Could not write Story progress."
		return false
	file.store_string(JSON.stringify(envelope, "\t"))
	file.flush()
	file.close()
	var error := DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(save_path))
	if error != OK:
		last_error = "Could not save Story progress (%d)." % error
		return false
	last_error = ""
	return true


func reset_campaign() -> bool:
	var previous := progress.duplicate(true)
	progress = new_progress()
	if not save_progress():
		progress = previous
		return false
	active_encounter.clear()
	last_result.clear()
	return true


func route_data(id: String) -> Dictionary:
	for route in campaign.get("routes", []):
		if str(route["id"]) == id:
			return route
	return {}


func route_review_enabled() -> bool:
	return OS.is_debug_build() and OS.get_environment("AA_V1_ROUTE_REVIEW") == "1"


func route_available(id: String) -> bool:
	if route_data(id).is_empty():
		return false
	if id == "kaia-windrow":
		return true
	if id == "sevenfold-convergence":
		return _spectral_earned_ids().size() == Contract.SPECTRAL_ROUTES.size() or (route_review_enabled() and progress.get("review_gray_routes", []).size() == 7)
	return "kaia-windrow" in progress.get("gray_routes", []) or route_review_enabled()


## Story menu "Next Route". The old scan always returned the earliest incomplete
## route, so a player already on Rook was sent back to Ember and could not
## advance. This walks forward through incomplete available routes.
func next_incomplete_route_id() -> String:
	var ids: Array[String] = []
	for route in campaign.get("routes", []):
		var id := str(route.get("id", ""))
		if id.is_empty() or not route_available(id):
			continue
		var entry: Variant = progress.get("routes", {}).get(id, {})
		if not entry is Dictionary or bool(entry.get("complete", false)):
			continue
		ids.append(id)
	if ids.is_empty():
		return ""
	var selected := str(progress.get("selected_route", ""))
	var index := ids.find(selected)
	if index < 0:
		return ids[0]
	return ids[(index + 1) % ids.size()]


func select_route(id: String) -> bool:
	if not route_available(id) or not active_encounter.is_empty():
		return false
	var previous: String = progress["selected_route"]
	var previous_checkpoint: Variant = progress.get("checkpoint", {})
	progress["selected_route"] = id
	_write_checkpoint(id)
	if not save_progress():
		progress["selected_route"] = previous
		progress["checkpoint"] = previous_checkpoint
		return false
	last_result.clear()
	return true


func current_node() -> Dictionary:
	var id := str(progress.get("selected_route", "kaia-windrow"))
	var cursor := str(progress.get("routes", {}).get(id, {}).get("cursor", ""))
	for node in route_data(id).get("nodes", []):
		if str(node["id"]) == cursor:
			return node
	return {}


static func _accepted_prefix(node_ids: Array, completed: Array) -> Array:
	var accepted: Array = []
	var index := 0
	for node_id in node_ids:
		var id := str(node_id)
		if index >= completed.size() or str(completed[index]) != id:
			break
		accepted.append(id)
		index += 1
	return accepted


static func checkpoint_cursor(node_ids: Array, completed: Array) -> String:
	var accepted := _accepted_prefix(node_ids, completed)
	if accepted.size() >= node_ids.size():
		return ""
	return str(node_ids[accepted.size()])


static func _combat_result(stocks: Variant, damage_percent: Variant) -> Dictionary:
	if stocks is bool or damage_percent is bool:
		return {}
	if not (stocks is int or stocks is float) or not (damage_percent is int or damage_percent is float):
		return {}
	if stocks is float and not is_equal_approx(float(stocks), floorf(float(stocks))):
		return {}
	if float(stocks) < 0.0 or float(damage_percent) < 0.0:
		return {}
	return {"stocks": int(stocks), "damage_percent": float(damage_percent)}


static func story_checkpoint(route_id: String, node_ids: Array, completed: Array, stocks: Variant = null, damage_percent: Variant = null) -> Dictionary:
	var accepted := _accepted_prefix(node_ids, completed)
	var document := {
		"schema": "anime_v1.checkpoint.v1",
		"route_id": route_id,
		"completed": accepted.duplicate(),
		"cursor": checkpoint_cursor(node_ids, accepted),
	}
	var submitted: Array = []
	for node_id in completed:
		submitted.append(str(node_id))
	var combat := _combat_result(stocks, damage_percent)
	if not combat.is_empty() and submitted == accepted:
		document["combat"] = combat
	return document


static func restore_story_checkpoint(saved: Dictionary, node_ids: Array) -> Dictionary:
	## The stored cursor is not trusted. The next node is the first id after the saved prefix.
	## Stocks and damage percent return with that cursor when the prefix is intact.
	var completed: Array = saved.get("completed", []) if saved.get("completed") is Array else []
	var combat: Variant = saved.get("combat", {})
	var stocks: Variant = null
	var damage: Variant = null
	if combat is Dictionary:
		stocks = combat.get("stocks", null)
		damage = combat.get("damage_percent", null)
	return story_checkpoint(str(saved.get("route_id", "")), node_ids, completed, stocks, damage)


func _node_ids(route_id: String) -> Array:
	var ids: Array = []
	for node in route_data(route_id).get("nodes", []):
		ids.append(str(node.get("id", "")))
	return ids


func _write_checkpoint(route_id: String) -> void:
	if not progress.get("routes", {}).has(route_id):
		return
	progress["checkpoint"] = story_checkpoint(route_id, _node_ids(route_id), progress["routes"][route_id].get("completed", []))


func _stamp_combat(route_id: String, stocks: Variant, damage_percent: Variant) -> void:
	_write_checkpoint(route_id)
	var combat := _combat_result(stocks, damage_percent)
	if combat.is_empty() or not progress.get("checkpoint") is Dictionary:
		return
	var document: Dictionary = progress["checkpoint"]
	document["combat"] = combat
	progress["checkpoint"] = document


func _restore_checkpoint_document(saved: Dictionary) -> void:
	var selected := str(progress.get("selected_route", "kaia-windrow"))
	var validated: Array = progress.get("routes", {}).get(selected, {}).get("completed", [])
	var document: Variant = saved.get("checkpoint", {})
	if document is Dictionary and not document.is_empty():
		var restored := restore_story_checkpoint(document, _node_ids(selected))
		var documented: Array = restored.get("completed", [])
		var matches := str(restored.get("route_id", "")) == selected and documented.size() == validated.size()
		if matches:
			for index in documented.size():
				if str(documented[index]) != str(validated[index]):
					matches = false
					break
		if matches:
			progress["checkpoint"] = restored
			return
	_write_checkpoint(selected)


func _rebuild_cursor(id: String) -> void:
	var entry: Dictionary = progress["routes"][id]
	var node_ids := _node_ids(id)
	entry["cursor"] = checkpoint_cursor(node_ids, entry.get("completed", []))
	entry["recruited"] = []
	entry["essence_fighters"] = []
	entry["released"] = []
	entry["form"] = "BASE"
	var earned := true
	for node in route_data(id).get("nodes", []):
		if str(node["id"]) == entry["cursor"]:
			break
		if node.has("recruit"): entry["recruited"].append(node["recruit"])
		if node.has("first_loss"): entry["essence_fighters"].append(node["first_loss"])
		var receipt: Dictionary = entry["receipts"].get(str(node["id"]), {})
		if node.get("kind") == "STORY_BATTLE":
			earned = earned and bool(receipt.get("qualifying", false)) and not _earned_writes_blocked()
		for fid in receipt.get("objective_evidence", {}).get("released", []):
			if fid not in entry["released"]: entry["released"].append(fid)
			if fid not in entry["essence_fighters"]: entry["essence_fighters"].append(fid)
		entry["form"] = node.get("form_after", entry["form"])
	entry["essence"] = entry["essence_fighters"].size()
	entry["complete"] = entry["cursor"].is_empty()
	entry["earned"] = entry["complete"] and earned
	_rebuild_unlocks()


func _route_earned(id: String) -> bool:
	return Contract.route_is_earned(progress.get("routes", {}), id)


func _spectral_earned_ids() -> Array:
	var ids: Array = []
	for id in Contract.SPECTRAL_ROUTES:
		if _route_earned(id):
			ids.append(id)
	return ids


func _earned_writes_blocked() -> bool:
	# Review, eval, and the dev preview may display a session. They do not mint receipts.
	if route_review_enabled():
		return true
	if GameState != null and GameState.battle_eval_mode:
		return true
	if OS.get_environment("AA_ROSAMERE_DEV_OVERRIDE") == "1":
		return true
	return false


func _prior_rosamere() -> Dictionary:
	var entitlements: Variant = progress.get("entitlements", {})
	if entitlements is Dictionary and entitlements.get("rosamere") is Dictionary:
		return entitlements["rosamere"]
	return {}


func rosamere_required_route_ids() -> Array:
	var prior := _prior_rosamere()
	var stamped := str(prior.get("prerequisite_set_version", ""))
	var presented := bool(progress.get("secret_reveal", {}).get("presented", false)) or bool(prior.get("earned", false))
	if presented and Contract.has_set(stamped):
		return Contract.requirement_for_earned_stamp(stamped)
	return Contract.ROSAMERE_ROUTES.duplicate()


func _rosamere_routes_satisfied() -> bool:
	for id in rosamere_required_route_ids():
		if not _route_earned(str(id)):
			return false
	return true


func _rebuild_unlocks() -> void:
	progress["gray_routes"] = []
	progress["review_gray_routes"] = []
	for id in campaign.get("spectral_order", []):
		var entry: Dictionary = progress["routes"][id]
		if entry["complete"] and entry["essence"] == 6 and entry["form"] == "PRISMATIC_GRAY":
			progress["review_gray_routes"].append(id)
			if entry["earned"]:
				progress["gray_routes"].append(id)
	var kaia_earned := _route_earned(Contract.YIN_YANG_ROUTE)
	var legacy_sevenfold := _loaded_legacy_cosmic and _route_earned("sevenfold-convergence") and _spectral_earned_ids().size() == Contract.SPECTRAL_ROUTES.size()
	var cosmic := (kaia_earned or legacy_sevenfold) and not _earned_writes_blocked()
	var cosmic_source := ""
	if cosmic and legacy_sevenfold:
		cosmic_source = "legacy_sevenfold_qualified_route"
	elif cosmic and kaia_earned:
		cosmic_source = "kaia-windrow:full_qualified_route"
	progress["yin_unlocked"] = cosmic
	progress["yang_unlocked"] = cosmic
	var prior := _prior_rosamere()
	var stamped := str(prior.get("prerequisite_set_version", ""))
	var presented_flag := bool(progress.get("secret_reveal", {}).get("presented", false))
	var routes_ok := _rosamere_routes_satisfied()
	var grant_rosa := presented_flag and routes_ok and not _earned_writes_blocked()
	var rosa_source := "final_secret_revelation" if grant_rosa else ""
	var entitlements := Contract.blank_entitlements()
	entitlements["yin"] = Contract.fighter_entitlement("yin", cosmic, cosmic_source)
	entitlements["yang"] = Contract.fighter_entitlement("yang", cosmic, cosmic_source)
	entitlements["rosamere"] = Contract.fighter_entitlement("rosamere", grant_rosa, rosa_source, stamped)
	if not grant_rosa and presented_flag and Contract.has_set(stamped):
		entitlements["rosamere"]["prerequisite_set_version"] = stamped
		entitlements["rosamere"]["routes"] = Contract.routes_for_version(stamped)
	progress["entitlements"] = entitlements
	progress["variation_bonuses"] = Contract.variation_bonuses(progress.get("routes", {}))
	var reveal: Dictionary = progress.get("secret_reveal", Contract.blank_reveal())
	reveal["id"] = Contract.FINAL_REVEAL_ID
	reveal["eligible"] = routes_ok
	reveal["available"] = routes_ok
	reveal["script_status"] = "MISSING_APPROVED_REVEAL_SCRIPT"
	reveal["copy_status"] = "NOT_OWNER_APPROVED"
	reveal["body"] = ""
	progress["secret_reveal"] = reveal
	progress["rosamere_unlocked"] = grant_rosa
	progress["prerequisite_sets"] = {
		"version": Contract.PREREQUISITE_SET_VERSION,
		"rosamere_routes": Contract.ROSAMERE_ROUTES.duplicate(),
		"yin_yang_routes": [Contract.YIN_YANG_ROUTE],
	}


func recompute_earned_progress() -> void:
	for id in progress.get("routes", {}).keys():
		_rebuild_cursor(str(id))


func note_watch_playback(route_id: String) -> bool:
	if not route_data(route_id).is_empty():
		watch_route_id = route_id
	return false


func note_side_mode(_mode_id: String) -> bool:
	## Training, Unbound, tutorials, and other side modes do not persist Rosamere.
	return false


func note_rejected_reveal_hook(node_id: String) -> bool:
	if node_id == Contract.REJECTED_REVEAL_HOOK:
		return false
	return Contract.hint_can_unlock({"id": node_id, "fighter_hint": "rosamere", "copy_status": "STUB_OWNER_REVIEW"})


func final_record_available() -> bool:
	return not _earned_writes_blocked() and _rosamere_routes_satisfied()


func open_final_record() -> bool:
	# One user-facing step. No dialogue body. A replay keeps the same grant.
	if not begin_secret_reveal():
		return false
	return acknowledge_secret_reveal()


func begin_secret_reveal() -> bool:
	if _earned_writes_blocked() or not _rosamere_routes_satisfied():
		return false
	_reveal_session = {"id": Contract.FINAL_REVEAL_ID}
	return true


func abandon_secret_reveal() -> void:
	_reveal_session = {}


func acknowledge_secret_reveal() -> bool:
	if _earned_writes_blocked():
		return false
	if str(_reveal_session.get("id", "")) != Contract.FINAL_REVEAL_ID:
		return false
	if not _rosamere_routes_satisfied():
		_reveal_session = {}
		return false
	if str(progress.get("entitlements", {}).get("rosamere", {}).get("prerequisite_set_version", "")).is_empty():
		progress["entitlements"]["rosamere"]["prerequisite_set_version"] = Contract.PREREQUISITE_SET_VERSION
	progress["secret_reveal"]["presented"] = true
	progress["secret_reveal"]["script_status"] = "MISSING_APPROVED_REVEAL_SCRIPT"
	progress["secret_reveal"]["copy_status"] = "NOT_OWNER_APPROVED"
	progress["secret_reveal"]["body"] = ""
	_reveal_session = {}
	_rebuild_unlocks()
	if not bool(progress.get("rosamere_unlocked", false)):
		return false
	return save_progress()


func acknowledge_scene(expected_node_id: String = "", expected_route_id: String = "") -> bool:
	var node := current_node()
	# A suspended scene callback may only finish the chapter it actually played.
	if (not expected_node_id.is_empty() and node.get("id", "") != expected_node_id) or (not expected_route_id.is_empty() and progress["selected_route"] != expected_route_id):
		last_error = "Story chapter changed. Restart the current scene before continuing."
		return false
	if not active_encounter.is_empty() or node.get("kind") != "INTERACTIVE_DIALOGUE" or not bool(node.get("implemented", false)):
		return false
	return _complete_node(str(node["id"]))


func _complete_node(node_id: String, receipt: Dictionary = {}, stocks: Variant = null, damage_percent: Variant = null) -> bool:
	if current_node().get("id") != node_id:
		return false
	var previous := progress.duplicate(true)
	var id := str(progress["selected_route"])
	var entry: Dictionary = progress["routes"][id]
	entry["completed"].append(node_id)
	# The transient Results receipt is cleared when the next encounter begins.
	# Persist an independent value so clearing that UI state cannot erase proof.
	if not receipt.is_empty(): entry["receipts"][node_id] = receipt.duplicate(true)
	_rebuild_cursor(id)
	_stamp_combat(id, stocks, damage_percent)
	if not save_progress():
		progress = previous
		return false
	return true


func _chapter_state(route_id: String, node_id: String) -> Dictionary:
	# Replays reconstruct the chapter's earned past, not the completed route's
	# future. Otherwise released Puppets disappear and earlier Gray appears early.
	var state: Dictionary = new_progress()["routes"][route_id]
	for prior in route_data(route_id)["nodes"]:
		if prior["id"] == node_id: break
		if prior.has("recruit"): state["recruited"].append(prior["recruit"])
		if prior.has("first_loss"): state["essence_fighters"].append(prior["first_loss"])
		var receipt: Dictionary = progress["routes"][route_id]["receipts"].get(prior["id"], {})
		for fid in receipt.get("objective_evidence", {}).get("released", []):
			if fid not in state["released"]: state["released"].append(fid)
			if fid not in state["essence_fighters"]: state["essence_fighters"].append(fid)
		state["form"] = prior.get("form_after", state["form"])
	state["essence"] = state["essence_fighters"].size()
	return state


func begin_encounter(replay_id: String = "") -> bool:
	if not active_encounter.is_empty():
		return false
	var node := current_node()
	var replay := not replay_id.is_empty()
	var route_id := str(progress["selected_route"])
	if replay:
		if replay_id not in progress["routes"][route_id]["completed"]:
			return false
		for candidate in route_data(route_id)["nodes"]:
			if str(candidate["id"]) == replay_id:
				node = candidate
	if not bool(node.get("implemented", false)) or node.get("kind") != "STORY_BATTLE":
		return false
	if not save_progress():
		return false
	_attempt_serial += 1
	active_encounter = {"route_id": route_id, "node_id": str(node["id"]), "replay": replay,
		"token": "%s:%d:%d" % [node["id"], Time.get_ticks_usec(), _attempt_serial],
		"objective_contract":node.get("objective_contract", "STOCK_WIN"), "survive_seconds":node.get("survive_seconds", 0),
		"additional_opponent":node.get("additional_opponent", ""), "node":node.duplicate(true),
		"route_state":_chapter_state(route_id, str(node["id"])) if replay else progress["routes"][route_id].duplicate(true),
		"qualifying":not GameState.battle_eval_mode and not route_review_enabled()}
	last_result.clear()
	GameState.mode = "story"
	GameState.arcade_active = false
	GameState.team_mode = false
	GameState.hazards_enabled = false
	GameState.items_enabled = false
	GameState.damage_ratio = 1.0
	GameState.p1_fighter_id = route_data(route_id)["anchor"]
	GameState.p2_fighter_id = str(node["opponent"])
	GameState.p1_body_variant = str(progress["presentation"])
	GameState.p2_body_variant = "male" if progress["presentation"] == "female" else "female"
	GameState.p1_is_cpu = false
	GameState.p2_is_cpu = true
	GameState.cpu_level = 3
	GameState.stocks = 2
	var objective: String = node.get("objective_contract", "STOCK_WIN")
	# A survival duration is a minimum for movement/guard objectives, not a
	# simultaneous deadline that defeats the player before their final step.
	GameState.match_timer_seconds = int(node["survive_seconds"]) if objective == "COSMIC_SURVIVAL" else 180 if objective == "STOCK_WIN" else 0
	GameState.match_type = "stock"
	GameState.ruleset_id = "stock-3"
	GameState.stage_id = str(node["stage"])
	GameState.reset_match()
	return true


func bind_battle_scene(scene: Node, token: String) -> bool:
	if active_encounter.is_empty() or active_encounter["token"] != token or not scene.is_inside_tree() or scene.scene_file_path != "res://scenes/battle/BattleScene.tscn":
		return false
	if _battle_producer != null and is_instance_valid(_battle_producer): return false
	_battle_producer = scene
	return true


func record_battle_result(winner: int, token: String, objective_evidence: Dictionary = {}, producer: Node = null) -> bool:
	if active_encounter.is_empty() or str(active_encounter["token"]) != token or winner not in [1, 2]: return false
	if producer == null or producer != _battle_producer or not producer.is_inside_tree() or producer.get("_active") != false: return false
	if winner == 1 and not validate_objective(active_encounter["node"], objective_evidence): return false
	var receipt := active_encounter.duplicate(true)
	receipt.erase("route_state")
	receipt.erase("node")
	receipt["objective_evidence"] = objective_evidence.duplicate(true)
	receipt["winner"] = winner
	receipt["advanced"] = false
	var player: Node = producer.get("fighter1") if producer != null else null
	var stocks: Variant = player.get("stocks") if player != null else null
	var damage_percent: Variant = player.get("damage_percent") if player != null else null
	var route_id := str(active_encounter.get("route_id", progress.get("selected_route", "")))
	if winner == 1 and not bool(receipt["replay"]):
		if not _complete_node(str(receipt["node_id"]), receipt, stocks, damage_percent): return false
		receipt["advanced"] = true
	else:
		var previous := progress.duplicate(true)
		_stamp_combat(route_id, stocks, damage_percent)
		if not _combat_result(stocks, damage_percent).is_empty() and not save_progress():
			# Failed loss/replay writes must not leave an unsaved checkpoint in
			# memory while Resume Save still refers to the previous signed state.
			progress = previous
			return false
	last_result = receipt.duplicate(true)
	active_encounter.clear()
	_battle_producer = null
	return true


func validate_objective(node: Dictionary, evidence: Variant) -> bool:
	if not evidence is Dictionary: return false
	var kind: String = node.get("objective_contract", "STOCK_WIN")
	if kind == "STOCK_WIN": return evidence.get("stock_win", false)
	if kind == "COSMIC_SURVIVAL": return evidence.get("survived", false) and float(evidence.get("elapsed", 0)) + 0.001 >= float(node["survive_seconds"])
	if not evidence.get("objective_complete", false): return false
	match kind:
		"FIRST_LOSS": return evidence.get("interaction") == node["consequence"]["interaction"] and int(evidence.get("steps", 0)) >= 2 and (node["consequence"]["interaction"] != "LAST_VECTOR_ESCORT" or (evidence.get("decision") == "ESCORT_TEAM" and evidence.get("escorted_fighters", []) is Array and evidence.get("escorted_fighters", []).size() == 5))
		"PUPPET_IMBALANCE": return int(evidence.get("yin_count", 0)) == 3 and int(evidence.get("yang_count", 0)) == 2 and int(evidence.get("player_hits", 0)) > 0
		"PUPPET_EQUILIBRIUM": return int(evidence.get("yin_count", 0)) == 2 and int(evidence.get("yang_count", 0)) == 2 and float(evidence.get("guard_seconds", 0)) >= 8
		"FIRST_RELEASE", "PAIRED_RELEASE":
			if not evidence.get("player_damage", {}) is Dictionary: return false
			var released: Variant = evidence.get("released", [])
			if not released is Array or released.size() != (1 if kind == "FIRST_RELEASE" else 2): return false
			var sides := []
			for fid in released:
				if fid in node["puppets"]["yin"]: sides.append("yin")
				elif fid in node["puppets"]["yang"]: sides.append("yang")
				else: return false
				if float(evidence.get("player_damage", {}).get(fid, 0)) < 40: return false
			return sides == ["yin"] if kind == "FIRST_RELEASE" else released[0] != released[1] and "yin" in sides and "yang" in sides
		"PRISMATIC_TRANSFORMATION": return int(evidence.get("perspectives", 0)) == 6 and evidence.get("form") == "PRISMATIC_GRAY" and int(evidence.get("steps", 0)) == 6
		"GRAY_DEMONSTRATION": return evidence.get("form") == "PRISMATIC_GRAY" and float(evidence.get("elapsed", 0)) >= 18 and evidence.get("attack", false) and evidence.get("guard", false) and evidence.get("traversal", false)
		"SEVENFOLD_REUNION": return int(evidence.get("steps", 0)) == 6
		"SEVENFOLD_TRIAL": return int(evidence.get("identities_exercised", 0)) == 7
		"SEVENFOLD_EQUILIBRIUM": return int(evidence.get("alternations", 0)) >= 6 and float(evidence.get("elapsed", 0)) >= 21
	return false


func abandon_encounter() -> void:
	_battle_producer = null
	active_encounter.clear()
	last_result.clear()
	GameState.mode = "versus"


func validate_canon() -> bool:
	if campaign.get("first_loss_selected", {}) != APPROVED_FIRST_LOSS:
		return false
	var seen := []
	for id in APPROVED_FIRST_LOSS:
		var route := route_data(id)
		var loss: String = APPROVED_FIRST_LOSS[id]
		if route.get("first_loss", {}).get("fighter") != loss or loss in seen:
			return false
		seen.append(loss)
		var count := 0
		for node in route.get("nodes", []):
			if node.has("first_loss"):
				count += 1
				if node["first_loss"] != loss:
					return false
		if count != 1:
			return false
	return seen.size() == 7
