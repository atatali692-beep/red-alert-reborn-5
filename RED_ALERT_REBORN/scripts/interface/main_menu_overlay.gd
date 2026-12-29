class_name MainMenuOverlay
extends CanvasLayer
## Red Alert 2-inspired Main Menu and Skirmish Setup Lobby overlay.
## Allows picking any battlefield map (32x32 to 192x192) with a live minimap
## preview, main faction (Aegis Alliance vs Iron Pact), fictional sub-nation
## (with real economy/combat bonuses), independent team color swatches, AI
## difficulty, starting credits, and Fog of War toggle.

signal launch_skirmish(config: Dictionary)

const MENU_BG: Color = Color(0.03, 0.05, 0.09, 0.94)
const PANEL_BG: Color = Color(0.06, 0.09, 0.14, 0.96)
const ACCENT_CYAN: Color = Color(0.22, 0.78, 0.98)
const ACCENT_GOLD: Color = Color(0.96, 0.76, 0.22)
const ACCENT_RED: Color = Color(0.92, 0.28, 0.26)

var _root: Control
var _home_panel: PanelContainer
var _lobby_panel: PanelContainer
var _about_panel: PanelContainer

var _map_list: VBoxContainer
var _map_title_lbl: Label
var _map_desc_lbl: Label
var _map_preview: Control
var _preview_map_data: Dictionary = {}
var _map_btns: Dictionary = {}

var _p_faction_btn: OptionButton
var _p_sub_btn: OptionButton
var _p_bonus_lbl: Label
var _p_color_row: HBoxContainer
var _p_color_btns: Dictionary = {}

var _e_faction_btn: OptionButton
var _e_sub_btn: OptionButton
var _e_bonus_lbl: Label
var _e_color_row: HBoxContainer
var _e_color_btns: Dictionary = {}

var _diff_btn: OptionButton
var _cred_btn: OptionButton
var _fog_check: CheckButton

var _selected_map_id: String = "crescent_delta_128"
var _p_faction: String = "aegis_alliance"
var _p_sub: String = "levant_republic"
var _p_color: String = "blue"
var _e_faction: String = "iron_pact"
var _e_sub: String = "al_qasr"
var _e_color: String = "red"
var _difficulty: String = "normal"
var _credits: int = 5000
var _fog_enabled: bool = true


func _ready() -> void:
	layer = 10
	_build_ui()
	_populate_from_registry()
	show_home()


func show_home() -> void:
	visible = true
	_home_panel.visible = true
	_lobby_panel.visible = false
	_about_panel.visible = false


func show_lobby() -> void:
	visible = true
	_home_panel.visible = false
	_lobby_panel.visible = true
	_about_panel.visible = false
	_refresh_lobby_view()


func hide_menu() -> void:
	visible = false


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = MENU_BG
	_root.add_child(backdrop)

	_build_home_panel()
	_build_lobby_panel()
	_build_about_panel()


func _build_home_panel() -> void:
	_home_panel = PanelContainer.new()
	_home_panel.set_anchors_preset(Control.PRESET_CENTER)
	_home_panel.offset_left = -260
	_home_panel.offset_top = -185
	_home_panel.offset_right = 260
	_home_panel.offset_bottom = 185
	_home_panel.add_theme_stylebox_override("panel", _style(PANEL_BG, ACCENT_CYAN, 2))
	_root.add_child(_home_panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 12)
	_home_panel.add_child(vbox)

	var title := Label.new()
	title.text = "RED ALERT REBORN"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.modulate = ACCENT_GOLD
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "TACTICAL COMMAND  •  AEGIS ALLIANCE vs IRON PACT"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 13)
	sub.modulate = Color(0.70, 0.86, 0.96)
	vbox.add_child(sub)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 10)
	vbox.add_child(spacer)

	var skirmish_btn := _make_btn("SKIRMISH SETUP  (Maps / Nations / Colors)", 48, ACCENT_CYAN)
	skirmish_btn.pressed.connect(show_lobby)
	vbox.add_child(skirmish_btn)

	var quick_btn := _make_btn("QUICK PLAY  (Crescent Delta 128x128)", 46, Color(0.24, 0.88, 0.54))
	quick_btn.pressed.connect(func() -> void: _emit_launch())
	vbox.add_child(quick_btn)

	var about_btn := _make_btn("FACTIONS & NATIONS BRIEFING", 42, Color(0.65, 0.76, 0.90))
	about_btn.pressed.connect(func() -> void:
		_home_panel.visible = false
		_about_panel.visible = true
	)
	vbox.add_child(about_btn)


func _build_lobby_panel() -> void:
	_lobby_panel = PanelContainer.new()
	_lobby_panel.set_anchors_preset(Control.PRESET_CENTER)
	_lobby_panel.offset_left = -560
	_lobby_panel.offset_top = -310
	_lobby_panel.offset_right = 560
	_lobby_panel.offset_bottom = 310
	_lobby_panel.add_theme_stylebox_override("panel", _style(PANEL_BG, ACCENT_CYAN, 2))
	_root.add_child(_lobby_panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	_lobby_panel.add_child(outer)

	var header := HBoxContainer.new()
	outer.add_child(header)

	var h_title := Label.new()
	h_title.text = "SKIRMISH BATTLE CONFIGURATION"
	h_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_title.add_theme_font_size_override("font_size", 22)
	h_title.modulate = ACCENT_GOLD
	header.add_child(h_title)

	var back_btn := _make_btn("Back", 36, Color(0.75, 0.82, 0.92))
	back_btn.custom_minimum_size = Vector2(88, 36)
	back_btn.pressed.connect(show_home)
	header.add_child(back_btn)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)
	outer.add_child(cols)

	# --- Column 1: Map Picker & Live Preview ---
	var map_col := VBoxContainer.new()
	map_col.custom_minimum_size = Vector2(310, 0)
	map_col.add_theme_constant_override("separation", 6)
	cols.add_child(map_col)

	var mlbl := Label.new()
	mlbl.text = "1. BATTLEFIELD MAP"
	mlbl.modulate = ACCENT_CYAN
	map_col.add_child(mlbl)

	var m_scroll := ScrollContainer.new()
	m_scroll.custom_minimum_size = Vector2(0, 175)
	m_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	map_col.add_child(m_scroll)

	_map_list = VBoxContainer.new()
	_map_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_list.add_theme_constant_override("separation", 4)
	m_scroll.add_child(_map_list)

	_map_preview = Control.new()
	_map_preview.custom_minimum_size = Vector2(280, 180)
	_map_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_preview.draw.connect(_draw_map_preview)
	map_col.add_child(_map_preview)

	_map_title_lbl = Label.new()
	_map_title_lbl.add_theme_font_size_override("font_size", 14)
	_map_title_lbl.modulate = ACCENT_GOLD
	map_col.add_child(_map_title_lbl)

	_map_desc_lbl = Label.new()
	_map_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_map_desc_lbl.add_theme_font_size_override("font_size", 12)
	_map_desc_lbl.modulate = Color(0.78, 0.86, 0.94)
	map_col.add_child(_map_desc_lbl)

	# --- Column 2: Forces (Player & Enemy AI Side / Nation / Color) ---
	var forces_col := VBoxContainer.new()
	forces_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	forces_col.add_theme_constant_override("separation", 10)
	cols.add_child(forces_col)

	var flbl := Label.new()
	flbl.text = "2. COMMANDERS, NATIONS & COLORS"
	flbl.modulate = ACCENT_CYAN
	forces_col.add_child(flbl)

	# Player box
	var p_box := PanelContainer.new()
	p_box.add_theme_stylebox_override("panel", _style(Color(0.08, 0.13, 0.20, 0.95), Color(0.28, 0.65, 0.96), 1))
	forces_col.add_child(p_box)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 6)
	p_box.add_child(pv)

	var ph := Label.new()
	ph.text = "YOUR COMMAND (PLAYER)"
	ph.modulate = Color(0.45, 0.86, 1.0)
	pv.add_child(ph)

	_p_faction_btn = OptionButton.new()
	_p_faction_btn.add_item("Aegis Alliance", 0)
	_p_faction_btn.add_item("Iron Pact", 1)
	_p_faction_btn.item_selected.connect(func(idx: int) -> void:
		_p_faction = "aegis_alliance" if idx == 0 else "iron_pact"
		_reload_subfaction_options(_p_sub_btn, _p_faction, true)
		_refresh_lobby_view()
	)
	pv.add_child(_p_faction_btn)

	_p_sub_btn = OptionButton.new()
	_p_sub_btn.item_selected.connect(func(idx: int) -> void:
		_p_sub = str(_p_sub_btn.get_item_metadata(idx))
		_refresh_lobby_view()
	)
	pv.add_child(_p_sub_btn)

	_p_bonus_lbl = Label.new()
	_p_bonus_lbl.add_theme_font_size_override("font_size", 12)
	_p_bonus_lbl.modulate = Color(0.45, 0.96, 0.62)
	pv.add_child(_p_bonus_lbl)

	var pclbl := Label.new()
	pclbl.text = "Team Color:"
	pclbl.add_theme_font_size_override("font_size", 12)
	pv.add_child(pclbl)

	_p_color_row = HBoxContainer.new()
	_p_color_row.add_theme_constant_override("separation", 6)
	pv.add_child(_p_color_row)

	# Enemy AI box
	var e_box := PanelContainer.new()
	e_box.add_theme_stylebox_override("panel", _style(Color(0.16, 0.08, 0.10, 0.95), ACCENT_RED, 1))
	forces_col.add_child(e_box)
	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", 6)
	e_box.add_child(ev)

	var eh := Label.new()
	eh.text = "ENEMY COMMAND (AI)"
	eh.modulate = Color(1.0, 0.56, 0.52)
	ev.add_child(eh)

	_e_faction_btn = OptionButton.new()
	_e_faction_btn.add_item("Aegis Alliance", 0)
	_e_faction_btn.add_item("Iron Pact", 1)
	_e_faction_btn.select(1)
	_e_faction_btn.item_selected.connect(func(idx: int) -> void:
		_e_faction = "aegis_alliance" if idx == 0 else "iron_pact"
		_reload_subfaction_options(_e_sub_btn, _e_faction, false)
		_refresh_lobby_view()
	)
	ev.add_child(_e_faction_btn)

	_e_sub_btn = OptionButton.new()
	_e_sub_btn.item_selected.connect(func(idx: int) -> void:
		_e_sub = str(_e_sub_btn.get_item_metadata(idx))
		_refresh_lobby_view()
	)
	ev.add_child(_e_sub_btn)

	_e_bonus_lbl = Label.new()
	_e_bonus_lbl.add_theme_font_size_override("font_size", 12)
	_e_bonus_lbl.modulate = Color(1.0, 0.78, 0.42)
	ev.add_child(_e_bonus_lbl)

	var eclbl := Label.new()
	eclbl.text = "AI Color:"
	eclbl.add_theme_font_size_override("font_size", 12)
	ev.add_child(eclbl)

	_e_color_row = HBoxContainer.new()
	_e_color_row.add_theme_constant_override("separation", 6)
	ev.add_child(_e_color_row)

	# --- Column 3: Match Rules & Launch ---
	var rules_col := VBoxContainer.new()
	rules_col.custom_minimum_size = Vector2(240, 0)
	rules_col.add_theme_constant_override("separation", 10)
	cols.add_child(rules_col)

	var rlbl := Label.new()
	rlbl.text = "3. MATCH RULES"
	rlbl.modulate = ACCENT_CYAN
	rules_col.add_child(rlbl)

	var dlbl := Label.new()
	dlbl.text = "AI Difficulty:"
	rules_col.add_child(dlbl)

	_diff_btn = OptionButton.new()
	_diff_btn.add_item("Easy", 0)
	_diff_btn.add_item("Normal", 1)
	_diff_btn.add_item("Hard", 2)
	_diff_btn.select(1)
	_diff_btn.item_selected.connect(func(idx: int) -> void:
		_difficulty = "easy" if idx == 0 else ("normal" if idx == 1 else "hard")
	)
	rules_col.add_child(_diff_btn)

	var crlbl := Label.new()
	crlbl.text = "Starting Credits:"
	rules_col.add_child(crlbl)

	_cred_btn = OptionButton.new()
	_cred_btn.add_item("$2,500 (Tight)", 0)
	_cred_btn.add_item("$5,000 (Standard)", 1)
	_cred_btn.add_item("$10,000 (High Oil)", 2)
	_cred_btn.select(1)
	_cred_btn.item_selected.connect(func(idx: int) -> void:
		_credits = 2500 if idx == 0 else (5000 if idx == 1 else 10000)
	)
	rules_col.add_child(_cred_btn)

	_fog_check = CheckButton.new()
	_fog_check.text = "Fog of War (Shroud)"
	_fog_check.button_pressed = true
	_fog_check.toggled.connect(func(pressed: bool) -> void: _fog_enabled = pressed)
	rules_col.add_child(_fog_check)

	var flex := Control.new()
	flex.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rules_col.add_child(flex)

	var launch_btn := _make_btn("LAUNCH BATTLE", 58, Color(0.18, 0.90, 0.50))
	launch_btn.add_theme_font_size_override("font_size", 18)
	launch_btn.pressed.connect(_emit_launch)
	rules_col.add_child(launch_btn)


func _build_about_panel() -> void:
	_about_panel = PanelContainer.new()
	_about_panel.set_anchors_preset(Control.PRESET_CENTER)
	_about_panel.offset_left = -360
	_about_panel.offset_top = -220
	_about_panel.offset_right = 360
	_about_panel.offset_bottom = 220
	_about_panel.add_theme_stylebox_override("panel", _style(PANEL_BG, ACCENT_GOLD, 2))
	_root.add_child(_about_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_about_panel.add_child(v)

	var t := Label.new()
	t.text = "TWO MAJOR FACTIONS & SUB-NATIONS"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 20)
	t.modulate = ACCENT_GOLD
	v.add_child(t)

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.text = (
		"AEGIS ALLIANCE — High precision, fast rail turrets & balanced economy.\n"
		+ "  • Federation of Valeria: +8% Build Speed\n"
		+ "  • Levant Maritime Republic (جمهورية المشرق البحرية): +15% Harvest Speed, +10% Ore Yield\n"
		+ "  • Oasis Accord (تحالف الواحة): +12% Vehicle Speed, -5% Vehicle Cost\n"
		+ "  • Boreal Union: +10% Vehicle Armor HP\n\n"
		+ "IRON PACT — Heavy armor, splash artillery & aggressive expansion.\n"
		+ "  • Krasnograd Republic: +10% Vehicle Armor HP\n"
		+ "  • Al-Qasr Vanguard (طليعة القصر): +12% Infantry HP, +10% Build Speed\n"
		+ "  • Dune Syndicate (نقابة الكثبان): +15% Vehicle Speed, +12% Ore Yield\n"
		+ "  • Valkyr Steelworks: -10% Vehicle Cost, -8% Infantry Cost\n\n"
		+ "Team Colors (8 choices) are independent from factions just like classic RTS skirmish."
	)
	v.add_child(body)

	var close_btn := _make_btn("Back to Menu", 42, ACCENT_CYAN)
	close_btn.pressed.connect(show_home)
	v.add_child(close_btn)


func _populate_from_registry() -> void:
	var reg: Node = Services.data_registry(self)
	if reg == null:
		return

	# Maps
	for c in _map_list.get_children():
		c.queue_free()
	_map_btns.clear()
	var catalog: Array = reg.call("get_map_catalog")
	for entry in catalog:
		var mid: String = str(entry["id"])
		var sz_lbl: String = str(entry.get("size_label", ""))
		var title_s: String = str(entry.get("title", entry.get("short_name", mid)))
		var btn := _make_btn("%s  [%s]" % [title_s, sz_lbl], 38, Color(0.55, 0.72, 0.90))
		btn.pressed.connect(func() -> void:
			_selected_map_id = mid
			_load_preview_map(mid)
			_refresh_lobby_view()
		)
		_map_list.add_child(btn)
		_map_btns[mid] = btn

	# Team color swatches
	var colors: Array = reg.call("get_team_colors")
	_build_color_swatches(_p_color_row, _p_color_btns, colors, true)
	_build_color_swatches(_e_color_row, _e_color_btns, colors, false)

	_reload_subfaction_options(_p_sub_btn, _p_faction, true)
	_reload_subfaction_options(_e_sub_btn, _e_faction, false)
	_load_preview_map(_selected_map_id)


func _build_color_swatches(
	container: HBoxContainer, store: Dictionary, colors: Array, is_player: bool
) -> void:
	for c in container.get_children():
		c.queue_free()
	store.clear()
	for entry in colors:
		var cid: String = str(entry.get("id", "blue"))
		var hex: String = str(entry.get("hex", "#2563EB"))
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(30, 30)
		btn.tooltip_text = str(entry.get("name", cid))
		btn.focus_mode = Control.FOCUS_NONE
		var sb := _style(Color(hex), Color(0.15, 0.20, 0.28), 2)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		btn.pressed.connect(func() -> void:
			if is_player:
				_p_color = cid
			else:
				_e_color = cid
			_refresh_lobby_view()
		)
		container.add_child(btn)
		store[cid] = sb


func _reload_subfaction_options(btn: OptionButton, faction_id: String, is_player: bool) -> void:
	btn.clear()
	var reg: Node = Services.data_registry(self)
	if reg == null:
		return
	var subs: Array = reg.call("get_subfactions", faction_id)
	var pick_idx: int = 0
	var wanted: String = _p_sub if is_player else _e_sub
	for i in range(subs.size()):
		var s: Dictionary = subs[i]
		var sid: String = str(s.get("id", ""))
		var label: String = "%s (%s)" % [str(s.get("name", sid)), str(s.get("name_ar", ""))]
		btn.add_item(label, i)
		btn.set_item_metadata(i, sid)
		if sid == wanted:
			pick_idx = i
	if not subs.is_empty():
		btn.select(pick_idx)
		var final_id: String = str(btn.get_item_metadata(pick_idx))
		if is_player:
			_p_sub = final_id
		else:
			_e_sub = final_id


func _load_preview_map(map_id: String) -> void:
	var reg: Node = Services.data_registry(self)
	if reg == null:
		return
	_preview_map_data = reg.call("load_map", map_id)
	for entry in reg.call("get_map_catalog"):
		if str(entry["id"]) == map_id:
			_map_title_lbl.text = "%s (%s • %s)" % [
				str(entry.get("title", map_id)),
				str(entry.get("size_label", "")),
				str(entry.get("biome", "")),
			]
			_map_desc_lbl.text = str(entry.get("description", ""))
			break
	if _map_preview != null:
		_map_preview.queue_redraw()


func _refresh_lobby_view() -> void:
	for mid in _map_btns.keys():
		var b: Button = _map_btns[mid]
		b.modulate = ACCENT_GOLD if mid == _selected_map_id else Color.WHITE

	for cid in _p_color_btns.keys():
		var sb: StyleBoxFlat = _p_color_btns[cid]
		sb.border_color = Color.WHITE if cid == _p_color else Color(0.10, 0.14, 0.20)
	for cid in _e_color_btns.keys():
		var sb: StyleBoxFlat = _e_color_btns[cid]
		sb.border_color = Color.WHITE if cid == _e_color else Color(0.10, 0.14, 0.20)

	var reg: Node = Services.data_registry(self)
	if reg != null:
		var ps: Dictionary = reg.call("get_subfaction", _p_faction, _p_sub)
		_p_bonus_lbl.text = "Bonus: %s" % str(ps.get("specialty", "Balanced"))
		var es: Dictionary = reg.call("get_subfaction", _e_faction, _e_sub)
		_e_bonus_lbl.text = "Bonus: %s" % str(es.get("specialty", "Balanced"))


func _draw_map_preview() -> void:
	if _map_preview == null:
		return
	var sz: Vector2 = _map_preview.size
	_map_preview.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.16, 0.26, 0.15))
	if _preview_map_data.is_empty():
		return
	var mw: float = maxf(1.0, float(_preview_map_data.get("width", 32)))
	var mh: float = maxf(1.0, float(_preview_map_data.get("height", 32)))
	var sx: float = sz.x / mw
	var sy: float = sz.y / mh

	for feat in _preview_map_data.get("features", []):
		if typeof(feat) != TYPE_DICTIONARY:
			continue
		var op: String = str(feat.get("op", ""))
		var t: String = str(feat.get("terrain", "grass"))
		var col := Color(0.28, 0.42, 0.22)
		if t == "water":
			col = Color(0.14, 0.44, 0.72)
		elif t == "bridge":
			col = Color(0.76, 0.72, 0.62)
		elif t == "cliff":
			col = Color(0.48, 0.44, 0.38)
		elif t == "road":
			col = Color(0.45, 0.45, 0.46)
		elif t == "ramp":
			col = Color(0.68, 0.58, 0.42)
		elif t == "dirt":
			col = Color(0.42, 0.36, 0.24)
		if op == "rect":
			_map_preview.draw_rect(
				Rect2(float(feat["x"]) * sx, float(feat["y"]) * sy, float(feat["w"]) * sx, float(feat["h"]) * sy),
				col
			)
		elif op == "ellipse":
			_map_preview.draw_circle(
				Vector2(float(feat["cx"]) * sx, float(feat["cy"]) * sy),
				maxf(2.0, float(feat["rx"]) * sx),
				col
			)
		elif op == "organic_river":
			var pts: Array = feat.get("points", [])
			var rw: float = maxf(2.0, float(feat.get("half_width", 3.0)) * sx * 2.0)
			for i in range(pts.size() - 1):
				_map_preview.draw_line(
					Vector2(float(pts[i][0]) * sx, float(pts[i][1]) * sy),
					Vector2(float(pts[i + 1][0]) * sx, float(pts[i + 1][1]) * sy),
					Color(0.14, 0.44, 0.72),
					rw
				)
		elif op == "line":
			var lpts: Array = feat.get("points", [])
			for i in range(lpts.size() - 1):
				_map_preview.draw_line(
					Vector2(float(lpts[i][0]) * sx, float(lpts[i][1]) * sy),
					Vector2(float(lpts[i + 1][0]) * sx, float(lpts[i + 1][1]) * sy),
					Color(0.55, 0.55, 0.56),
					1.6
				)
		elif op == "ore_field":
			_map_preview.draw_circle(
				Vector2(float(feat["cx"]) * sx, float(feat["cy"]) * sy),
				maxf(3.0, float(feat["radius"]) * sx),
				Color(0.95, 0.76, 0.18)
			)

	# Draw base spawn markers
	var pb: Array = _preview_map_data.get("player_base_origin", [mw * 0.2, mh * 0.8])
	var eb: Array = _preview_map_data.get("enemy_base_origin", [mw * 0.8, mh * 0.2])
	_map_preview.draw_circle(Vector2(float(pb[0]) * sx, float(pb[1]) * sy), 6.0, Color(0.28, 0.82, 1.0))
	_map_preview.draw_circle(Vector2(float(eb[0]) * sx, float(eb[1]) * sy), 6.0, Color(0.98, 0.30, 0.26))
	_map_preview.draw_rect(Rect2(Vector2.ZERO, sz), ACCENT_CYAN, false, 1.5)


func _emit_launch() -> void:
	hide_menu()
	launch_skirmish.emit({
		"map_id": _selected_map_id,
		"player_faction": _p_faction,
		"player_subfaction": _p_sub,
		"player_color_id": _p_color,
		"enemy_faction": _e_faction,
		"enemy_subfaction": _e_sub,
		"enemy_color_id": _e_color,
		"ai_difficulty": _difficulty,
		"starting_credits": _credits,
		"fog_enabled": _fog_enabled,
	})


func _make_btn(txt: String, h: float, border: Color) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.custom_minimum_size = Vector2(0, h)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", _style(Color(0.09, 0.13, 0.19, 0.96), border, 1))
	btn.add_theme_stylebox_override("hover", _style(Color(0.14, 0.20, 0.29, 0.98), Color.WHITE, 1))
	return btn


func _style(bg: Color, border: Color, bw: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = bw
	sb.border_width_right = bw
	sb.border_width_top = bw
	sb.border_width_bottom = bw
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb
