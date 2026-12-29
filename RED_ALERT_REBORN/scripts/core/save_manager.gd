class_name SaveManager
extends RefCounted
## Versioned JSON match snapshot serializer/deserializer for Save/Load persistence.
## Stores saves cleanly under user://saves/<slot>.rarsav without risking crashes.

const SAVE_VERSION: int = 1
const SAVE_DIR: String = "user://saves/"
const SETTINGS_PATH: String = "user://settings.cfg"


static func ensure_save_dir() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		DirAccess.make_dir_recursive_absolute(SAVE_DIR)


static func get_slot_path(slot: String) -> String:
	var clean: String = slot.strip_edges().to_lower()
	clean = clean.replace("/", "_").replace("\\", "_").replace("..", "")
	if clean.is_empty():
		clean = "quick"
	return SAVE_DIR + clean + ".rarsav"


static func list_saves() -> Array[String]:
	ensure_save_dir()
	var out: Array[String] = []
	var dir: DirAccess = DirAccess.open(SAVE_DIR)
	if dir == null:
		return out
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while not fname.is_empty():
		if not dir.current_is_dir() and fname.ends_with(".rarsav"):
			out.append(fname.trim_suffix(".rarsav"))
		fname = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out


static func build_snapshot(
	map_id: String,
	gm: Node,
	sim: SimulationManager,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager,
	resources: ResourceManager,
	fog: FogManager = null,
	stats: StatsTracker = null
) -> Dictionary:
	var player_f: String = str(gm.get("player_faction")) if gm != null else "aegis_alliance"
	var enemy_f: String = str(gm.get("enemy_faction")) if gm != null else "iron_pact"
	var b_list: Array = []
	if buildings != null:
		for b in buildings.get_all_buildings():
			if not bool(b["alive"]):
				continue
			var orig: Vector2i = b["origin"]
			var rally: Vector2 = b["rally_point"]
			b_list.append({
				"type_id": str(b["type_id"]),
				"faction": str(b["faction"]),
				"origin": [orig.x, orig.y],
				"hp": float(b["hp"]),
				"repairing": bool(b.get("repairing", false)),
				"rally": [rally.x, rally.y],
			})
	var u_list: Array = []
	if units != null:
		for u in units.get_all_units():
			if not bool(u["alive"]):
				continue
			var pos: Vector2 = u["pos"]
			u_list.append({
				"type_id": str(u["type_id"]),
				"faction": str(u["faction"]),
				"pos": [pos.x, pos.y],
				"hp": float(u["hp"]),
				"facing": float(u["facing"]),
				"turret_angle": float(u["turret_angle"]),
				"xp": int(u.get("xp", 0)),
				"kills": int(u.get("kills", 0)),
				"veterancy": int(u.get("veterancy", 0)),
				"state": str(u.get("state", "idle")),
			})
	var fog_hex: String = ""
	if fog != null:
		fog_hex = fog.export_cells_hex()

	return {
		"version": SAVE_VERSION,
		"timestamp": int(Time.get_unix_time_from_system()),
		"map_id": map_id,
		"tick_count": sim.tick_count if sim != null else 0,
		"player_faction": player_f,
		"enemy_faction": enemy_f,
		"player_subfaction": str(gm.get("player_subfaction")) if gm != null else "",
		"enemy_subfaction": str(gm.get("enemy_subfaction")) if gm != null else "",
		"player_color_id": str(gm.get("player_color_id")) if gm != null else "blue",
		"enemy_color_id": str(gm.get("enemy_color_id")) if gm != null else "red",
		"ai_difficulty": str(gm.get("ai_difficulty")) if gm != null else "normal",
		"fog_enabled": fog.enabled if fog != null else true,
		"credits_player": resources.get_credits(player_f) if resources != null else 2500,
		"credits_enemy": resources.get_credits(enemy_f) if resources != null else 2500,
		"world_size": [world.width, world.height] if world != null else [32, 32],
		"buildings": b_list,
		"units": u_list,
		"fog_hex": fog_hex,
		"stats": stats.to_dict() if stats != null else {},
	}


static func save_match(
	slot: String,
	map_id: String,
	gm: Node,
	sim: SimulationManager,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager,
	resources: ResourceManager,
	fog: FogManager = null,
	stats: StatsTracker = null
) -> bool:
	ensure_save_dir()
	var snap: Dictionary = build_snapshot(
		map_id, gm, sim, world, units, buildings, resources, fog, stats
	)
	var file: FileAccess = FileAccess.open(get_slot_path(slot), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(snap))
	file.close()
	return true


static func read_snapshot(slot: String) -> Dictionary:
	var path: String = get_slot_path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var snap: Dictionary = parsed
	if int(snap.get("version", 0)) != SAVE_VERSION:
		return {}
	return snap


static func apply_snapshot(
	snap: Dictionary,
	gm: Node,
	sim: SimulationManager,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager,
	resources: ResourceManager,
	production: ProductionManager = null,
	fog: FogManager = null,
	stats: StatsTracker = null
) -> bool:
	if snap.is_empty() or world == null or units == null or buildings == null:
		return false
	if int(snap.get("version", 0)) != SAVE_VERSION:
		return false

	var player_f: String = str(snap.get("player_faction", "aegis_alliance"))
	var enemy_f: String = str(snap.get("enemy_faction", "iron_pact"))
	if gm != null:
		gm.set("player_faction", player_f)
		gm.set("enemy_faction", enemy_f)
		if snap.has("player_subfaction"):
			gm.set("player_subfaction", str(snap["player_subfaction"]))
		if snap.has("enemy_subfaction"):
			gm.set("enemy_subfaction", str(snap["enemy_subfaction"]))
		if snap.has("player_color_id"):
			gm.set("player_color_id", str(snap["player_color_id"]))
		if snap.has("enemy_color_id"):
			gm.set("enemy_color_id", str(snap["enemy_color_id"]))
		if snap.has("ai_difficulty") and gm.has_method("set_ai_difficulty"):
			gm.call("set_ai_difficulty", str(snap["ai_difficulty"]))

	units.clear()
	buildings.clear()
	if production != null:
		production.reset()
	if sim != null:
		sim.tick_count = int(snap.get("tick_count", 0))
		if sim.projectiles != null:
			sim.projectiles.clear()
		if sim.effects != null:
			sim.effects.clear()
		if sim.command_bus != null:
			sim.command_bus.reset()

	for b_raw in snap.get("buildings", []):
		if typeof(b_raw) != TYPE_DICTIONARY:
			continue
		var bd: Dictionary = b_raw
		var orig_arr: Array = bd.get("origin", [0, 0])
		var bid: int = buildings.spawn_building(
			str(bd.get("type_id", "")),
			Vector2i(int(orig_arr[0]), int(orig_arr[1])),
			world,
			str(bd.get("faction", player_f))
		)
		if bid > 0:
			var b: Dictionary = buildings.get_building(bid)
			b["hp"] = clampf(float(bd.get("hp", b["max_hp"])), 1.0, float(b["max_hp"]))
			b["repairing"] = bool(bd.get("repairing", false))
			var rally_arr: Array = bd.get("rally", [])
			if rally_arr.size() >= 2:
				b["rally_point"] = Vector2(float(rally_arr[0]), float(rally_arr[1]))

	for u_raw in snap.get("units", []):
		if typeof(u_raw) != TYPE_DICTIONARY:
			continue
		var ud: Dictionary = u_raw
		var pos_arr: Array = ud.get("pos", [0.0, 0.0])
		var pos := Vector2(float(pos_arr[0]), float(pos_arr[1]))
		var cell := Vector2i(int(round(pos.x)), int(round(pos.y)))
		var uid: int = units.spawn_unit(
			str(ud.get("type_id", "")),
			cell,
			str(ud.get("faction", player_f))
		)
		if uid > 0:
			var u: Dictionary = units.get_unit(uid)
			u["pos"] = pos
			u["prev_pos"] = pos
			u["hp"] = clampf(float(ud.get("hp", u["max_hp"])), 1.0, float(u["max_hp"]))
			u["facing"] = float(ud.get("facing", u["facing"]))
			u["turret_angle"] = float(ud.get("turret_angle", u["turret_angle"]))
			u["xp"] = int(ud.get("xp", 0))
			u["kills"] = int(ud.get("kills", 0))
			u["veterancy"] = int(ud.get("veterancy", 0))
			u["state"] = str(ud.get("state", "idle"))

	if resources != null:
		resources.reset(world, 0, player_f, enemy_f)
		resources.add_credits(player_f, int(snap.get("credits_player", 2500)))
		resources.add_credits(enemy_f, int(snap.get("credits_enemy", 2500)))

	if fog != null:
		fog.set_enabled(bool(snap.get("fog_enabled", true)))
		var hex: String = str(snap.get("fog_hex", ""))
		if not hex.is_empty():
			fog.import_cells_hex(hex)

	if stats != null and typeof(snap.get("stats", null)) == TYPE_DICTIONARY:
		stats.from_dict(snap["stats"])

	return true
