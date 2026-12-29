extends Node2D
## Main scene bootstrapper wiring World, Simulation, Units, Buildings,
## Combat, Projectiles, Effects, AI, Camera, Selection, Touch Input, HUD,
## and the Red Alert 2-style Main Menu / Skirmish Setup Lobby.

const GameManagerScript = preload("res://scripts/core/game_manager.gd")

var world: WorldManager
var units: UnitManager
var buildings: BuildingManager
var projectiles: ProjectileManager
var effects: EffectManager
var combat: CombatManager
var ai: AIManager
var sim: SimulationManager
var resources: ResourceManager
var production: ProductionManager
var fog: FogManager
var command_bus: CommandBus
var stats: StatsTracker
var audio: AudioManager
var pathfinder: PathfindingManager
var selection: SelectionManager
var camera: CameraManager
var renderer: IsometricRenderer
var input_layer: CanvasLayer
var input_ctrl: MobileInputController
var hud: HudController
var menu_overlay: MainMenuOverlay

var _map_index: int = 0
var _active_config: Dictionary = {}


func _ready() -> void:
	world = WorldManager.new()
	world.name = "WorldManager"
	add_child(world)

	units = UnitManager.new()
	units.name = "UnitManager"
	add_child(units)

	buildings = BuildingManager.new()
	buildings.name = "BuildingManager"
	add_child(buildings)

	projectiles = ProjectileManager.new()
	projectiles.name = "ProjectileManager"
	add_child(projectiles)

	effects = EffectManager.new()
	effects.name = "EffectManager"
	add_child(effects)

	combat = CombatManager.new()
	combat.name = "CombatManager"
	add_child(combat)

	ai = AIManager.new()
	ai.name = "AIManager"
	add_child(ai)

	sim = SimulationManager.new()
	sim.name = "SimulationManager"
	add_child(sim)

	resources = ResourceManager.new()
	resources.name = "ResourceManager"
	add_child(resources)

	production = ProductionManager.new()
	production.name = "ProductionManager"
	add_child(production)

	fog = FogManager.new()
	fog.name = "FogManager"
	add_child(fog)

	command_bus = CommandBus.new()
	command_bus.name = "CommandBus"
	add_child(command_bus)

	stats = StatsTracker.new()
	stats.name = "StatsTracker"
	add_child(stats)

	audio = AudioManager.new()
	audio.name = "AudioManager"
	add_child(audio)

	pathfinder = PathfindingManager.new()
	pathfinder.name = "PathfindingManager"
	add_child(pathfinder)

	selection = SelectionManager.new()
	selection.name = "SelectionManager"
	add_child(selection)

	camera = CameraManager.new()
	camera.name = "CameraManager"
	camera.enabled = true
	add_child(camera)

	renderer = IsometricRenderer.new()
	renderer.name = "IsometricRenderer"
	add_child(renderer)

	input_layer = CanvasLayer.new()
	input_layer.name = "InputLayer"
	input_layer.layer = 1
	add_child(input_layer)

	input_ctrl = MobileInputController.new()
	input_ctrl.name = "MobileInputController"
	input_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	input_layer.add_child(input_ctrl)

	hud = HudController.new()
	hud.name = "HudController"
	hud.layer = 5
	add_child(hud)

	menu_overlay = MainMenuOverlay.new()
	menu_overlay.name = "MainMenuOverlay"
	menu_overlay.layer = 10
	add_child(menu_overlay)

	units.unit_destroyed.connect(_on_unit_destroyed)
	units.unit_crushed.connect(_on_unit_crushed)
	units.air_unit_crashed.connect(_on_air_unit_crashed)
	buildings.building_destroyed.connect(_on_building_destroyed)
	buildings.building_captured.connect(_on_building_captured)
	production.unit_trained.connect(_on_unit_trained)
	production.building_placed.connect(_on_building_placed)
	production.production_completed.connect(_on_production_completed)
	resources.ore_delivered.connect(_on_ore_delivered)
	audio.eva_announced.connect(_on_eva_announced)
	world.bridge_state_changed.connect(_on_bridge_state_changed)
	hud.restart_requested.connect(_start_active_map)
	hud.main_menu_requested.connect(_open_main_menu)
	hud.spawn_stress_requested.connect(_spawn_benchmark_wave)
	hud.map_cycle_requested.connect(_cycle_map)
	hud.grid_overlay_toggled.connect(_on_toggle_grid_overlay)
	hud.fog_toggled.connect(_on_toggle_fog)
	hud.quick_save_requested.connect(_on_quick_save)
	hud.quick_load_requested.connect(_on_quick_load)
	hud.mute_toggled.connect(_on_toggle_mute)
	menu_overlay.launch_skirmish.connect(_on_launch_skirmish)

	renderer.setup(world, units, buildings, projectiles, effects, selection)
	renderer.set_resources(resources)
	renderer.set_fog(fog)
	renderer.set_simulation(sim)
	command_bus.set_dependencies(world, units, buildings, resources, production, effects)
	sim.setup(world, units, buildings, projectiles, effects, combat, ai, resources, production, fog)
	sim.set_runtime_services(command_bus, stats, audio)
	sim.set_pathfinder(pathfinder)
	selection.setup(units, buildings, world, effects)
	selection.set_economy(resources, production)
	selection.set_fog(fog)
	selection.set_command_bus(command_bus)
	input_ctrl.setup(camera, selection)
	hud.setup(sim, units, buildings, selection, input_ctrl, world, camera, renderer)
	hud.set_economy(resources, production)
	hud.set_fog(fog)
	hud.set_runtime_services(stats, audio)
	if hud.minimap != null:
		hud.minimap.set_command_context(selection, command_bus)

	# Load default battlefield behind the Main Menu and pause until LAUNCH BATTLE
	_start_active_map()
	var gm: Node = Services.game_manager(self)
	if gm != null:
		gm.call("set_state", GameManagerScript.GameState.PAUSED)
	hud.visible = false
	menu_overlay.show_home()


func _process(delta: float) -> void:
	sim.advance(delta)


func _input(event: InputEvent) -> void:
	if selection == null or not selection.placement_active:
		return
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		var xform: Transform2D = get_viewport().get_canvas_transform().affine_inverse()
		selection.update_placement_hover(xform * event.position)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if ke.keycode == KEY_ESCAPE:
		if selection.placement_active:
			selection.cancel_placement()
		elif not menu_overlay.visible:
			_open_main_menu()
	elif ke.keycode == KEY_X:
		selection.command_scatter()
	elif ke.keycode >= KEY_1 and ke.keycode <= KEY_5:
		var slot: int = int(ke.keycode) - int(KEY_0)
		if ke.ctrl_pressed:
			selection.assign_control_group(slot)
		else:
			selection.recall_control_group(slot, camera)


func _open_main_menu() -> void:
	var gm: Node = Services.game_manager(self)
	if gm != null:
		gm.call("set_state", GameManagerScript.GameState.PAUSED)
	hud.visible = false
	menu_overlay.show_lobby()


func _on_launch_skirmish(config: Dictionary) -> void:
	_active_config = config.duplicate()
	var reg: Node = Services.data_registry(self)
	if reg != null:
		var catalog: Array = reg.call("get_map_catalog")
		var target_id: String = str(config.get("map_id", ""))
		for i in range(catalog.size()):
			if str(catalog[i]["id"]) == target_id:
				_map_index = i
				break
	hud.visible = true
	_start_active_map()


func _cycle_map() -> void:
	var reg: Node = Services.data_registry(self)
	if reg == null:
		return
	var catalog: Array = reg.call("get_map_catalog")
	if catalog.is_empty():
		return
	_map_index = (_map_index + 1) % catalog.size()
	_active_config["map_id"] = str(catalog[_map_index]["id"])
	_start_active_map()


func _on_toggle_grid_overlay() -> void:
	renderer.toggle_grid_overlay()


func _on_toggle_fog() -> void:
	fog.toggle_enabled()
	if fog.enabled:
		fog.update_vision(units, buildings, Services.player_faction(self), true)


func _start_active_map() -> void:
	var reg: Node = Services.data_registry(self)
	var gm: Node = Services.game_manager(self)
	if reg == null or gm == null:
		push_error("Missing DataRegistry or GameManager autoload.")
		return
	var catalog: Array = reg.call("get_map_catalog")
	var map_data: Dictionary = {}
	if not catalog.is_empty():
		var entry: Dictionary = catalog[_map_index % catalog.size()]
		map_data = reg.call("load_map", str(entry["path"]))
	if map_data.is_empty():
		map_data = reg.call("load_mission", "res://data/missions/stage1_skirmish.json")
	if map_data.is_empty():
		push_error("Failed to load active map JSON.")
		return

	var player_f: String = str(_active_config.get("player_faction", map_data.get("player_faction", "aegis_alliance")))
	var enemy_f: String = str(_active_config.get("enemy_faction", map_data.get("enemy_faction", "iron_pact")))
	var start_credits: int = int(_active_config.get("starting_credits", map_data.get("starting_credits", 2500)))
	var use_fog: bool = bool(_active_config.get("fog_enabled", true))

	gm.set("player_faction", player_f)
	gm.set("enemy_faction", enemy_f)
	gm.set("player_subfaction", str(_active_config.get("player_subfaction", "valeria")))
	gm.set("enemy_subfaction", str(_active_config.get("enemy_subfaction", "krasnograd")))
	gm.set("player_color_id", str(_active_config.get("player_color_id", "blue")))
	gm.set("enemy_color_id", str(_active_config.get("enemy_color_id", "red")))
	if _active_config.has("ai_difficulty"):
		gm.call("set_ai_difficulty", str(_active_config["ai_difficulty"]))
	gm.set("starting_credits", start_credits)
	gm.set("credits", start_credits)
	gm.set("fog_enabled", use_fog)
	gm.call("set_sim_hz", int(map_data.get("default_sim_hz", 30)))
	gm.call("set_state", GameManagerScript.GameState.ACTIVE)

	units.set_dependencies(reg, gm)
	buildings.set_dependencies(reg)
	resources.set_dependencies(gm)
	production.set_dependencies(reg)
	units.clear()
	buildings.clear()
	projectiles.clear()
	effects.clear()
	selection.cancel_placement()
	if not map_data.has("features"):
		world.build_stage1_map(
			int(map_data.get("map_width", 32)),
			int(map_data.get("map_height", 32))
		)
	else:
		world.load_map_data(map_data)
	pathfinder.setup(world)
	resources.reset(world, start_credits, player_f, enemy_f)
	production.reset()
	command_bus.reset()
	stats.reset(player_f, enemy_f)
	audio.reset_session()
	hud.set_economy(resources, production)
	camera.set_bounds_from_world(world.get_world_iso_bounds())
	fog.setup(world.width, world.height)
	fog.set_world(world)
	fog.set_enabled(use_fog)
	var ai_diff: String = str(gm.get("ai_difficulty"))
	ai.setup(world, units, buildings, resources, production, ai_diff)

	var p_blds: Array = map_data.get("player_buildings", [])
	var e_blds: Array = map_data.get("enemy_buildings", [])
	if p_blds.is_empty() and e_blds.is_empty():
		_spawn_skirmish_force(map_data.get("player_base_origin", [14, world.height - 18]), player_f, true)
		_spawn_skirmish_force(map_data.get("enemy_base_origin", [world.width - 18, 14]), enemy_f, false)
	else:
		for pb in p_blds:
			var pc: Array = pb["cell"]
			var ptype: String = _remap_for_faction(str(pb["type"]), player_f)
			buildings.spawn_building(ptype, Vector2i(int(pc[0]), int(pc[1])), world, player_f)
		for pu in map_data.get("player_units", []):
			var uc: Array = pu["cell"]
			var p_cell: Vector2i = world.find_nearest_walkable(Vector2i(int(uc[0]), int(uc[1])))
			var putype: String = _remap_for_faction(str(pu["type"]), player_f)
			units.spawn_unit(putype, p_cell, player_f)
		for eb in e_blds:
			var ec: Array = eb["cell"]
			var etype: String = _remap_for_faction(str(eb["type"]), enemy_f)
			buildings.spawn_building(etype, Vector2i(int(ec[0]), int(ec[1])), world, enemy_f)
		for eu in map_data.get("enemy_units", []):
			var euc: Array = eu["cell"]
			var e_cell: Vector2i = world.find_nearest_walkable(Vector2i(int(euc[0]), int(euc[1])))
			var eutype: String = _remap_for_faction(str(eu["type"]), enemy_f)
			units.spawn_unit(eutype, e_cell, enemy_f)

	fog.update_vision(units, buildings, player_f, true)
	var focus_hq: Dictionary = buildings.find_hq_building(player_f)
	if not focus_hq.is_empty():
		camera.focus_world_iso(world.grid_to_iso(focus_hq["pos"]))
	else:
		camera.focus_world_iso(world.grid_to_iso(world.camera_focus_cell))
	sim.reset_benchmark()


func _spawn_skirmish_force(origin_arr: Array, faction_id: String, is_player: bool) -> void:
	var ox: int = int(origin_arr[0])
	var oy: int = int(origin_arr[1])
	var is_aegis: bool = faction_id == "aegis_alliance"
	var hq_id: String = "aegis_command_hub" if is_aegis else "iron_outpost_hq"
	buildings.spawn_building(hq_id, Vector2i(ox, oy), world, faction_id)
	if is_aegis:
		buildings.spawn_building("aegis_power_core", Vector2i(ox + 4, oy), world, faction_id)
		buildings.spawn_building("aegis_barracks", Vector2i(ox, oy + 4), world, faction_id)
		buildings.spawn_building("aegis_refinery", Vector2i(ox + 4, oy + 3), world, faction_id)
		buildings.spawn_building("aegis_war_factory", Vector2i(ox - 4, oy + 1), world, faction_id)
		var harv_c: Vector2i = world.find_nearest_walkable(Vector2i(ox + 5, oy + 6))
		units.spawn_unit("aegis_harvester", harv_c, faction_id)
	else:
		buildings.spawn_building("iron_power_plant", Vector2i(ox + 4, oy), world, faction_id)
		buildings.spawn_building("iron_barracks", Vector2i(ox, oy + 4), world, faction_id)
		buildings.spawn_building("iron_refinery", Vector2i(ox + 4, oy + 3), world, faction_id)
		buildings.spawn_building("iron_depot", Vector2i(ox - 4, oy + 1), world, faction_id)
		buildings.spawn_building("iron_bunker_turret", Vector2i(ox + 2, oy + 6), world, faction_id)
		var p_harv_c: Vector2i = world.find_nearest_walkable(Vector2i(ox + 5, oy + 6))
		units.spawn_unit("iron_harvester", p_harv_c, faction_id)
	if is_player and world.width >= 48 and world.height >= 48:
		var derrick_c: Vector2i = Vector2i(int(world.width * 0.5) - 1, int(world.height * 0.5) - 1)
		if world.can_place_building(derrick_c, Vector2i(2, 2)):
			buildings.spawn_building("tech_oil_derrick", derrick_c, world, "neutral")
	var tank_id: String = "aegis_vanguard" if is_aegis else "iron_brawler"
	var inf_id: String = "aegis_striker" if is_aegis else "iron_conscript"
	var u_off: int = -3 if is_player else 5
	for i in range(3):
		var tc: Vector2i = world.find_nearest_walkable(Vector2i(ox + i * 2, oy + u_off))
		units.spawn_unit(tank_id, tc, faction_id)
	for j in range(4):
		var ic: Vector2i = world.find_nearest_walkable(Vector2i(ox + j, oy + u_off - (1 if is_player else -1)))
		units.spawn_unit(inf_id, ic, faction_id)


func _remap_for_faction(type_id: String, faction_id: String) -> String:
	var is_aegis: bool = faction_id == "aegis_alliance"
	var map_to_aegis: Dictionary = {
		"iron_outpost_hq": "aegis_command_hub",
		"iron_power_plant": "aegis_power_core",
		"iron_barracks": "aegis_barracks",
		"iron_refinery": "aegis_refinery",
		"iron_depot": "aegis_war_factory",
		"iron_radar_station": "aegis_radar_dome",
		"iron_tesla_coil": "aegis_arc_spire",
		"iron_bunker_turret": "aegis_defense_turret",
		"iron_harvester": "aegis_harvester",
		"iron_brawler": "aegis_vanguard",
		"iron_conscript": "aegis_striker",
		"iron_rocket_trooper": "aegis_rocket_trooper",
		"iron_artillery": "aegis_artillery",
		"iron_engineer": "aegis_engineer",
	}
	var map_to_pact: Dictionary = {
		"aegis_command_hub": "iron_outpost_hq",
		"aegis_power_core": "iron_power_plant",
		"aegis_barracks": "iron_barracks",
		"aegis_refinery": "iron_refinery",
		"aegis_war_factory": "iron_depot",
		"aegis_defense_turret": "iron_bunker_turret",
		"aegis_radar_dome": "iron_radar_station",
		"aegis_arc_spire": "iron_tesla_coil",
		"aegis_harvester": "iron_harvester",
		"aegis_vanguard": "iron_brawler",
		"aegis_striker": "iron_conscript",
		"aegis_rocket_trooper": "iron_rocket_trooper",
		"aegis_artillery": "iron_artillery",
		"aegis_engineer": "iron_engineer",
	}
	if is_aegis and map_to_aegis.has(type_id):
		return str(map_to_aegis[type_id])
	if not is_aegis and map_to_pact.has(type_id):
		return str(map_to_pact[type_id])
	return type_id


func _spawn_benchmark_wave() -> void:
	var player_f: String = Services.player_faction(self)
	var enemy_f: String = Services.enemy_faction(self)
	var mid_x: int = int(world.width * 0.5)
	var mid_y: int = int(world.height * 0.5)
	var p_tank: String = "aegis_vanguard" if player_f == "aegis_alliance" else "iron_brawler"
	var p_inf: String = "aegis_striker" if player_f == "aegis_alliance" else "iron_conscript"
	var e_tank: String = "aegis_vanguard" if enemy_f == "aegis_alliance" else "iron_brawler"
	var e_inf: String = "aegis_striker" if enemy_f == "aegis_alliance" else "iron_conscript"
	for i in range(5):
		var pcell: Vector2i = world.find_nearest_walkable(Vector2i(mid_x - 5 + i, mid_y + 4))
		units.spawn_unit(p_tank if i < 2 else p_inf, pcell, player_f)
		var ecell: Vector2i = world.find_nearest_walkable(Vector2i(mid_x + 2 + i, mid_y - 4))
		units.spawn_unit(e_tank if i < 2 else e_inf, ecell, enemy_f)


func _on_unit_destroyed(uid: int, pos: Vector2, faction: String, category: String) -> void:
	var other_f: String = Services.enemy_faction(self) if faction == Services.player_faction(self) else Services.player_faction(self)
	if stats != null:
		stats.record_unit_lost(faction, other_f)
	if category == "air" and buildings != null:
		buildings.release_aircraft_from_airbase(uid)
	if audio != null:
		audio.play_sfx(
			"explosion_veh" if (category == "vehicle" or category == "air") else "explosion_inf",
			0.08
		)
	var scale: float = 1.15 if category == "vehicle" else 0.55
	effects.spawn_explosion(pos, scale)
	if category == "vehicle":
		effects.spawn_crater(pos, 0.9)
		if camera != null:
			camera.add_shake(7.0, 0.20)
	elif category == "air":
		if camera != null:
			camera.add_shake(6.0, 0.18)
	else:
		var u: Dictionary = units.get_unit(uid)
		var is_crushed: bool = bool(u.get("crushed", false))
		var ang: float = float(u.get("facing", 0.0))
		var dir_idx: int = int(round(fposmod(ang, TAU) / (TAU / 8.0))) % 8
		var is_aegis: bool = faction == Services.player_faction(self)
		effects.spawn_death_decal(pos, dir_idx, is_aegis, is_crushed)


func _on_air_unit_crashed(
	_uid: int, pos: Vector2, altitude: float, faction: String
) -> void:
	var tint: Color = Color("#60A5FA") if faction == "aegis_alliance" else Color("#F87171")
	effects.spawn_air_crash(pos, altitude, 1.0, tint)


func _on_unit_crushed(
	_crusher_id: int, _victim_id: int, pos: Vector2, _victim_faction: String
) -> void:
	if audio != null:
		audio.play_sfx_at("crush_inf", pos, 0.12)
	effects.spawn_crush_puff(pos)


func _on_building_destroyed(_bid: int, pos: Vector2, faction: String) -> void:
	var other_f: String = Services.enemy_faction(self) if faction == Services.player_faction(self) else Services.player_faction(self)
	if stats != null:
		stats.record_building_lost(faction, other_f)
	if audio != null:
		audio.play_sfx("explosion_bld", 0.12)
		if faction == Services.player_faction(self):
			audio.queue_eva("base_under_attack")
	effects.spawn_explosion(pos, 1.9)
	effects.spawn_crater(pos, 1.65)
	if camera != null:
		camera.add_shake(14.0, 0.36)


func _on_building_captured(_bid: int, _old_f: String, new_f: String, _pos: Vector2) -> void:
	if stats != null:
		stats.record_capture(new_f)
	if audio != null and new_f == Services.player_faction(self):
		audio.queue_eva("building_captured", true)


func _on_unit_trained(faction_id: String, _type_id: String, _unit_id: int) -> void:
	if stats != null:
		stats.record_unit_trained(faction_id)


func _on_bridge_state_changed(cell: Vector2i, _intact: bool) -> void:
	if pathfinder != null:
		pathfinder.invalidate_cell(cell)


func _on_building_placed(faction_id: String, _type_id: String, orig: Vector2i, bid: int) -> void:
	if pathfinder != null:
		var b: Dictionary = buildings.get_building(bid)
		var fp: Vector2i = b.get("footprint", Vector2i(2, 2))
		for dy in range(fp.y):
			for dx in range(fp.x):
				pathfinder.invalidate_cell(Vector2i(orig.x + dx, orig.y + dy))
	if stats != null:
		stats.record_building_built(faction_id)
	if audio != null:
		audio.play_sfx_at("build_deploy", Vector2(orig), 0.16)
		if faction_id == Services.player_faction(self):
			audio.queue_eva("building_placed")


func _on_production_completed(faction_id: String, tab: String, _item_id: String) -> void:
	if audio != null and faction_id == Services.player_faction(self):
		if tab == "building" or tab == "defense":
			audio.queue_eva("building_ready")
		else:
			audio.queue_eva("unit_ready")


func _on_ore_delivered(faction_id: String, amount: int) -> void:
	if stats != null:
		stats.record_credits_earned(faction_id, amount)


func _on_eva_announced(_event_key: String, caption: String) -> void:
	if hud != null:
		hud.show_toast(caption, 2.5)


func _on_toggle_mute() -> void:
	if audio == null:
		return
	var is_muted: bool = audio.toggle_mute()
	audio.save_settings()
	hud.show_toast("Audio Muted" if is_muted else "Audio Active", 1.8)


func _on_quick_save() -> void:
	var gm: Node = Services.game_manager(self)
	var map_id: String = str(_active_config.get("map_id", "frontier_crossing"))
	var ok: bool = SaveManager.save_match("quick", map_id, gm, sim, world, units, buildings, resources, fog, stats)
	hud.show_toast("Game Saved (Quick Slot)" if ok else "Save Failed", 2.4)


func _on_quick_load() -> void:
	var snap: Dictionary = SaveManager.read_snapshot("quick")
	if snap.is_empty():
		hud.show_toast("No Quick Save Found", 2.2)
		return
	var gm: Node = Services.game_manager(self)
	var reg: Node = Services.data_registry(self)
	var map_id: String = str(snap.get("map_id", ""))
	if reg != null and not map_id.is_empty():
		var map_data: Dictionary = reg.call("load_map", map_id)
		if not map_data.is_empty():
			world.load_map_data(map_data)
			pathfinder.setup(world)
			camera.set_bounds_from_world(world.get_world_iso_bounds())
			fog.setup(world.width, world.height)
			fog.set_world(world)
	var ok: bool = SaveManager.apply_snapshot(snap, gm, sim, world, units, buildings, resources, production, fog, stats)
	if ok:
		hud.set_economy(resources, production)
		hud.show_toast("Game Loaded (Tick %d)" % sim.tick_count, 2.4)
	else:
		hud.show_toast("Load Failed", 2.2)

