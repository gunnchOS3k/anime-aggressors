extends RefCounted

## Owner progression contract for V1 Story entitlements.
## Qualified route receipts decide unlocks. A saved boolean, a roster list, or a
## draft dialogue hook does not. This file does not grant cosmetics, shoes, or dialogue.

const PREREQUISITE_SET_VERSION := "anime_v1.rosamere_prerequisites.v1"
const YIN_YANG_ROUTE := "kaia-windrow"
const FINAL_REVEAL_ID := "rosamere-final-revelation"
const REJECTED_REVEAL_HOOK := "kaia-windrow:pink_revelation"
const SECRET_FIGHTER_ID := "rosamere"

const SPECTRAL_ROUTES: Array[String] = [
	"kaia-windrow", "ember-vale", "rook-ironside", "juno-spark",
	"nix-calder", "orion-vell", "vesper-nyx",
]
const VARIATION_ROUTES: Array[String] = [
	"ember-vale", "rook-ironside", "juno-spark",
	"nix-calder", "orion-vell", "vesper-nyx",
]
const ROSAMERE_ROUTES: Array[String] = [
	"kaia-windrow", "ember-vale", "rook-ironside", "juno-spark",
	"nix-calder", "orion-vell", "vesper-nyx", "sevenfold-convergence",
]

const OPEN_TRIALS: Array[String] = [
	"resonance_trial", "fractured_accord", "prism_weave",
	"riftline_defense", "echoes_gauntlet",
]
const REVEAL_GATED_TRIALS: Array[String] = ["convergence_unbound"]


static func routes_for_version(version: String) -> Array:
	if version == PREREQUISITE_SET_VERSION:
		return ROSAMERE_ROUTES.duplicate()
	return []


static func has_set(version: String) -> bool:
	return version == PREREQUISITE_SET_VERSION


static func requirement_for_earned_stamp(stamped_version: String) -> Array:
	## A future route added to the current set must not revoke a v1 grant.
	var stamped := routes_for_version(stamped_version)
	if not stamped.is_empty():
		return stamped
	return ROSAMERE_ROUTES.duplicate()


static func added_route_revokes_stamp(stamped_version: String, extra_route: String) -> bool:
	return extra_route in requirement_for_earned_stamp(stamped_version)


static func blank_entitlement(fighter_id: String) -> Dictionary:
	return {
		"fighter_id": fighter_id,
		"earned": false,
		"source": "",
		"grant_count": 0,
		"prerequisite_set_version": "",
		"routes": [],
	}


static func blank_entitlements() -> Dictionary:
	return {
		"yin": blank_entitlement("yin"),
		"yang": blank_entitlement("yang"),
		"rosamere": blank_entitlement("rosamere"),
	}


static func blank_reveal() -> Dictionary:
	return {
		"id": FINAL_REVEAL_ID,
		"available": false,
		"eligible": false,
		"presented": false,
		"script_status": "MISSING_APPROVED_REVEAL_SCRIPT",
		"copy_status": "NOT_OWNER_APPROVED",
		"body": "",
	}


static func fighter_entitlement(fighter_id: String, earned: bool, source: String, stamped_version: String = "") -> Dictionary:
	var row := blank_entitlement(fighter_id)
	row["earned"] = earned
	row["source"] = source if earned else ""
	row["grant_count"] = 1 if earned else 0
	if fighter_id == SECRET_FIGHTER_ID and earned:
		var version := stamped_version if has_set(stamped_version) else PREREQUISITE_SET_VERSION
		row["prerequisite_set_version"] = version
		row["routes"] = routes_for_version(version)
	return row


static func route_is_earned(routes: Dictionary, route_id: String) -> bool:
	var entry: Variant = routes.get(route_id, {})
	if not entry is Dictionary:
		return false
	return bool(entry.get("complete", false)) and bool(entry.get("earned", false))


static func variation_bonuses(routes: Dictionary) -> Dictionary:
	var out := {}
	for route_id in VARIATION_ROUTES:
		if not route_is_earned(routes, route_id):
			continue
		out[route_id] = {
			"route_id": route_id,
			"bonus_id": "variation-bonus:%s" % route_id,
			"earned": true,
			"granted_asset": "",
			"missing_approved_asset": "%s:approved_variation_reward" % route_id,
			"reward_kind": "missing_approved_asset",
			"grant_count": 1,
		}
	return out


static func hint_can_unlock(node: Dictionary) -> bool:
	## Draft copy and the old pink_revelation hook are not an entitlement.
	var node_id := str(node.get("id", ""))
	if node_id == REJECTED_REVEAL_HOOK:
		return false
	var copy_status := str(node.get("copy_status", ""))
	if copy_status.find("DRAFT") >= 0 or copy_status.find("STUB") >= 0:
		return false
	if str(node.get("fighter_hint", "")) == SECRET_FIGHTER_ID:
		return false
	return false


static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return parsed if parsed is Dictionary else {}


static func form_contract() -> Dictionary:
	var data := _read_json("res://data/forms/rosamere.json")
	var manifestations: Array = data.get("ui_manifestations", [])
	var contract: Variant = data.get("gameplay_contracts", {}).get("COMPETITIVE_SELF_LIMITED", {})
	return {
		"manifestations": manifestations,
		"manifestation_count": manifestations.size(),
		"gameplay_contract": "COMPETITIVE_SELF_LIMITED",
		"gameplay_contract_is_form": bool(contract.get("is_story_form", true)) if contract is Dictionary else true,
		"everlasting_requires_mode": data.get("transform_rules", {}).get("everlasting_requires_mode", []),
		"human_art_approved": bool(data.get("art_status", {}).get("HUMAN_ART_APPROVED", true)),
	}


static func trial_scope() -> Dictionary:
	return _read_json("res://data/story/v1_trial_scope.json")


static func cross_game_claim() -> Dictionary:
	return _read_json("res://data/story/v1_cross_game_claim.json")
