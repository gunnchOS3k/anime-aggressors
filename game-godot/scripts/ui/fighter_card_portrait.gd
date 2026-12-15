extends TextureRect
class_name FighterCardPortrait
## Bake one immutable portrait per fighter+context. Tiles must not stay on the stick-figure stand-in.

const MODEL_SCRIPT = preload("res://scripts/fighters/fighter_model_3d.gd")
const _AssetResolver = preload("res://scripts/visual/fighter_asset_resolver.gd")
const _PresentationContext = preload("res://scripts/visual/presentation_context.gd")
const _PresentationCache = preload("res://scripts/visual/fighter_presentation_cache.gd")
const _Silhouette = preload("res://scripts/ui/fighter_silhouette_card.gd")
const _Appearance = preload("res://scripts/visual/appearance_collection.gd")
const _BAKER_SCRIPT = preload("res://scripts/ui/roster_portrait_baker.gd")

static var _baker: Node
static var _jobs: Array = []
const _BAKE_SLOTS := 2
const _BAKE_FRAMES := 36

var fighter_id: String = ""
var _portrait_context: String = _PresentationContext.CTX_SELECT_CARD
var focused: bool = false
var _body_variant: String = "male"
var _accent: Color = Color(1, 0.85, 0.3)
var _bake_generation: int = 0
var _baked: bool = false


func set_body_variant(variant: String) -> void:
	_body_variant = "female" if variant == "female" else "male"


func portrait_is_baked() -> bool:
	return _baked


func configure(id: String, _primary_color: Color, accent_color: Color) -> void:
	configure_for_context(id, _primary_color, accent_color, _PresentationContext.CTX_SELECT_CARD)


func configure_for_context(id: String, _primary_color: Color, accent_color: Color, context: String) -> void:
	fighter_id = id
	_portrait_context = _PresentationContext.normalize_context(context)
	var identity: Dictionary = {}
	var contract := load("res://scripts/visual/elemental_material_contract.gd")
	if contract != null and contract.has_method("identity_colors"):
		identity = contract.identity_colors(id)
	_accent = identity.get("tile_accent", accent_color)
	var primary: Color = identity.get("tile_primary", _primary_color)
	_bake_generation += 1
	_baked = false
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture = ImageTexture.create_from_image(_Silhouette.raster_fallback(fighter_id, primary, _accent))
	_enqueue_bake()


func set_focused(value: bool) -> void:
	focused = value
	modulate = Color(1.12, 1.12, 1.18, 1.0) if focused else Color(1, 1, 1, 1)
	queue_redraw()


func _enqueue_bake() -> void:
	var key := _cache_key()
	var cached: Texture2D = _PresentationCache.get_texture(key)
	if cached != null:
		texture = cached
		_baked = true
		return
	if DisplayServer.get_name() == "headless":
		return
	var kept: Array = []
	for job in _jobs:
		if job.get("card") != self:
			kept.append(job)
		else:
			_release_job(job)
	_jobs = kept
	_jobs.append({
		"card": self,
		"key": key,
		"gen": _bake_generation,
		"fighter_id": fighter_id,
		"context": _portrait_context,
		"body": _body_variant,
		"phase": "queued",
		"frames": 0,
		"host": null,
		"model": null,
	})
	_ensure_baker()


static func _ensure_baker() -> void:
	if _baker != null and is_instance_valid(_baker):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	_baker = _BAKER_SCRIPT.new()
	_baker.name = "RosterPortraitBaker"
	tree.root.add_child(_baker)


static func advance_bakes() -> void:
	var running := 0
	for job in _jobs:
		if str(job.get("phase", "")) == "rendering":
			running += 1
	var i := 0
	while i < _jobs.size():
		var job: Dictionary = _jobs[i]
		## A typed Node assignment throws if the tile was rebuilt and freed.
		var card_v: Variant = job.get("card")
		if not is_instance_valid(card_v):
			_release_job(job)
			_jobs.remove_at(i)
			continue
		var card: Node = card_v
		if str(job.get("phase", "")) == "queued":
			if running >= _BAKE_SLOTS:
				i += 1
				continue
			if not _start_job(job):
				_release_job(job)
				_jobs.remove_at(i)
				continue
			running += 1
		if str(job.get("phase", "")) == "rendering":
			job["frames"] = int(job.get("frames", 0)) + 1
			if int(job["frames"]) >= 4 and _try_finish_job(job):
				_release_job(job)
				_jobs.remove_at(i)
				running = maxi(0, running - 1)
				continue
		i += 1


static func _start_job(job: Dictionary) -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return false
	var host := Node2D.new()
	host.name = "CardBakeHost_%s" % str(job.get("fighter_id", ""))
	tree.root.add_child(host)
	var model: Node2D = MODEL_SCRIPT.new()
	model.name = "BakeModel"
	host.add_child(model)
	var gs = tree.root.get_node_or_null("/root/GameState")
	var data: Dictionary = {}
	if gs != null and gs.has_method("load_fighter"):
		data = gs.load_fighter(str(job.get("fighter_id", ""))).duplicate()
	else:
		data = {"id": str(job.get("fighter_id", ""))}
	data["body_variant"] = str(job.get("body", "male"))
	if model.has_method("set_presentation_context"):
		model.set_presentation_context(str(job.get("context", "")))
	if model.has_method("configure"):
		model.configure(data)
	job["host"] = host
	job["model"] = model
	job["phase"] = "rendering"
	job["frames"] = 0
	return true


static func _try_finish_job(job: Dictionary) -> bool:
	var card_v: Variant = job.get("card")
	if not is_instance_valid(card_v):
		return true
	var card: Node = card_v
	var model_v: Variant = job.get("model")
	var model: Node = model_v if is_instance_valid(model_v) else null
	var gen := int(job.get("gen", -1))
	if not is_instance_valid(card) or int(card._bake_generation) != gen:
		return true
	var img: Image = null
	if is_instance_valid(model) and model.has_method("capture_portrait_image"):
		img = model.capture_portrait_image()
	var source := ""
	if is_instance_valid(model) and model.has_method("get_presentation_trace"):
		source = str(model.get_presentation_trace().get("source", ""))
	var ready := figure_image_accepted(img) and source == "COLLECTIBLE_V1_CANDIDATE"
	if not ready and int(job.get("frames", 0)) < _BAKE_FRAMES:
		return false
	print("PORTRAIT_BAKE fighter=", job.get("fighter_id", ""), " source=", source, " accepted=", ready, " frames=", job.get("frames", 0))
	if ready:
		img = promote_portrait_alpha(img)
		var tex := ImageTexture.create_from_image(img)
		_PresentationCache.put_texture(str(job.get("key", "")), tex, gen)
		if is_instance_valid(card) and int(card._bake_generation) == gen:
			card.texture = tex
			card._baked = true
	return true


static func _release_job(job: Dictionary) -> void:
	var host_v: Variant = job.get("host")
	if is_instance_valid(host_v):
		(host_v as Node).queue_free()
	job["host"] = null
	job["model"] = null


static func figure_image_accepted(img: Image) -> bool:
	## Viewport portraits are at least the select-card size. The stick fallback is 96×120.
	if img == null or img.get_width() < 128 or img.get_height() < 128:
		return false
	var hits := 0
	var y := 0
	while y < img.get_height():
		var x := 0
		while x < img.get_width():
			var c: Color = img.get_pixel(x, y)
			var luma: float = c.r + c.g + c.b
			if (c.a > 0.15 and luma > 0.12) or (c.a <= 0.15 and luma > 0.45):
				hits += 1
				if hits >= 24:
					return true
			x += 4
		y += 4
	return false


static func promote_portrait_alpha(img: Image) -> Image:
	if img == null:
		return img
	var out := img.duplicate()
	var lit := 0
	var low := 0
	var y := 0
	while y < out.get_height():
		var x := 0
		while x < out.get_width():
			var c: Color = out.get_pixel(x, y)
			var luma: float = c.r + c.g + c.b
			if luma > 0.2:
				lit += 1
				if c.a < 0.2:
					low += 1
			x += 6
		y += 6
	if lit < 20 or low < int(float(lit) * 0.6):
		return out
	for py in out.get_height():
		for px in out.get_width():
			var color: Color = out.get_pixel(px, py)
			var luma: float = (color.r + color.g + color.b) / 3.0
			if color.a < 0.2 and luma > 0.08:
				color.a = clampf(luma * 1.4, 0.0, 1.0)
				out.set_pixel(px, py, color)
	return out


func _cache_key() -> String:
	var key := _PresentationContext.cache_key(fighter_id, _portrait_context, _body_variant)
	var look: Dictionary = _Appearance.preference(fighter_id)
	return "%s::%s::%.2f" % [key, str(look.get("collection", "")), float(look.get("undertone", 0.0))]


func _draw() -> void:
	if focused:
		var w := size.x
		var h := size.y
		draw_arc(Vector2(w * 0.5, h * 0.45), minf(w, h) * 0.42, 0.0, TAU, 28, _accent, 2.0)
