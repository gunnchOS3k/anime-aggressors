extends TextureRect
class_name FighterCardPortrait
## Wave020 isolation: bake immutable textures per fighter+context; never share live SubViewports.

const MODEL_SCRIPT = preload("res://scripts/fighters/fighter_model_3d.gd")
const _AssetResolver = preload("res://scripts/visual/fighter_asset_resolver.gd")
const _PresentationContext = preload("res://scripts/visual/presentation_context.gd")
const _PresentationCache = preload("res://scripts/visual/fighter_presentation_cache.gd")
const _Silhouette = preload("res://scripts/ui/fighter_silhouette_card.gd")
const _Appearance = preload("res://scripts/visual/appearance_collection.gd")

static var _baking: Dictionary = {} # cache_key -> generation
static var _bake_queue: Array = []
static var _bakes_active := 0
const _BAKE_SLOTS := 2

var fighter_id: String = ""
var _portrait_context: String = _PresentationContext.CTX_SELECT_CARD
var focused: bool = false
var _body_variant: String = "male"
var _accent: Color = Color(1, 0.85, 0.3)
var _bake_generation: int = 0


func set_body_variant(variant: String) -> void:
	_body_variant = "female" if variant == "female" else "male"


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
		return
	if DisplayServer.get_name() == "headless":
		return
	if self not in _bake_queue:
		_bake_queue.append(self)
	_drain_bake_queue()


static func _drain_bake_queue() -> void:
	while _bakes_active < _BAKE_SLOTS and not _bake_queue.is_empty():
		var card: Variant = _bake_queue.pop_front()
		if not is_instance_valid(card):
			continue
		_bakes_active += 1
		card._bake_portrait()


func _finish_bake_slot() -> void:
	_bakes_active = maxi(0, _bakes_active - 1)
	_drain_bake_queue()


func _bake_portrait() -> void:
	if fighter_id.is_empty():
		_finish_bake_slot()
		return
	var key := _cache_key()
	var gen := _bake_generation
	var cached: Texture2D = _PresentationCache.get_texture(key)
	if cached != null:
		texture = cached
		_finish_bake_slot()
		return
	if bool(_baking.get(key, false)):
		_finish_bake_slot()
		return
	_baking[key] = true
	var presentation: Dictionary = _AssetResolver.resolve_presentation(
		fighter_id, _PresentationContext.resolver_context(_portrait_context)
	)
	if not bool(presentation.get("is_current_canonical", false)):
		_AssetResolver.PLAYER_VISIBLE_LEGACY_CARD_OCCURRENCES += 1
	var host := Node2D.new()
	host.name = "CardBakeHost_%s_%s" % [fighter_id, _portrait_context]
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		_baking[key] = false
		_finish_bake_slot()
		return
	tree.root.add_child(host)
	var model: Node2D = MODEL_SCRIPT.new()
	model.name = "BakeModel"
	host.add_child(model)
	var gs = tree.root.get_node_or_null("/root/GameState")
	var data: Dictionary = {}
	if gs != null and gs.has_method("load_fighter"):
		data = gs.load_fighter(fighter_id).duplicate()
	else:
		data = {"id": fighter_id}
	data["body_variant"] = _body_variant
	if model.has_method("set_presentation_context"):
		model.set_presentation_context(_portrait_context)
	elif model.has_method("set_select_mode"):
		model.set_select_mode(_portrait_context == _PresentationContext.CTX_SELECT_CARD or _portrait_context == _PresentationContext.CTX_SELECT_PREVIEW)
	if model.has_method("configure"):
		model.configure(data)
	if DisplayServer.get_name() == "headless":
		host.queue_free()
		_baking[key] = false
		_finish_bake_slot()
		return
	var img: Image = null
	for _i in 18:
		await tree.process_frame
		if gen != _bake_generation or not is_instance_valid(model):
			break
		if model.has_method("capture_portrait_image"):
			img = model.capture_portrait_image()
		if _opaque_enough(img):
			break
	await RenderingServer.frame_post_draw
	if gen != _bake_generation:
		host.queue_free()
		_baking[key] = false
		_finish_bake_slot()
		return
	if _opaque_enough(img):
		var tex := ImageTexture.create_from_image(img)
		_PresentationCache.put_texture(key, tex, gen)
		if is_instance_valid(self) and gen == _bake_generation:
			texture = tex
	host.queue_free()
	_baking[key] = false
	_finish_bake_slot()


func _cache_key() -> String:
	var key := _PresentationContext.cache_key(fighter_id, _portrait_context, _body_variant)
	var look: Dictionary = _Appearance.preference(fighter_id)
	return "%s::%s::%.2f" % [key, str(look.get("collection", "")), float(look.get("undertone", 0.0))]


func _opaque_enough(img: Image) -> bool:
	if img == null or img.get_width() < 8 or img.get_height() < 8:
		return false
	var hits := 0
	var y := 0
	while y < img.get_height():
		var x := 0
		while x < img.get_width():
			if img.get_pixel(x, y).a > 0.2:
				hits += 1
				if hits >= 12:
					return true
			x += 6
		y += 6
	return false


func _draw() -> void:
	if focused:
		var w := size.x
		var h := size.y
		draw_arc(Vector2(w * 0.5, h * 0.45), minf(w, h) * 0.42, 0.0, TAU, 28, _accent, 2.0)
