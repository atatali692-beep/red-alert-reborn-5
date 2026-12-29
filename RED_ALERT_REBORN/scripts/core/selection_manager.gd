class_name SelectionManager
extends Node
## Handles single-tap selection, box marquee multi-selection, double-tap same-type
## selection, and contextual Move / Attack-Move / Attack / Guard / Stop orders.

signal selection_changed(selected_count: int)

var units: UnitManager
var buildings: BuildingManager
var world: WorldManager
var effects: EffectManager
var resources: ResourceManager
var production: ProductionManager
var fog: FogManager = null
var command_bus: CommandBus = null

var marquee_active: bool = false
var marquee_start_screen: Vector2 = Vector2.ZERO
var marquee_end_screen: Vector2 = Vector2.ZERO
var attack_move_armed: bool = false
var queue_mode: bool = false
var group_assign_mode: bool = false
var placement_active: bool = false
var placement_tab: String = "building"
var placement_type_id: String = ""
var placement_cell: Vector2i = Vector2i(10, 20)
var placement_footprint: Vector2i = Vector2i(2, 2)
var placement_valid: bool = false

var _control_groups: Dictionary = {
	1: [],
	2: [],
	3: [],
	4: [],
	5: [],
}


func set_fog(p_fog: FogManager) -> void:
	fog = p_fog


func set_command_bus(p_bus: CommandBus) -> void:
	command_bus = p_bus


func set_economy(p_resources: ResourceManager, p_production: ProductionManager) -> void:
	resources = p_resources
	production = p_production


func setup(
	p_units: UnitManager,
	p_buildings: BuildingManager,
	p_world: WorldManager,
	p_effects: EffectManager
) -> void:
	units = p_units
	buildings = p_buildings
	world = p_world
	effects = p_effects


func handle_tap(world_iso_pos: Vector2, is_double_tap: bool, camera: Camera2D) -> void:
	var player_f: String = Services.player_faction(self)
	if placement_active and production != null:
		update_placement_hover(world_iso_pos)
		var bid: int = production.place_ready_building(
			player_f, placement_cell, world, buildings, units, placement_tab
		)
		if bid > 0:
			placement_active = false
			placement_tab = "building"
			placement_type_id = ""
			var placed_b: Dictionary = buildings.get_building(bid)
			if not placed_b.is_empty():
				effects.spawn_command_ring(placed_b["pos"], false)
		else:
			effects.spawn_command_ring(
				Vector2(float(placement_cell.x), float(placement_cell.y)), true
			)
		return

	var selected_ids: Array[int] = units.get_selected_ids()
	var hit_unit: Dictionary = _pick_unit(world_iso_pos)
	var hit_building: Dictionary = _pick_building(world_iso_pos)
	var q_order: bool = queue_mode or Input.is_key_pressed(KEY_SHIFT)

	if attack_move_armed and not selected_ids.is_empty():
		# Contextual Attack-Move command if armed
		attack_move_armed = false
		var grid_dest: Vector2 = world.iso_to_grid_accurate(world_iso_pos)
		if command_bus != null:
			command_bus.enqueue("attack_move", player_f, {"unit_ids": selected_ids, "dest": grid_dest, "queue": q_order})
		else:
			units.issue_group_move(selected_ids, grid_dest, world, true, q_order)
			effects.spawn_command_ring(grid_dest, true)
	elif not hit_unit.is_empty() and str(hit_unit["faction"]) == player_f:
		# Tap friendly unit -> select (or double-tap to select all visible same type)
		units.clear_selection()
		buildings.clear_selection()
		if is_double_tap:
			_select_visible_same_type(str(hit_unit["type_id"]), camera)
		else:
			units.set_unit_selected(int(hit_unit["id"]), true)
		selection_changed.emit(units.get_selected_ids().size())
	elif not hit_unit.is_empty() and str(hit_unit["faction"]) != player_f:
		# Tap enemy unit -> attack order if units selected
		if not selected_ids.is_empty():
			if command_bus != null:
				command_bus.enqueue("attack", player_f, {"unit_ids": selected_ids, "target_kind": "unit", "target_id": int(hit_unit["id"]), "pos": hit_unit["pos"]})
			else:
				for uid in selected_ids:
					units.issue_attack_order(uid, "unit", int(hit_unit["id"]))
				effects.spawn_command_ring(hit_unit["pos"], true)
	elif not hit_building.is_empty() and str(hit_building["faction"]) != player_f:
		# Engineer capture if selected engineer is in range; otherwise attack order
		var eng_id: int = _find_selected_engineer(selected_ids)
		if eng_id > 0 and _is_engineer_in_reach(eng_id, hit_building):
			if command_bus != null:
				command_bus.enqueue("engineer_action", player_f, {"unit_id": eng_id, "building_id": int(hit_building["id"])})
			else:
				units.try_engineer_action(eng_id, int(hit_building["id"]), buildings)
				effects.spawn_command_ring(hit_building["pos"], false)
		elif not selected_ids.is_empty():
			if command_bus != null:
				command_bus.enqueue("attack", player_f, {"unit_ids": selected_ids, "target_kind": "building", "target_id": int(hit_building["id"]), "pos": hit_building["pos"]})
			else:
				for uid in selected_ids:
					units.issue_attack_order(uid, "building", int(hit_building["id"]))
				effects.spawn_command_ring(hit_building["pos"], true)
	elif not hit_building.is_empty() and str(hit_building["faction"]) == player_f:
		# Tap friendly damaged building with selected engineer -> instant repair
		var eng_f_id: int = _find_selected_engineer(selected_ids)
		if eng_f_id > 0 and float(hit_building["hp"]) < float(hit_building["max_hp"]) - 1.0 and _is_engineer_in_reach(eng_f_id, hit_building):
			if command_bus != null:
				command_bus.enqueue("engineer_action", player_f, {"unit_id": eng_f_id, "building_id": int(hit_building["id"])})
			else:
				units.try_engineer_action(eng_f_id, int(hit_building["id"]), buildings)
				effects.spawn_command_ring(hit_building["pos"], false)
		elif bool(hit_building.get("is_refinery", false)) and resources != null and not _collect_selected_harvesters(selected_ids, true).is_empty():
			var harv_dump_ids: Array[int] = _collect_selected_harvesters(selected_ids, true)
			if command_bus != null:
				command_bus.enqueue("force_dump", player_f, {"unit_ids": harv_dump_ids, "building_id": int(hit_building["id"])})
			else:
				for hid in harv_dump_ids:
					resources.command_force_dump(hid, buildings, world, units, int(hit_building["id"]))
				effects.spawn_command_ring(hit_building["pos"], false)
		else:
			# Tap friendly building -> select building
			units.clear_selection()
			buildings.clear_selection()
			hit_building["selected"] = true
			selection_changed.emit(0)
	elif not selected_ids.is_empty():
		# Tap ore cell with harvester(s) -> harvest_patch; otherwise normal move order
		var dest: Vector2 = world.iso_to_grid_accurate(world_iso_pos)
		dest = Vector2(
			clampf(dest.x, 0.5, float(world.width) - 1.5),
			clampf(dest.y, 0.5, float(world.height) - 1.5)
		)
		var tap_cell := Vector2i(int(round(dest.x)), int(round(dest.y)))
		var tap_is_ore: bool = (
			world.in_bounds_v(tap_cell)
			and world.get_terrain(tap_cell.x, tap_cell.y) == WorldManager.TerrainType.ORE
			and world.get_ore_amount(tap_cell.x, tap_cell.y) > 0
			and resources != null
		)
		var harv_ids: Array[int] = _collect_selected_harvesters(selected_ids, false) if tap_is_ore else []
		if not harv_ids.is_empty():
			if command_bus != null:
				command_bus.enqueue("harvest_patch", player_f, {"unit_ids": harv_ids, "cell": tap_cell})
			else:
				for hid in harv_ids:
					resources.command_harvest_cell(hid, tap_cell, world, units)
				effects.spawn_command_ring(Vector2(float(tap_cell.x), float(tap_cell.y)), false)
			var other_ids: Array[int] = []
			for uid in selected_ids:
				if not harv_ids.has(uid):
					other_ids.append(uid)
			if not other_ids.is_empty():
				if command_bus != null:
					command_bus.enqueue("move", player_f, {"unit_ids": other_ids, "dest": dest, "queue": q_order})
				else:
					units.issue_group_move(other_ids, dest, world, false, q_order)
					effects.spawn_command_ring(dest, false)
		elif command_bus != null:
			command_bus.enqueue("move", player_f, {"unit_ids": selected_ids, "dest": dest, "queue": q_order})
		else:
			units.issue_group_move(selected_ids, dest, world, false, q_order)
			effects.spawn_command_ring(dest, false)
	else:
		var sel_b: Dictionary = buildings.get_selected_building()
		if not sel_b.is_empty() and not str(sel_b["produces"]).is_empty():
			var r_dest: Vector2 = world.iso_to_grid_accurate(world_iso_pos)
			if command_bus != null:
				command_bus.enqueue("rally_point", player_f, {"building_id": int(sel_b["id"]), "dest": r_dest})
			else:
				buildings.set_rally_point(int(sel_b["id"]), r_dest, world)
				effects.spawn_command_ring(r_dest, false)
		else:
			units.clear_selection()
			buildings.clear_selection()
			selection_changed.emit(0)


func finish_marquee(viewport: Viewport, _camera: Camera2D) -> void:
	marquee_active = false
	var rect := Rect2(marquee_start_screen, marquee_end_screen - marquee_start_screen).abs()
	if rect.size.x < 10.0 and rect.size.y < 10.0:
		return
	units.clear_selection()
	buildings.clear_selection()
	var xform: Transform2D = viewport.get_canvas_transform()
	var player_f: String = Services.player_faction(self)
	for u in units.get_all_units():
		if not u["alive"] or str(u["faction"]) != player_f:
			continue
		var alt_px: float = float(u.get("altitude", 0.0)) * IsometricRenderer.AIR_ALTITUDE_PX
		var iso_pos: Vector2 = world.grid_to_iso(u["pos"]) + Vector2(0.0, -alt_px)
		var screen_pos: Vector2 = xform * iso_pos
		if rect.has_point(screen_pos):
			u["selected"] = true
	selection_changed.emit(units.get_selected_ids().size())


func command_stop() -> void:
	attack_move_armed = false
	var ids: Array[int] = units.get_selected_ids()
	if ids.is_empty():
		return
	if command_bus != null:
		command_bus.enqueue("stop", Services.player_faction(self), {"unit_ids": ids})
		return
	for uid in ids:
		units.issue_stop_order(uid)


func command_guard() -> void:
	attack_move_armed = false
	var ids: Array[int] = units.get_selected_ids()
	if ids.is_empty():
		return
	if command_bus != null:
		command_bus.enqueue("guard", Services.player_faction(self), {"unit_ids": ids})
		return
	for uid in ids:
		units.issue_guard_order(uid)


func command_scatter() -> void:
	attack_move_armed = false
	var ids: Array[int] = units.get_selected_ids()
	if ids.is_empty():
		return
	if command_bus != null:
		command_bus.enqueue("scatter", Services.player_faction(self), {"unit_ids": ids})
		return
	units.issue_scatter_order(ids, world)
	var center := Vector2.ZERO
	var count: int = 0
	for uid in ids:
		var u: Dictionary = units.get_unit(uid)
		if not u.is_empty() and u["alive"]:
			center += Vector2(u["pos"])
			count += 1
	if count > 0:
		effects.spawn_command_ring(center / float(count), false)


func arm_attack_move() -> void:
	if units.get_selected_ids().is_empty():
		return
	attack_move_armed = not attack_move_armed


func toggle_queue_mode() -> bool:
	queue_mode = not queue_mode
	return queue_mode


func toggle_group_assign_mode() -> bool:
	group_assign_mode = not group_assign_mode
	return group_assign_mode


func arm_building_placement(type_id: String, tab: String = "building") -> bool:
	var reg: Node = Services.data_registry(self)
	if reg == null or type_id.is_empty():
		return false
	var def: Dictionary = reg.call("get_building", type_id)
	if def.is_empty():
		return false
	var fp_arr: Array = def.get("footprint", [2, 2])
	placement_active = true
	placement_tab = tab
	placement_type_id = type_id
	placement_footprint = Vector2i(int(fp_arr[0]), int(fp_arr[1]))
	attack_move_armed = false
	placement_valid = buildings.can_place_structure_def(
		placement_cell, def, Services.player_faction(self), world
	)
	return true


func cancel_placement() -> void:
	placement_active = false
	placement_tab = "building"
	placement_type_id = ""
	placement_valid = false


func update_placement_hover(world_iso_pos: Vector2) -> void:
	if not placement_active or world == null:
		return
	var g: Vector2 = world.iso_to_grid_accurate(world_iso_pos)
	var ox: int = clampi(int(round(g.x)) - int(placement_footprint.x * 0.5), 0, world.width - 1)
	var oy: int = clampi(int(round(g.y)) - int(placement_footprint.y * 0.5), 0, world.height - 1)
	placement_cell = Vector2i(ox, oy)
	var reg: Node = Services.data_registry(self)
	var def: Dictionary = reg.call("get_building", placement_type_id) if reg != null else {}
	placement_valid = buildings.can_place_structure_def(
		placement_cell, def, Services.player_faction(self), world
	)


func command_repair_building() -> bool:
	var sel_b: Dictionary = buildings.get_selected_building()
	if sel_b.is_empty():
		return false
	return buildings.toggle_repair(int(sel_b["id"]))


func command_sell_building() -> int:
	var sel_b: Dictionary = buildings.get_selected_building()
	if sel_b.is_empty():
		return 0
	return buildings.sell_building(int(sel_b["id"]), resources)


func command_force_dump_selected() -> bool:
	if resources == null or units == null or buildings == null or world == null:
		return false
	var selected_ids: Array[int] = units.get_selected_ids()
	var harv_ids: Array[int] = _collect_selected_harvesters(selected_ids, true)
	if harv_ids.is_empty():
		return false
	var player_f: String = Services.player_faction(self)
	if command_bus != null:
		command_bus.enqueue("force_dump", player_f, {"unit_ids": harv_ids, "building_id": -1})
		return true
	var any_ok: bool = false
	for hid in harv_ids:
		if resources.command_force_dump(hid, buildings, world, units, -1):
			any_ok = true
	return any_ok


func assign_control_group(slot: int) -> int:
	if slot < 1 or slot > 5:
		return 0
	var ids: Array[int] = units.get_selected_ids()
	_control_groups[slot] = ids.duplicate()
	group_assign_mode = false
	return ids.size()


func recall_control_group(slot: int, camera: Camera2D = null) -> int:
	if slot < 1 or slot > 5:
		return 0
	var pruned: Array[int] = _prune_control_group(slot)
	if pruned.is_empty():
		return 0
	units.clear_selection()
	buildings.clear_selection()
	var center := Vector2.ZERO
	for uid in pruned:
		units.set_unit_selected(uid, true)
		var u: Dictionary = units.get_unit(uid)
		center += Vector2(u["pos"])
	selection_changed.emit(pruned.size())
	if camera != null and camera is CameraManager:
		(camera as CameraManager).focus_world_iso(world.grid_to_iso(center / float(pruned.size())))
	return pruned.size()


func get_control_group_count(slot: int) -> int:
	if slot < 1 or slot > 5:
		return 0
	return _prune_control_group(slot).size()


func select_all_combat(camera: Camera2D = null) -> int:
	var player_f: String = Services.player_faction(self)
	units.clear_selection()
	buildings.clear_selection()
	var count: int = 0
	var center := Vector2.ZERO
	for u in units.get_all_units():
		if not u["alive"] or str(u["faction"]) != player_f:
			continue
		if bool(u.get("is_harvester", false)):
			continue
		u["selected"] = true
		center += Vector2(u["pos"])
		count += 1
	selection_changed.emit(count)
	if count > 0 and camera != null and camera is CameraManager:
		(camera as CameraManager).focus_world_iso(world.grid_to_iso(center / float(count)))
	return count


func select_idle_harvester(camera: Camera2D = null) -> bool:
	var player_f: String = Services.player_faction(self)
	for u in units.get_all_units():
		if not u["alive"] or str(u["faction"]) != player_f:
			continue
		if not bool(u.get("is_harvester", false)):
			continue
		units.clear_selection()
		buildings.clear_selection()
		u["selected"] = true
		selection_changed.emit(1)
		if camera != null and camera is CameraManager:
			(camera as CameraManager).focus_world_iso(world.grid_to_iso(u["pos"]))
		return true
	return false


func handle_control_group_button(slot: int, camera: Camera2D = null) -> void:
	if group_assign_mode:
		assign_control_group(slot)
	else:
		recall_control_group(slot, camera)


func filter_selected_by_category(category: String) -> int:
	var kept: int = 0
	for uid in units.get_selected_ids():
		var u: Dictionary = units.get_unit(uid)
		if u.is_empty() or not u["alive"]:
			continue
		if str(u["category"]) == category:
			kept += 1
		else:
			u["selected"] = false
	selection_changed.emit(kept)
	return kept


func _prune_control_group(slot: int) -> Array[int]:
	var alive_ids: Array[int] = []
	var stored: Array = _control_groups.get(slot, [])
	for raw_id in stored:
		var uid: int = int(raw_id)
		var u: Dictionary = units.get_unit(uid)
		if not u.is_empty() and u["alive"]:
			alive_ids.append(uid)
	_control_groups[slot] = alive_ids
	return alive_ids


func _select_visible_same_type(type_id: String, camera: Camera2D) -> void:
	var vp: Viewport = camera.get_viewport()
	var vp_rect := Rect2(Vector2.ZERO, vp.get_visible_rect().size)
	var xform: Transform2D = vp.get_canvas_transform()
	var player_f: String = Services.player_faction(self)
	for u in units.get_all_units():
		if not u["alive"] or str(u["faction"]) != player_f:
			continue
		if str(u["type_id"]) != type_id:
			continue
		var alt_s: float = float(u.get("altitude", 0.0)) * IsometricRenderer.AIR_ALTITUDE_PX
		var screen_pos: Vector2 = xform * (world.grid_to_iso(u["pos"]) + Vector2(0.0, -alt_s))
		if vp_rect.has_point(screen_pos):
			u["selected"] = true


func _pick_unit(world_iso_pos: Vector2) -> Dictionary:
	var best_u: Dictionary = {}
	var best_d: float = 42.0
	var player_f: String = Services.player_faction(self)
	var use_fog: bool = fog != null and fog.enabled
	for u in units.get_all_units():
		if not u["alive"]:
			continue
		if use_fog and str(u["faction"]) != player_f and not fog.is_visible_world(u["pos"]):
			continue
		var alt_px: float = float(u.get("altitude", 0.0)) * IsometricRenderer.AIR_ALTITUDE_PX
		var u_iso: Vector2 = world.grid_to_iso(u["pos"]) + Vector2(0.0, -14.0 - alt_px)
		var d: float = world_iso_pos.distance_to(u_iso)
		if d < best_d:
			best_d = d
			best_u = u
	return best_u


func _pick_building(world_iso_pos: Vector2) -> Dictionary:
	var player_f: String = Services.player_faction(self)
	var use_fog: bool = fog != null and fog.enabled
	for b in buildings.get_all_buildings():
		if not b["alive"]:
			continue
		if use_fog and str(b["faction"]) != player_f and not fog.is_explored_world(b["pos"]):
			continue
		var b_iso: Vector2 = world.grid_to_iso(b["pos"]) + Vector2(0.0, -28.0)
		var fp: Vector2i = b["footprint"]
		var hit_r: float = float(maxi(fp.x, fp.y)) * 34.0
		if world_iso_pos.distance_to(b_iso) <= hit_r:
			return b
	return {}


func _find_selected_engineer(selected_ids: Array[int]) -> int:
	for uid in selected_ids:
		var u: Dictionary = units.get_unit(uid)
		if not u.is_empty() and u["alive"] and bool(u.get("is_engineer", false)):
			return uid
	return -1


func _collect_selected_harvesters(selected_ids: Array[int], require_cargo: bool = false) -> Array[int]:
	var out: Array[int] = []
	for uid in selected_ids:
		var u: Dictionary = units.get_unit(uid)
		if u.is_empty() or not u["alive"]:
			continue
		if not bool(u.get("is_harvester", false)):
			continue
		if require_cargo and (resources == null or resources.get_harvester_cargo(uid) <= 0.1):
			continue
		out.append(uid)
	return out


func _is_engineer_in_reach(eng_id: int, target_b: Dictionary) -> bool:
	var eng: Dictionary = units.get_unit(eng_id)
	if eng.is_empty() or not eng["alive"] or target_b.is_empty():
		return false
	var fp: Vector2i = target_b.get("footprint", Vector2i(2, 2))
	var max_reach: float = float(maxi(fp.x, fp.y)) * 0.75 + 1.5
	return (eng["pos"] as Vector2).distance_to(target_b["pos"]) <= max_reach

