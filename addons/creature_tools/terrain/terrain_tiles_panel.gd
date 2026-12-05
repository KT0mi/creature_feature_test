## Inspector panel for terrain art: a TerrainDef (pick which look: the
## default or a biome's) or a TerrainTiles on its own.
##   - the 9-piece autotile sheet cut into its pieces, each labelled with
##     where it goes (empty pieces marked), and the variants;
##   - warnings (sheet not 3 x 3, pieces not the cell's size...);
##   - a live preview board (the battle's own BoardView) with test patterns:
##     shapes (joined areas, bends, a lone cell), a big field (variants),
##     a checkerboard (every cell alone), on plain ground.
## Refreshes when anything is edited in the inspector.
@tool
extends VBoxContainer

const WARNING_COLOR := Color(1, 0.45, 0.4)
## Piece names, by sheet slot (column, row).
const PIECE_NAMES := {
	Vector2i(0, 0): "NW side", Vector2i(1, 0): "top corner", Vector2i(2, 0): "NE side",
	Vector2i(0, 1): "left corner", Vector2i(1, 1): "base", Vector2i(2, 1): "right corner",
	Vector2i(0, 2): "SW side", Vector2i(1, 2): "bottom corner", Vector2i(2, 2): "SE side",
}
## Test patterns: "x" = the terrain being previewed, "." = plain ground.
const PATTERNS := {
	"Shapes": [".........", ".xx...x..", ".xx......", "....xxx..", ".x..x.x..", "....xxx..", "........."],
	"Field": [".......", ".xxxxx.", ".xxxxx.", ".xxxxx.", ".xxxxx.", "......."],
	"Checker": [".......", ".x.x.x.", "..x.x..", ".x.x.x.", "..x.x..", "......."],
}

var _context  # ToolsContext
var _terrain: TerrainDef   # null when editing a TerrainTiles alone
var _tiles: TerrainTiles   # set when editing a TerrainTiles alone

var _look_choice: OptionButton
var _pattern_choice: OptionButton
var _cell_w: SpinBox
var _pieces: GridContainer
var _variants: HFlowContainer
var _warnings: Label
var _viewport: SubViewport
var _board: BoardView
var _looks: Array = []  # [label, Biome or null] per look_choice item
var _refresh_queued := false


## `object`: a TerrainDef or a TerrainTiles.
func _init(context, object: Resource) -> void:
	_context = context
	if object is TerrainDef:
		_terrain = object
	else:
		_tiles = object
	_build_ui()


func _ready() -> void:
	if Engine.is_editor_hint():
		EditorInterface.get_inspector().property_edited.connect(_on_property_edited)
	_fill_looks()
	# Cells as wide as the art (the sheet's pieces, else the tile).
	var look: TerrainTiles = _current()[0]
	if look and look.autotile:
		_cell_w.set_value_no_signal(floorf(look.autotile.get_width() / 3.0))
	elif look and look.tile:
		_cell_w.set_value_no_signal(look.tile.get_width())
	_refresh()


func _exit_tree() -> void:
	if Engine.is_editor_hint() and EditorInterface.get_inspector().property_edited.is_connected(_on_property_edited):
		EditorInterface.get_inspector().property_edited.disconnect(_on_property_edited)


# ----------------------------------------------------------------------- UI

func _build_ui() -> void:
	var title := Label.new()
	title.text = "Terrain tiles"
	title.add_theme_font_size_override("font_size", 14)
	add_child(title)

	var row := HFlowContainer.new()
	if _terrain:
		row.add_child(_label("Look"))
		_look_choice = OptionButton.new()
		_look_choice.item_selected.connect(func(_i: int) -> void: _refresh())
		row.add_child(_look_choice)
	row.add_child(_label("Pattern"))
	_pattern_choice = OptionButton.new()
	for p in PATTERNS:
		_pattern_choice.add_item(p)
	_pattern_choice.item_selected.connect(func(_i: int) -> void: _refresh())
	row.add_child(_pattern_choice)
	row.add_child(_label("Cell width"))
	_cell_w = SpinBox.new()
	_cell_w.min_value = 16
	_cell_w.max_value = 512
	_cell_w.step = 2
	_cell_w.value = 128
	_cell_w.tooltip_text = "The board's cell size (BattleScene.cell_size): width, height = width / 2. Set from the art when it loads."
	_cell_w.value_changed.connect(func(_v: float) -> void: _refresh())
	row.add_child(_cell_w)
	var refresh := Button.new()
	refresh.text = "Refresh"
	refresh.pressed.connect(_refresh)
	row.add_child(refresh)
	add_child(row)

	_warnings = Label.new()
	_warnings.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warnings.add_theme_color_override("font_color", WARNING_COLOR)
	add_child(_warnings)

	# Preview board (the battle's own drawing), scaled to fit.
	var container := SubViewportContainer.new()
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(440, 250)
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_board = BoardView.new()
	_viewport.add_child(_board)
	container.add_child(_viewport)
	var center := CenterContainer.new()
	center.add_child(container)
	add_child(center)

	add_child(_label("Autotile pieces (where each goes on the cell):"))
	_pieces = GridContainer.new()
	_pieces.columns = 3
	add_child(_pieces)
	add_child(_label("Variants:"))
	_variants = HFlowContainer.new()
	add_child(_variants)


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 11)
	return l


## Look choices for a TerrainDef: its default, then each biome it has.
func _fill_looks() -> void:
	if _look_choice == null:
		return
	_look_choice.clear()
	_looks = [["Default", null]]
	for biome in _terrain.biome_tiles:
		if biome != null:
			_looks.append([biome.name if biome.name != "" else String(biome.id), biome])
	for l in _looks:
		_look_choice.add_item(l[0])


# ------------------------------------------------------------------ refresh

func _on_property_edited(_property: String) -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	(func() -> void:
		_refresh_queued = false
		_fill_looks()
		_refresh()).call_deferred()


## The look being shown, and the biome to draw it in.
func _current() -> Array:
	if _tiles:
		return [_tiles, null]
	var i := clampi(_look_choice.selected, 0, _looks.size() - 1) if _look_choice.item_count > 0 else 0
	var biome: Biome = _looks[i][1] if not _looks.is_empty() else null
	return [_terrain.tiles_for(biome), biome]


func _refresh() -> void:
	if not is_inside_tree():
		return
	var current := _current()
	var look: TerrainTiles = current[0]
	var biome: Biome = current[1]
	_show_pieces(look)
	_show_variants(look)
	_warnings.text = "\n".join(_problems(look))
	_warnings.visible = not _warnings.text.is_empty()
	_refresh_board(look, biome)


## Pieces of the sheet, each with its slot's name ("(empty)" if blank).
func _show_pieces(look: TerrainTiles) -> void:
	for c in _pieces.get_children():
		c.queue_free()
	if look == null or look.autotile == null:
		_pieces.add_child(_label("(no autotile sheet)"))
		return
	var sheet := look.autotile
	var piece := (Vector2(sheet.get_size()) / 3.0).floor()
	var image := sheet.get_image()
	for row in 3:
		for col in 3:
			var slot := Vector2i(col, row)
			var box := VBoxContainer.new()
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = Rect2(Vector2(slot) * piece, piece)
			var rect := TextureRect.new()
			rect.texture = atlas
			rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			rect.custom_minimum_size = piece * minf(1.0, 96.0 / piece.x)
			rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			box.add_child(rect)
			var empty := image != null and image.get_region(Rect2i(atlas.region)).is_invisible()
			box.add_child(_label(PIECE_NAMES[slot] + (" (empty)" if empty else "")))
			_pieces.add_child(box)


func _show_variants(look: TerrainTiles) -> void:
	for c in _variants.get_children():
		c.queue_free()
	if look == null or look.variants.is_empty():
		_variants.add_child(_label("(none)"))
		return
	for v in look.variants:
		var rect := TextureRect.new()
		rect.texture = v
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		rect.custom_minimum_size = Vector2(64, 32)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_variants.add_child(rect)


## Things that would draw wrong on the board.
func _problems(look: TerrainTiles) -> PackedStringArray:
	var out := PackedStringArray()
	if look == null:
		out.append("No look: drawn as a grey placeholder. Set `tiles` (or this biome's entry).")
		return out
	var cell := Vector2(_cell_w.value, _cell_w.value / 2.0)
	if look.autotile:
		var size := look.autotile.get_size()
		if int(size.x) % 3 != 0 or int(size.y) % 3 != 0:
			out.append("The autotile sheet (%dx%d) isn't 3 x 3 whole pieces." % [size.x, size.y])
		var piece := (size / 3.0).floor()
		if piece.x != cell.x:
			out.append("Pieces are %d px wide, cells %d: they won't line up." % [piece.x, cell.x])
		elif piece.y < cell.y:
			out.append("Pieces are %d px tall, cells %d: too short." % [piece.y, cell.y])
	elif look.tile and look.tile.get_width() != int(cell.x):
		out.append("The tile is %d px wide, cells %d." % [look.tile.get_width(), cell.x])
	for v in look.variants:
		if v and v.get_width() != int(cell.x):
			out.append("A variant is %d px wide, cells %d." % [v.get_width(), cell.x])
			break
	return out


## The preview: the pattern, "x" = this terrain (its look in the chosen
## biome), "." = plain ground (none if this IS plain), scaled to fit.
func _refresh_board(look: TerrainTiles, biome: Biome) -> void:
	var reg: Node = _context.registry() if _context else null
	var shown := _terrain
	if shown == null:
		# A TerrainTiles alone: a stand-in terrain wearing it.
		shown = TerrainDef.new()
		shown.id = &"__preview__"
		shown.tiles = look
	var ground: TerrainDef = reg.terrains.get(&"plain") if reg else null
	if ground == shown:
		ground = null
	var rows: Array = PATTERNS[_pattern_choice.get_item_text(_pattern_choice.selected)]
	var size := Vector2i(rows[0].length(), rows.size())
	var cells: Array[TerrainDef] = []
	for row in rows:
		for ch in row:
			cells.append(shown if ch == "x" else ground)
	var state := BattleState.new()
	state.set_terrain(size, cells)
	var w := int(_cell_w.value)
	_board.cell_size = Vector2i(w, w / 2)
	_board.biome = biome
	_board.set_state(state)
	var box := _board.board_rect()
	var view := Vector2(_viewport.size)
	var k := minf(1.0, minf((view.x - 8) / box.size.x, (view.y - 8) / box.size.y))
	_board.scale = Vector2.ONE * k
	_board.position = (view - box.size * k) / 2.0 - box.position * k
	_board.queue_redraw()
