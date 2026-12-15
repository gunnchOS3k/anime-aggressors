extends Node
## Pulses named glow sprites on a shipping stage. Reduce-motion leaves them steady.

var _reduce := false
var _time := 0.0


func configure(reduce_motion: bool) -> void:
	_reduce = reduce_motion
	set_process(not _reduce)


func _process(delta: float) -> void:
	_time += delta
	var parent := get_parent()
	if parent == null:
		return
	var index := 0
	for child in parent.get_children():
		if not str(child.name).begins_with("Glow"):
			continue
		if child is CanvasItem:
			var wave := 0.58 + 0.42 * sin(_time * 2.3 + float(index) * 0.65)
			(child as CanvasItem).modulate.a = wave
		index += 1
