extends RefCounted

## Public copy for a profile that has not persisted the secret fighter.
## A live match may still show her name when another player brought her in.

const SECRET_ID := "rosamere"
const SECRET_NAME := "Rosamere"
const SECRET_TITLE := "The First Bloom"

const TIPS: Array[String] = [
	"The seven spectrum fighters are available before Story.",
	"Training, Versus, Arcade, and PartyLink do not wait on a campaign ending.",
	"Story keeps its own records. A profile list is not a campaign receipt.",
]


static func redact(text: String, persisted: bool) -> String:
	if persisted:
		return text
	var out := text
	var needles := [SECRET_NAME, SECRET_TITLE, SECRET_ID]
	for needle in needles:
		var lower := out.to_lower()
		var mark: String = str(needle).to_lower()
		var at := lower.find(mark)
		while at >= 0:
			out = out.substr(0, at) + out.substr(at + mark.length())
			lower = out.to_lower()
			at = lower.find(mark)
	return out


static func select_labels(ids: Array, name_of: Callable, persisted: bool) -> PackedStringArray:
	var labels := PackedStringArray()
	for id in ids:
		if str(id) == SECRET_ID and not persisted:
			continue
		labels.append(redact(str(name_of.call(str(id))), persisted))
	return labels


static func loading_status(persisted: bool) -> String:
	return redact("Loading fighters and stages. %s" % TIPS[0], persisted)


static func tutorial_lines(labels: PackedStringArray, persisted: bool) -> PackedStringArray:
	var lines := PackedStringArray()
	lines.append(redact("Tutorial uses the selectable roster.", persisted))
	if labels.is_empty():
		return lines
	lines.append(redact("Practice roster: %s" % ", ".join(labels), persisted))
	return lines


static func replay_public_label(roster: Array, name_of: Callable, author_persisted: bool, guest_brought: bool) -> String:
	var labels: PackedStringArray = []
	for id in roster:
		var fighter_id := str(id)
		if fighter_id == SECRET_ID and not author_persisted and not guest_brought:
			continue
		var show_secret := author_persisted or guest_brought or fighter_id != SECRET_ID
		if fighter_id == SECRET_ID and show_secret:
			labels.append(SECRET_NAME)
		else:
			labels.append(redact(str(name_of.call(fighter_id)), author_persisted or guest_brought))
	return ", ".join(labels)


static func match_hud_name(fighter_id: String, present_in_match: bool, fallback: String) -> String:
	## Competitive readability wins once she is actually in the match.
	if fighter_id == SECRET_ID and present_in_match:
		return SECRET_NAME
	if fighter_id == SECRET_ID:
		return "Fighter"
	return fallback


static func notification_text(text: String, persisted: bool) -> String:
	return redact(text, persisted)


static func collection_label(count: int, persisted: bool) -> String:
	return redact("%d fighters" % count, persisted)


static func localization_lines(persisted: bool) -> PackedStringArray:
	var lines := PackedStringArray([
		"Versus",
		"Training",
		"Tutorial",
		"Arcade",
		"Team",
		"Custom Game",
		"Online",
		"PartyLink",
	])
	if persisted:
		lines.append(SECRET_NAME)
	return lines


static func contains_secret(text: String) -> bool:
	var lower := text.to_lower()
	return lower.find(SECRET_ID) >= 0 or lower.find("first bloom") >= 0
