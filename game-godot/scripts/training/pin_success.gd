extends RefCounted

## Compares a pinned move-list entry with the move id MoveRunner already emitted.
## This does not parse input and does not decide that a move started.

static func pinned_prompt(entry: Dictionary) -> String:
	return "PINNED: %s  %s" % _label_parts(entry)


static func try_prompt(entry: Dictionary) -> String:
	return "TRY THIS: %s  %s" % _label_parts(entry)


static func success_line(entry: Dictionary) -> String:
	return "SUCCESS: %s  %s" % _label_parts(entry)


static func matches(entry: Dictionary, started_move_id: String) -> bool:
	var pinned_id := str(entry.get("move_id", ""))
	return not pinned_id.is_empty() and pinned_id == str(started_move_id)


static func _label_parts(entry: Dictionary) -> Array:
	var glyphs: Dictionary = entry.get("input_glyphs", {})
	return [str(entry.get("display_name", "")), str(glyphs.get("compact", ""))]
