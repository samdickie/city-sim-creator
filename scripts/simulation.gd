extends RefCounted
## The city's rules: road access, growth, demand, land value, pollution, density,
## prices, taxes and upkeep.
## Knows nothing about drawing, so the visuals can change (2D to 3D)
## without touching any of this.

const Settings = preload("res://scripts/settings.gd")
const Companies = preload("res://scripts/companies.gd")

enum Tile { EMPTY, ROAD, HOMES, SHOPS, INDUSTRY, POWER_PLANT, POWER_LINE, PARK,
	POLICE, FIRE, SCHOOL, HOSPITAL,
	WIND, SOLAR, GAS, NUCLEAR, WATER_PUMP, WATER_TOWER, LANDFILL, RECYCLING,
	GOLF, LIBRARY, MUSEUM, STADIUM, MARINA, TOWN_HALL, BUS_DEPOT, STATION, HARBOUR,
	WOODLAND, OFFICES, POLICE_OFFICE, FIRE_SMALL, CLINIC, AIRPORT,
	BIG_BEN, COLOSSEUM, GREAT_PYRAMID, LIBERTY, TAJ_MAHAL, OPERA_HOUSE, EIFFEL, EMPIRE_STATE,
	INCINERATOR, DATA_CENTRE, GIGAFACTORY, TECH_CAMPUS, LAUNCH_SITE, AI_DATA_CENTRE,
	COLLEGE, UNIVERSITY, RESEARCH_PARK,
	PAINTED_LADIES, COIT_TOWER, FERRY_BUILDING, FINE_ARTS, TRANSAMERICA, SALESFORCE_TOWER,
	CHIP_FACTORY, GOLDEN_GATE, ALCATRAZ,
	CONVENTION_CENTRE, SHOPPING_MALL, ARENA, ARCOLOGY }
# Which entry in Settings.BUILDINGS describes each of the other buildings.
const BUILDING_KEYS := {
	Tile.POWER_PLANT: "coal", Tile.GAS: "gas", Tile.NUCLEAR: "nuclear", Tile.WIND: "wind",
	Tile.SOLAR: "solar", Tile.WATER_PUMP: "water_pump", Tile.WATER_TOWER: "water_tower",
	Tile.LANDFILL: "landfill", Tile.RECYCLING: "recycling", Tile.GOLF: "golf",
	Tile.LIBRARY: "library", Tile.MUSEUM: "museum", Tile.STADIUM: "stadium", Tile.MARINA: "marina",
	Tile.TOWN_HALL: "town_hall", Tile.BUS_DEPOT: "bus_depot", Tile.STATION: "station",
	Tile.HARBOUR: "harbour", Tile.WOODLAND: "woodland", Tile.AIRPORT: "airport",
	Tile.BIG_BEN: "big_ben", Tile.COLOSSEUM: "colosseum", Tile.GREAT_PYRAMID: "great_pyramid", Tile.LIBERTY: "liberty",
	Tile.TAJ_MAHAL: "taj_mahal", Tile.OPERA_HOUSE: "opera_house", Tile.EIFFEL: "eiffel", Tile.EMPIRE_STATE: "empire_state",
	Tile.INCINERATOR: "incinerator", Tile.DATA_CENTRE: "data_centre", Tile.GIGAFACTORY: "gigafactory",
	Tile.TECH_CAMPUS: "tech_campus", Tile.LAUNCH_SITE: "launch_site", Tile.AI_DATA_CENTRE: "ai_data_centre",
	Tile.COLLEGE: "college", Tile.UNIVERSITY: "university", Tile.RESEARCH_PARK: "research_park",
	Tile.PAINTED_LADIES: "painted_ladies", Tile.COIT_TOWER: "coit_tower", Tile.FERRY_BUILDING: "ferry_building",
	Tile.FINE_ARTS: "fine_arts", Tile.TRANSAMERICA: "transamerica", Tile.SALESFORCE_TOWER: "salesforce_tower",
	Tile.CHIP_FACTORY: "chip_factory", Tile.GOLDEN_GATE: "golden_gate", Tile.ALCATRAZ: "alcatraz",
	Tile.CONVENTION_CENTRE: "convention_centre", Tile.SHOPPING_MALL: "shopping_mall", Tile.ARENA: "arena",
	Tile.ARCOLOGY: "arcology",
}
const LAST_TILE := Tile.ARCOLOGY   # (new tiles go on the end, so saved tile numbers never change)
# Company projects (Settings.PROJECTS): the tile each kind is built as.
const PROJECT_TILES := {"data_centre": Tile.DATA_CENTRE, "gigafactory": Tile.GIGAFACTORY, "campus": Tile.TECH_CAMPUS,
	"launch_site": Tile.LAUNCH_SITE, "ai_data_centre": Tile.AI_DATA_CENTRE,
	"chip_factory": Tile.CHIP_FACTORY}
# What residents complain about, by happiness part: [the complaint, how to fix it].
# Kept in one place so the HUD, zone hover text and advisors all say the same thing.
const COMPLAINTS := {
	"taxes": ["taxes too high for the services", "lower the tax rate, or build services near homes"],
	"services": ["not enough police, fire, schools or hospitals", "build services near homes, or fund them more"],
	"rubbish": ["rubbish piling up", "build a landfill, recycling centre or incinerator"],
	"jobs": ["not enough jobs", "zone more shops, offices or industry"],
	"housing": ["homes too dear (housing shortage)", "zone more homes, or zone them denser"],
	"power": ["homes without power", "build another power plant, or link the homes to one"],
	"water": ["homes without water", "build a water pump or tower"],
	"pollution": ["polluted air near homes", "keep homes away from industry and coal, or plant parks or woodland between"],
	"bills": ["electricity bills up: big tech is straining the grid", "build more power, or turn down the next power-hungry project"],
	"cost": ["homes priced out of reach: big tech salaries push prices up", "zone more homes (denser) near the campus, or turn down the next big employer"],
	"fairness": ["firms in the Tech zone pay less tax than everyone else", "raise the Tech zone's tax in the City panel, or keep the zone small"],
	"decisions": ["upset by your recent decisions", "it fades within a year; parks, schools and services near homes win people back"],
}
# The parts businesses weigh too. The rest (jobs, housing, power and water at
# home) only residents feel, so they don't put shops and industry off.
const BUSINESS_PARTS: Array[String] = ["taxes", "services", "leisure", "rubbish"]
enum Service { POLICE, FIRE, SCHOOL, HOSPITAL }   # same order as the service tiles
# The small service buildings, and the service each one gives.
const SMALL_SERVICES := {Tile.POLICE_OFFICE: Service.POLICE, Tile.FIRE_SMALL: Service.FIRE, Tile.CLINIC: Service.HOSPITAL}
enum Growth { NONE, GROWING, WAITING, BLOCKED, FULL, ABANDONED }   # for the growth map

# --- The city ---
var w := 0
var h := 0
var water := PackedByteArray()
var tiles := PackedByteArray()        # Tile enum per map tile
var levels := PackedByteArray()       # zones: 0 = empty plot, then 1 up to the density's maximum
var density := PackedByteArray()      # zones: 0 = low, 1 = medium, 2 = high
var district := PackedByteArray()     # any tile: 0 = normal, 1 = conservation area, 2 = CBD
var road_kind := PackedByteArray()    # road tiles: 0 = road, 1 = avenue, 2 = motorway (Settings.ROAD_NAMES)
var decline := PackedByteArray()      # zones: months in decline (see Settings.ABANDON_MONTHS)
var abandoned := PackedByteArray()    # zones: 1 = the building stands empty (no people, jobs or tax)
var money := 0
var month := 0                        # months since the city was founded
var tax_rate := Settings.DEFAULT_TAX_RATE
var tech_tax_rate := Settings.DEFAULT_TAX_RATE   # what offices and industry in a Tech zone pay
var difficulty := Settings.DEFAULT_DIFFICULTY   # index into Settings.DIFFICULTIES; set when the city starts
var debt := 0                         # what the town owes on loans (one running balance)
var debt_peak := 0                    # the most owed since the balance was last clear (sets the monthly slice)

# --- Worked out from the city ---
var population := 0
var shop_jobs := 0
var industry_jobs := 0
var office_jobs := 0
var road_tiles := 0
var road_upkeep := 0.0                # £ a month for all the roads, by kind
var plants := 0                       # anything that makes power
var park_tiles := 0
var counts := {}                      # tile type -> how many the town has
var power_supply := 0                 # zone levels the plants can power
var water_supply := 0                 # zone levels the pumps and towers can supply
var water_used := 0
var rubbish_made := 0                 # in residents' worth
var rubbish_capacity := 0
var rubbish_use := {}                 # Tile -> how full that kind is (0-1); see _measure_rubbish
const RUBBISH_ORDER: Array[int] = [Tile.RECYCLING, Tile.INCINERATOR, Tile.LANDFILL]
var tourism := 0.0                    # visitors the working landmarks bring, as a share of the population
var leisure_appeal := 0.0             # extra appeal from leisure buildings and landmarks
# How residents feel, 0 (furious) to 1 (delighted): the single summary of taxes,
# services, leisure, rubbish, jobs, housing, power and water. It sets how many
# people want to move in (see appeal()). Worked out again every month and
# whenever taxes change, from the town itself, so it needs no saving.
var happiness := 2.0 / 3.0
# What happiness is made of, in appeal points: part name -> amount (below 0 = a
# complaint). Names: taxes, services, leisure, rubbish, jobs, housing, power, water, pollution, fairness.
var happiness_parts := {}
# What residents said about the mayor's decisions (see Residents' reactions):
# {id, key, month, tile, effect, headline, about, quotes, people}, oldest first.
var reactions: Array[Dictionary] = []
var reaction_count := 0
var new_reactions: Array[int] = []    # made since the game last showed one
var power_used := 0                   # zone levels currently built
# How many more residents / shop jobs / industry jobs the town wants.
# Negative means too many already.
var demand := {Tile.HOMES: 0.0, Tile.SHOPS: 0.0, Tile.INDUSTRY: 0.0, Tile.OFFICES: 0.0}
var _hum := PackedFloat32Array()       # land value homes lose to a data centre's hum, per tile (see _measure_hum)
var visitor_share := 0.0               # visitors' shopping last month, as a share of the population (capped)
var last_income := 0
var last_upkeep := 0
var last_tech_relief := 0             # tax the Tech zone's lower rate gave up last month (below 0: it paid more)
var last_loan := 0                    # loan payment last month (interest and repayment together)
var last_interest := 0                # ...of which interest
var grew := PackedInt32Array()        # plots that grew last month
var shrank := PackedInt32Array()      # plots that shrank last month (and any abandoned)
var abandoned_now := PackedInt32Array() # plots abandoned last month (also in shrank)
var abandoned_count := 0              # abandoned buildings in town
var run_down_count := 0               # built plots in decline long enough to be at risk
var land_value := PackedFloat32Array() # 0 (worst) to 1 (best) for every tile
# How short of space each zone type is: 0 = plenty of low-rise room left,
# 1 = demand well beyond what low-rise plots can take (so plots build upwards).
var shortage := {Tile.HOMES: 0.0, Tile.SHOPS: 0.0, Tile.INDUSTRY: 0.0, Tile.OFFICES: 0.0}
var average_home_price := 0
var _sea_near := PackedFloat32Array() # 1 by the sea, fading to 0 inland
var pollution := PackedFloat32Array() # 0 (clean air) to 1 (heavy) for every tile; worked out with land value
var polluted_share := 0.0             # 0-1: share of residents living in polluted air
var _value_dirty := true
var _wood_effect := PackedFloat32Array() # scratch: woodland's land value or cleaning round each tile (capped)
var funding: Array[float] = [1.0, 1.0, 1.0, 1.0]   # per service: 0 = closed, 1 = 100%
var services := [0, 0, 0, 0]          # how many of each service the town has (big and small together)
var small_services := [0, 0, 0, 0]    # ...of which small ones
var coverage := PackedFloat32Array()  # per service, per tile: 0 (none) to 1 (fully covered)
# Letters from companies (see Letters below). Saved.
var letters: Array[Dictionary] = []   # unanswered: {id, kind, company, from, subject, body, month, ...}
var startups: Array[Dictionary] = []  # every start-up the town backed: {tile, name, grant, founded, status, ended, tax, payout, best}
                                      # (status "going", "bought", "bust" or "closed"; only going ones hold their plot)
var golden_gate: Array[int] = []     # the bridge tiles that are the Golden Gate (none: not built)
var empty_sites: Array[Dictionary] = []  # halls a company left behind: {tiles, company, kind, month, why}
var letter_log: Array[Dictionary] = []  # every letter: {id, kind, company, subject, month, answer, answered, detail}
                                        # (answer "" while waiting, "yes", "no" or "lapsed")
var investor_appetite := Settings.APPETITE_START   # 0-1: how keen companies are on the town
var letter_count := 0                 # letters ever sent (gives each its id)
var deals: Array[Dictionary] = []     # data centres agreed: {id, company, scale, month, tiles, opened, break_left, priority}
var _launch_zone := PackedByteArray()  # 1 = inside a launch site's safety zone: homes can't grow (_index_deals)
var tech_share := -1.0                # share of residents with tech skills (-1: not worked out yet; see Tech workers)
var _group_ok := PackedByteArray()    # university and research park tiles: 1 if their joined-up group has a road
var _campus_rise := 0.0               # how much campus salaries push home prices up (campus_price_rise)
var company_jobs := 0                 # jobs at working data centres (from outside, on top of the town's own)
var _deal_at := {}                      # data centre tile -> index in deals (see _index_deals)
var new_letters: Array[int] = []      # ids of letters that came last month
var news: Array[String] = []          # what happened to the town's companies last month
var burned := PackedInt32Array()      # plots that burned down last month
var service_score := 0.0              # 0-1: how well services cover the town's homes, on average
var _coverage_dirty := true
# Airports: what each airport tile is (AirportRole, + AIRPORT_NS if the runway runs north-south,
# + AIRPORT_END at a runway's two ends and on the taxiway beside the stands), which airport it belongs to, and each airport's
# problem ("" = open). Worked out in recount() by _update_airports().
# (GATE: a stand by the terminal; APRON: open apron; CAR_PARK: surface parking;
# GARAGE: a multi-storey car park; CARGO: a cargo shed; FUEL: the fuel depot's tanks.)
enum AirportRole { NONE, RUNWAY, TAXIWAY, APRON, GRASS, TERMINAL, TOWER, HANGAR, GATE, CAR_PARK, GARAGE, CARGO, FUEL }
const AIRPORT_ROLE_MASK := 15
const AIRPORT_NS := 16
const AIRPORT_END := 32
var airport_role := PackedByteArray()
var _airport_group := PackedInt32Array()
var _airport_problems: Array[String] = []
var _airport_terminals := PackedInt32Array()   # each open airport's terminal tile
var airports_open := 0
var layout_version := 0               # goes up whenever a tile changes type (roads, zones...)

var _road_dist := PackedByteArray()   # tiles to the nearest road (255 = far)
var _roads_dirty := true
var powered := PackedByteArray()      # 1 = this tile has electricity
var _net_id := PackedInt32Array()     # which power network a tile is on (-1 = none)
var _net_spare: Array[int] = []       # spare power on each network
var _power_dirty := true
var watered := PackedByteArray()      # 1 = this tile has water
var reclaimed := PackedByteArray()    # 1 = water filled in by the player (saved as a list of tiles)
# Blocks: one building on a square of tiles. A merged block of four zone plots (2 x 2)
# or a big building (Settings "footprint"). Each tile holds its block's top-left tile
# (the anchor), or -1. Saved as a list of anchors.
var blocks := PackedInt32Array()
var arcology_fill := 0.0              # share of an arcology's homes and jobs taken up (saved)
var merged_now: Array[int] = []       # anchors of blocks that merged last month
var _map_water := PackedByteArray()   # the map's own water, before any reclaiming
var land_version := 0                 # goes up whenever the coast changes (game3d redraws the ground)
var _sea_dirty := false               # _measure_sea() at the next recount
var _wnet_id := PackedInt32Array()    # which water network a tile is on (-1 = none)
var _wnet_spare: Array[int] = []
var _water_dirty := true
var _bus_cover := PackedByteArray()   # 1 = within reach of a working bus depot
var _transit := PackedByteArray()     # 1 = near a working station or bus depot (for skyscrapers)
var _rng := RandomNumberGenerator.new()

# --- Traffic (see "traffic" below): worked out from the town, never saved ---
var traffic := PackedFloat32Array()   # per map tile: car trips a day along it (0 off the roads)
var traffic_trips := 0                # car trips a day in the whole town
var transit_trips := 0                # trips a day made by bus or train instead
var jammed_share := 0.0               # 0-1: share of the town's driving done on jammed roads
var traffic_ms := 0.0                 # how long the last traffic update took (for the dev tools)
var _traffic_dirty := true
var _capacity_scale := 1.0            # (dev tools only: the play test shrinks the roads to show jams change nothing else)
var _graph_version := -1              # layout_version the road graph below was built for
var _road_tile := PackedInt32Array()  # road node -> map tile
var _road_node := PackedInt32Array()  # map tile -> road node (-1 = not a road)
var _road_next := PackedInt32Array()  # 4 per road node: the next road node each way (-1 = none)
var _access := PackedInt32Array()     # map tile -> the road node its trips start and end at (-1 = none)


func setup(width: int, height: int, water_map: PackedByteArray) -> void:
	w = width
	h = height
	water = water_map                    # (shared with game3d and world3d: change it in place)
	_map_water = water_map.duplicate()
	reclaimed.resize(w * h)
	blocks.resize(w * h)
	blocks.fill(-1)
	tiles.resize(w * h)
	levels.resize(w * h)
	density.resize(w * h)
	district.resize(w * h)
	road_kind.resize(w * h)
	decline.resize(w * h)
	abandoned.resize(w * h)
	_transit.resize(w * h)
	powered.resize(w * h)
	_net_id.resize(w * h)
	watered.resize(w * h)
	_wnet_id.resize(w * h)
	_bus_cover.resize(w * h)
	land_value.resize(w * h)
	pollution.resize(w * h)
	coverage.resize(w * h * 4)
	_measure_sea()
	reset()


func reset(level: int = Settings.DEFAULT_DIFFICULTY) -> void:
	# A blank map at this difficulty (see Settings.DIFFICULTIES).
	_height_tier_seen = -1
	blocks.fill(-1)
	arcology_fill = 0.0
	_restore_coast([])
	tiles.fill(Tile.EMPTY)
	levels.fill(0)
	density.fill(1)
	district.fill(0)
	road_kind.fill(0)
	decline.fill(0)
	abandoned.fill(0)
	difficulty = clampi(level, 0, Settings.DIFFICULTIES.size() - 1)
	money = start_money(difficulty)
	debt = 0
	debt_peak = 0
	month = 0
	tax_rate = Settings.DEFAULT_TAX_RATE
	tech_tax_rate = Settings.DEFAULT_TAX_RATE
	last_tech_relief = 0
	tech_share = -1.0
	letters.clear()
	startups.clear()
	letter_log.clear()
	reactions.clear()
	reaction_count = 0
	new_reactions.clear()
	empty_sites.clear()
	golden_gate.clear()
	deals.clear()
	_deal_at.clear()
	company_jobs = 0
	investor_appetite = Settings.APPETITE_START
	letter_count = 0
	new_letters.clear()
	news.clear()
	last_income = 0
	last_upkeep = 0
	last_loan = 0
	last_interest = 0
	grew.clear()
	shrank.clear()
	abandoned_now.clear()
	burned.clear()
	funding = [1.0, 1.0, 1.0, 1.0]
	_roads_dirty = true
	_power_dirty = true
	_value_dirty = true
	_coverage_dirty = true
	_traffic_dirty = true
	layout_version += 1
	shortage = {Tile.HOMES: 0.0, Tile.SHOPS: 0.0, Tile.INDUSTRY: 0.0, Tile.OFFICES: 0.0}
	_rng.randomize()
	recount()


# ------------------------------------------------------------- player actions

func set_tile(i: int, t: int, new_density: int = 1) -> void:
	if tiles[i] == t:
		if is_zone(t) and density[i] != new_density:
			# Re-zoning to another density keeps what's there, trimmed to the new maximum.
			density[i] = new_density
			levels[i] = mini(levels[i], max_level(i))
			_power_dirty = true
			_value_dirty = true
			_coverage_dirty = true
			_traffic_dirty = true
		return
	if blocks[i] >= 0:
		_break_block(blocks[i], i)
	tiles[i] = t
	road_kind[i] = 0                  # (set_road gives a new road its kind)
	levels[i] = 0                     # a new zone starts as an empty plot
	decline[i] = 0
	abandoned[i] = 0
	density[i] = new_density if is_zone(t) else 1
	_roads_dirty = true
	_power_dirty = true
	_water_dirty = true
	_value_dirty = true
	_coverage_dirty = true
	_traffic_dirty = true
	layout_version += 1


# --- Reclaimed land: water the player has filled in (Roads > Reclaim land).
# water[] is the map's water less these tiles; the map's own is kept in _map_water.

func can_reclaim(i: int) -> bool:
	# Open water (not a bridge or Alcatraz) that could be filled in.
	return water[i] == 1 and tiles[i] == Tile.EMPTY


func reclaim(i: int) -> void:
	# Fill in this water tile: it becomes empty land. Call recount() afterwards.
	water[i] = 0
	reclaimed[i] = 1
	_coast_changed()


func is_reclaimed(i: int) -> bool:
	return reclaimed[i] == 1


func reclaimed_tiles() -> int:
	return reclaimed.count(1)


func _restore_coast(filled: Array) -> void:
	# The map's own coast, with these tiles filled in (a new city: none).
	var before := water.duplicate()
	for i in water.size():
		water[i] = _map_water[i]
	reclaimed.fill(0)
	for v in filled:
		var i := int(v)
		if i >= 0 and i < water.size() and water[i] == 1:
			water[i] = 0
			reclaimed[i] = 1
	if water != before:
		_coast_changed()


func _coast_changed() -> void:
	_sea_dirty = true
	land_version += 1
	_roads_dirty = true
	_value_dirty = true
	layout_version += 1


func is_bridge(i: int) -> bool:
	# A road over water.
	return tiles[i] == Tile.ROAD and water[i] == 1


func has_bridge(min_tiles: int = 1) -> bool:
	# Is there a bridge at least this many tiles long? (For the Golden Gate's hint.)
	for i: int in tiles.size():
		if is_bridge(i) and bridge_run(i).size() >= min_tiles:
			return true
	return false


func bridge_run(i: int) -> Array[int]:
	# The straight run of bridge tiles through i (along the bridge), in order.
	var out: Array[int] = []
	if not is_bridge(i):
		return out
	var x := i % w
	var y := i / w
	var step := Vector2i(1, 0)
	if (y > 0 and is_bridge(i - w)) or (y < h - 1 and is_bridge(i + w)):
		step = Vector2i(0, 1)
	var p := Vector2i(x, y)
	while p.x - step.x >= 0 and p.y - step.y >= 0 and is_bridge((p.y - step.y) * w + p.x - step.x):
		p -= step
	while p.x < w and p.y < h and is_bridge(p.y * w + p.x):
		out.append(p.y * w + p.x)
		p += step
	return out


func golden_gate_problem(i: int) -> String:
	# "" if the bridge through this tile can become the Golden Gate.
	var why := can_build_here(Tile.GOLDEN_GATE, i)
	if why != "":
		return why
	if not is_bridge(i):
		return "Point at one of your bridges (build one across the water first) to make it the Golden Gate."
	if bridge_run(i).size() < Settings.GOLDEN_GATE_MIN_TILES:
		return "The Golden Gate needs a longer bridge (at least %d m over the water)." % roundi(Settings.GOLDEN_GATE_MIN_TILES * 50.0)
	return ""


func make_golden_gate(i: int) -> void:
	golden_gate = bridge_run(i)
	layout_version += 1
	_value_dirty = true
	recount()


func set_road(i: int, kind: int) -> void:
	# Lay a road of this kind (Settings.ROAD_NAMES), or change the kind of the one here.
	if tiles[i] == Tile.ROAD and road_kind[i] == kind:
		return
	if tiles[i] != Tile.ROAD:
		set_tile(i, Tile.ROAD)
	road_kind[i] = kind
	_roads_dirty = true
	_value_dirty = true
	_traffic_dirty = true
	layout_version += 1


func tile_state(i: int) -> PackedByteArray:
	# Everything about one tile, so undo can put it back (see restore_tile).
	var bx := 0
	var by := 0
	if blocks[i] >= 0:
		bx = i % w - blocks[i] % w + 1
		by = i / w - blocks[i] / w + 1
	return PackedByteArray([tiles[i], levels[i], density[i], district[i], road_kind[i], decline[i], abandoned[i],
		water[i], reclaimed[i], bx, by])


func restore_tile(i: int, state: PackedByteArray) -> void:
	# Put a tile back as tile_state saw it (undo). Call recount() afterwards.
	tiles[i] = state[0]
	levels[i] = state[1]
	density[i] = state[2]
	district[i] = state[3]
	road_kind[i] = state[4]
	decline[i] = state[5]
	abandoned[i] = state[6]
	blocks[i] = -1
	if state.size() > 10 and state[9] > 0:
		blocks[i] = (i / w - (state[10] - 1)) * w + (i % w - (state[9] - 1))   # (recount checks the block is whole)
	if state.size() > 8 and (water[i] != state[7] or reclaimed[i] != state[8]):
		water[i] = state[7]              # (reclaimed land going back under the water)
		reclaimed[i] = state[8]
		_coast_changed()
	_roads_dirty = true
	_power_dirty = true
	_water_dirty = true
	_value_dirty = true
	_coverage_dirty = true
	_traffic_dirty = true
	layout_version += 1


func road_kind_at(i: int) -> int:
	# 0 road, 1 avenue, 2 motorway; -1 if there's no road here.
	return road_kind[i] if tiles[i] == Tile.ROAD else -1


func is_street(i: int) -> bool:
	# A road plots can open onto: any kind but a motorway.
	return tiles[i] == Tile.ROAD and road_kind[i] != Settings.MOTORWAY


func road_name(i: int) -> String:
	var n: String = Settings.ROAD_NAMES[road_kind[i]]
	if golden_gate.has(i):
		return "Golden Gate Bridge"
	if is_bridge(i):
		return "Bridge" if road_kind[i] == 0 else "%s bridge" % n
	return n


func _no_road_text(i: int) -> String:
	# "needs a road within 2 tiles", and a word about the motorway if that's all there is.
	var text := "needs a road within %d tiles" % Settings.ROAD_REACH
	var r: int = Settings.ROAD_REACH
	var cx := i % w
	var cy := i / w
	for y in range(maxi(cy - r, 0), mini(cy + r, h - 1) + 1):
		for x in range(maxi(cx - r, 0), mini(cx + r, w - 1) + 1):
			if tiles[y * w + x] == Tile.ROAD and road_kind[y * w + x] == Settings.MOTORWAY:
				return text + " (a motorway doesn't count)"
	return text


func set_district(i: int, d: int) -> void:
	# Paint a district; anything above its new height limit is trimmed back.
	if district[i] == d:
		return
	district[i] = d
	if is_zone(tiles[i]):
		levels[i] = mini(levels[i], max_level(i))
	_power_dirty = true
	_value_dirty = true
	_coverage_dirty = true
	layout_version += 1


func district_name(i: int) -> String:
	var n: String = Settings.DISTRICT_NAMES[district[i]]
	if district[i] == Settings.TECH_ZONE:
		n += ": offices and industry pay %d%% tax" % roundi(tech_tax_rate * 100.0)
	return n


# ------------------------------------------------------------------ Tech zone

func tech_taxed(i: int) -> bool:
	# Offices and industry in a Tech zone pay its own tax rate; homes and shops
	# there pay the town's.
	return district[i] == Settings.TECH_ZONE and (tiles[i] == Tile.OFFICES or tiles[i] == Tile.INDUSTRY)


func has_tech_zone() -> bool:
	for i in w * h:
		if district[i] == Settings.TECH_ZONE:
			return true
	return false


func change_tech_tax(step: float) -> void:
	tech_tax_rate = clampf(snappedf(tech_tax_rate + step, 0.01), 0.0, Settings.MAX_TAX_RATE)
	_update_demand()


func tech_pull() -> float:
	# 0-1: how keen outside firms are on the Tech zone, from how far its tax is
	# below the town's (none at the same rate, all of it TECH_PULL_GAP below).
	return clampf((tax_rate - tech_tax_rate) / Settings.TECH_PULL_GAP, 0.0, 1.0)


func tech_zone_jobs() -> int:
	# Jobs in the Tech zone's offices and industry.
	var n := 0
	for i in w * h:
		if levels[i] > 0 and tech_taxed(i):
			n += units(i)
	return n


func tech_incoming() -> Dictionary:
	# The jobs firms from outside want to bring to the Tech zone for its tax
	# break, by zone ({OFFICES: n, INDUSTRY: n}): the share tech_pull() of what
	# its reachable office and industry plots can hold (up to tenement size),
	# at most a quarter of a job per resident (TECH_JOBS_*). These come on top of
	# the jobs the town's own workers want, and bring people in to fill them.
	var out := {Tile.OFFICES: 0.0, Tile.INDUSTRY: 0.0}
	var pull := tech_pull()
	if pull <= 0.0:
		return out
	_update_road_distance()
	var room := 0.0
	for i in w * h:
		if tech_taxed(i) and _connected(i):
			var top: int = mini(stage_at(i, max_level(i)), Settings.FREE_STAGE)
			var n := float(units_at_stage(tiles[i], top))
			out[tiles[i]] = float(out[tiles[i]]) + n
			room += n
	if room <= 0.0:
		return out
	var most := Settings.TECH_JOBS_BASE + population * Settings.TECH_JOBS_PER_PERSON
	var scale := minf(pull, most / room)
	for t: int in out:
		out[t] = float(out[t]) * scale
	return out


func tech_unfairness() -> float:
	# 0-1: how unfair residents find the Tech zone's tax break: how big the break
	# is (as tech_pull) times the share of the town's jobs that get it.
	var all_jobs := jobs()
	if all_jobs <= 0 or tech_tax_rate >= tax_rate:
		return 0.0
	return tech_pull() * clampf(float(tech_zone_jobs()) / all_jobs, 0.0, 1.0)


func tech_word() -> String:
	# How the Tech zone's tax is going down, for the City panel.
	if not has_tech_zone():
		return "paint a Tech zone (Districts, Z) to use it"
	var pull := tech_pull()
	if tech_tax_rate > tax_rate + 0.005:
		return "higher than the town's, so firms stay away"
	if pull <= 0.0:
		return "no tax break, so no pull"
	if pull < 0.5:
		return "drawing a few firms in"
	return "drawing firms in"


func has_road_access(i: int) -> bool:
	# A road within ROAD_REACH tiles, or one tile further where buses run.
	_update_road_distance()
	_update_coverage()
	return _connected(i)


func _connected(i: int) -> bool:
	# (Road distances and bus cover must be up to date.)
	return _road_dist[i] <= Settings.ROAD_REACH \
		or (_road_dist[i] == Settings.ROAD_REACH + 1 and _bus_cover[i] == 1)


func near_road(i: int) -> bool:
	# Plain road access, without buses (what buildings themselves need).
	_update_road_distance()
	return _road_dist[i] <= Settings.ROAD_REACH


func road_reach_map() -> PackedByteArray:
	# Tiles to the nearest road for every map tile (255 = far away).
	_update_road_distance()
	return _road_dist


func zone_status(i: int) -> String:
	# A plain-English reason for what a zone plot is doing.
	var check := _zone_check(i)
	var text: String = check[1]
	if abandoned[i] == 0 and levels[i] > 0 and decline[i] >= Settings.ABANDON_WARN_MONTHS:
		var why := _decline_reason(i, demand_for(tiles[i]))
		if why != "":
			text += "   ·   run down (%s), may be abandoned soon" % why
	return text


func is_abandoned(i: int) -> bool:
	return abandoned[i] == 1


func abandoned_reason(i: int) -> String:
	# Why an abandoned building is still empty, in plain English.
	_update_road_distance()
	_update_coverage()
	var t: int = tiles[i]
	var why := _decline_reason(i, demand_for(t))
	if why != "":
		return why
	if demand_for(t) < units_at_stage(t, stage(i)) * 0.5:
		match t:
			Tile.HOMES:
				return "waiting for more people to want to move in"
			Tile.SHOPS:
				return "waiting for more customers (the town needs more residents)"
			Tile.INDUSTRY:
				return "waiting for more workers (the town needs more residents)"
			Tile.OFFICES:
				return "waiting for more office workers (a bigger town with schools near homes)"
	return "it should be done up soon"


func growth_state(i: int) -> int:
	# For the growth map: GROWING, WAITING (demand, space or land value),
	# BLOCKED (needs a road or power), FULL, ABANDONED, or NONE for anything but zones.
	if not is_zone(tiles[i]):
		return Growth.NONE
	var check := _zone_check(i)
	var state: int = check[0]
	return state


func _zone_check(i: int) -> Array:
	# [Growth state, reason in plain English] for a zone plot.
	var t: int = tiles[i]
	if abandoned[i] == 1:
		return [Growth.ABANDONED, "abandoned, " + abandoned_reason(i)]
	if not has_road_access(i):
		return [Growth.BLOCKED, "won't grow, " + _no_road_text(i)]
	if t == Tile.HOMES and in_launch_zone(i):
		return [Growth.BLOCKED, "can't grow: inside the launch site's safety zone (nobody may live this close to the rockets)"]
	_update_power()
	if powered[i] == 0:
		if _net_id[i] < 0:
			return [Growth.BLOCKED, "no power, link it to a power plant (roads, zones and power lines carry power)"]
		return [Growth.BLOCKED, "no power, the power plant is full, build another"]
	var lv: int = levels[i]
	if lv < max_level(i) and _net_spare[_net_id[i]] <= 0:
		return [Growth.BLOCKED, "waiting, the power plant is full, build another"]
	if lv < max_level(i) and _needs_water(i, stage_at(i, lv + 1)):
		_update_water()
		if _wnet_id[i] < 0:
			return [Growth.BLOCKED, "needs water to grow any bigger: build a water pump or tower (water travels through roads and buildings)"]
		return [Growth.BLOCKED, "needs more water to grow: build another water pump or tower"]
	if lv >= max_level(i):
		if district[i] == 1 and t != Tile.INDUSTRY:
			return [Growth.FULL, "fully built: height capped in the conservation area"]
		if district[i] == 2 and density[i] < 2 and t != Tile.INDUSTRY:
			return [Growth.FULL, "fully built for %s density (zone it high to build skyscrapers in the CBD)" % density_name(i)]
		if t != Tile.INDUSTRY and density[i] < 2:
			return [Growth.FULL, "fully built for %s density (zone it higher to let it grow more)" % density_name(i)]
		return [Growth.FULL, "fully built up"]
	var next_stage: int = stage_at(i, lv + 1)
	if population < height_pop(i, next_stage):
		if district[i] != 2:
			return [Growth.FULL, "fully built up (skyscrapers need a CBD, or a town of %s people)"
				% _thousands(Settings.TALL_OUTSIDE_CBD_POP)]
		return [Growth.FULL, "fully built for a town this size (%s comes at %s people)"
			% [SKYSCRAPER_WORDS[next_stage - 7], _thousands(height_pop(i, next_stage))]]
	if demand_for(t) < step_size(i) * 0.5:
		# Too unhappy (or, for businesses, too put off) to come: say what's wrong.
		var homes: bool = t == Tile.HOMES
		if (appeal() if homes else business_appeal()) < 0.5:
			var who := "people" if homes else "businesses"
			var keys := complaint_keys(1, not homes)
			if keys.is_empty():
				return [Growth.WAITING, "waiting, %s won't move in" % who]
			return [Growth.WAITING, "waiting, %s won't move in: %s (%s)" \
				% [who, complaint_text(keys[0]), complaint_fix(keys[0])]]
		if tech_taxed(i) and tech_pull() <= 0.0:
			return [Growth.WAITING, "waiting: firms from outside only come for a tax break (set the Tech zone's tax below the town's in the City panel)"]
		match t:
			Tile.HOMES:
				return [Growth.WAITING, "waiting, the town needs more jobs first"]
			Tile.SHOPS:
				return [Growth.WAITING, "waiting, the town needs more residents first"]
			Tile.INDUSTRY:
				return [Growth.WAITING, "waiting, the town needs more workers first"]
			Tile.OFFICES:
				return [Growth.WAITING, _office_wait()]
	if next_stage >= 7:
		var sky_why := _skyscraper_problem(i)
		if sky_why != "":
			return [Growth.WAITING, sky_why]
	if _needs_school(i, next_stage):
		return [Growth.WAITING, "waiting for a school nearby (families won't move into bigger homes without one)"]
	if next_stage > Settings.FREE_STAGE:
		_update_land_value()
		var needed: float = tall_value_needed(i, next_stage)
		if land_value[i] < needed:
			return [Growth.WAITING, "land value too low to build taller: needs %d%%, has %d%% (the sea, parks and shops nearby raise it; industry and pollution lower it; a town short of space needs less)"
				% [roundi(needed * 100.0), roundi(land_value[i] * 100.0)]]
		if density[i] < 2 and shortage_for(t) <= 0.0:
			return [Growth.WAITING, "will build taller when the town runs short of space"]
	var missing := _missing_services(i)
	var smoky := t == Tile.HOMES and pollution_at(i) >= Settings.POLLUTED
	if missing != "":
		return [Growth.GROWING, "growing slowly, no %s nearby%s" % [missing,
			", and the air is polluted" if smoky else ""]]
	if smoky:
		return [Growth.GROWING, "growing slowly, the air here is polluted"]
	return [Growth.GROWING, "growing"]


func demand_for(t: int) -> float:
	var d: float = demand[t]
	return d


func shortage_for(t: int) -> float:
	var v: float = shortage[t]
	return v


func housing_shortage() -> float:
	return shortage_for(Tile.HOMES)


func density_name(i: int) -> String:
	var n: String = Settings.DENSITY_NAMES[density[i]]
	return n


# ------------------------------------------------------------- stages and sizes

func max_level(i: int) -> int:
	# The density sets how far a plot can grow; districts raise or cap it.
	if tiles[i] == Tile.INDUSTRY:
		return mini(3, Settings.CONSERVATION_MAX_STAGE) if district[i] == 1 else 3
	var m: int = Settings.DENSITY_MAX_LEVEL[density[i]]
	var start: int = Settings.DENSITY_START[density[i]]
	if district[i] == 2 and density[i] == 2:
		m += Settings.CBD_EXTRA_LEVELS
	elif density[i] == 2 and district[i] != 1 and tiles[i] != Tile.INDUSTRY:
		m += 1                    # a skyscraper outside a CBD, once the town is big (height_pop)
	elif district[i] == 1:
		m = mini(m, Settings.CONSERVATION_MAX_STAGE - start)
	return maxi(m, 1)


func stage_at(i: int, level: int) -> int:
	# What kind of building a plot has at a given level (see settings.gd).
	if level <= 0:
		return 0
	if tiles[i] == Tile.INDUSTRY:
		return level
	var start: int = Settings.DENSITY_START[density[i]]
	return level + start


func stage(i: int) -> int:
	return stage_at(i, levels[i])


func units_at_stage(t: int, s: int) -> int:
	# Residents (homes) or jobs (shops, industry) a plot holds at a stage.
	var n: int = 0
	match t:
		Tile.HOMES:
			n = Settings.HOMES_AT_STAGE[s]
		Tile.SHOPS:
			n = Settings.SHOP_JOBS_AT_STAGE[s]
		Tile.INDUSTRY:
			n = Settings.INDUSTRY_JOBS_AT_STAGE[s]
		Tile.OFFICES:
			n = Settings.OFFICE_JOBS_AT_STAGE[s]
	return n


func units(i: int) -> int:
	# (An abandoned building houses nobody and has no jobs.)
	if abandoned[i] == 1:
		return 0
	if blocks[i] >= 0:
		return roundi(units_at_stage(tiles[i], stage(i)) * Settings.MERGE_BONUS)
	return units_at_stage(tiles[i], stage(i))


func step_size(i: int) -> int:
	# How many more residents/jobs the next level adds (or the last one added).
	var lv: int = levels[i]
	if lv < max_level(i):
		return units_at_stage(tiles[i], stage_at(i, lv + 1)) - units(i)
	return units(i) - units_at_stage(tiles[i], stage_at(i, lv - 1))


func change_tax(step: float) -> void:
	tax_rate = clampf(snappedf(tax_rate + step, 0.01), 0.0, Settings.MAX_TAX_RATE)
	_update_demand()


# ------------------------------------------------------------ monthly update

func tick() -> void:
	month += 1
	_update_road_distance()
	_power_dirty = true
	_value_dirty = true               # land value and pollution are worked out afresh each month
	_traffic_dirty = true             # ...and traffic, when it's next asked for (it changes nothing else)
	recount()
	_update_land_value()
	_grow()
	_merge_blocks()
	_fill_arcology()
	_fires()
	if not grew.is_empty() or not shrank.is_empty() or not merged_now.is_empty():
		# Power is shared out again, which can switch services on or off, and
		# taller shops and industry change the land around them.
		_power_dirty = true
		_coverage_dirty = true
		_value_dirty = true
	recount()
	_collect_taxes()
	_update_tech()
	_update_letters()
	_note_height_milestone()


var _height_tier_seen := -1         # (not saved: a loaded town says nothing until it passes the next one)


func _note_height_milestone() -> void:
	# Once the town passes a height milestone, say so (game3d shows news).
	var tier := height_tier()
	if _height_tier_seen >= 0 and tier > _height_tier_seen:
		var words: Array[String] = [
			"The town has %s people: skyscrapers can now rise in a CBD (high density, valuable land, a station or bus depot nearby)." % _thousands(Settings.HEIGHT_POP[7]),
			"The town has %s people: CBD towers can now rise to 40 storeys, and a few skyscrapers can go up on the best land outside a CBD." % _thousands(Settings.HEIGHT_POP[8]),
			"The town has %s people: supertall towers of 60 storeys and more can now rise in a CBD." % _thousands(Settings.HEIGHT_POP[9])]
		news.push_front(words[mini(tier, words.size()) - 1])
	_height_tier_seen = tier


func _grow() -> void:
	var zones: Array[int] = []
	var startup_tiles := _startup_tiles()
	for i in w * h:
		if is_zone(tiles[i]) and not startup_tiles.has(i):   # (start-ups grow or fold by themselves)
			zones.append(i)
	zones.shuffle()                   # no corner of the map gets first pick
	if tech_pull() > 0.0:
		# Firms drawn by a Tech zone's tax break go there first.
		var first: Array[int] = []
		var rest: Array[int] = []
		for i in zones:
			if tech_taxed(i):
				first.append(i)
			else:
				rest.append(i)
		first.append_array(rest)
		zones = first

	grew.clear()
	shrank.clear()
	abandoned_now.clear()
	_update_road_distance()
	_update_coverage()
	_update_water()
	var wanted: Dictionary = demand.duplicate()

	# Count the months each built plot has been in decline (good months count it back down).
	for i in zones:
		if levels[i] == 0 or abandoned[i] == 1:
			decline[i] = 0
		elif _decline_reason(i, demand_for(tiles[i])) != "":
			decline[i] = mini(decline[i] + 1, 255)
		else:
			decline[i] = maxi(decline[i] - Settings.DECLINE_RECOVERY, 0)

	# How much more the plots that can grow freely (road + power) could still take.
	var room: Dictionary = {Tile.HOMES: 0.0, Tile.SHOPS: 0.0, Tile.INDUSTRY: 0.0, Tile.OFFICES: 0.0}
	for i in zones:
		if not _connected(i) or powered[i] == 0 or abandoned[i] == 1:
			continue
		var t: int = tiles[i]
		var free_top: int = mini(stage_at(i, max_level(i)), Settings.FREE_STAGE)
		var extra: int = units_at_stage(t, free_top) - units(i)
		if extra > 0:
			room[t] = float(room[t]) + extra
	# Short of space when demand is more than that room can take.
	for t: int in [Tile.HOMES, Tile.SHOPS, Tile.INDUSTRY, Tile.OFFICES]:
		var unit: float = float(_capacity_per_level(t))
		var gap: float = float(wanted[t]) - float(room[t])
		shortage[t] = clampf(gap / (unit * 20.0), 0.0, 1.0)

	# Pass 1: building taller, most valuable plots first (developers go where land
	# is worth most). High-density plots rise whenever there's demand and the land
	# is valuable enough; medium-density plots only take the step up to mansion
	# flats when the town is short of space.
	var tall_candidates: Array[int] = []
	for i in zones:
		if levels[i] < max_level(i) and stage_at(i, levels[i] + 1) > Settings.FREE_STAGE \
				and _connected(i) and powered[i] == 1 and abandoned[i] == 0 and not (tiles[i] == Tile.HOMES and in_launch_zone(i)):
			tall_candidates.append(i)
	tall_candidates.sort_custom(func(a: int, b: int) -> bool: return land_value[a] > land_value[b])
	var grown := {}
	for i in tall_candidates:
		var t: int = tiles[i]
		var lv: int = levels[i]
		var step: int = step_size(i)
		var want: float = wanted[t]
		var short: float = shortage[t]
		var spare: int = _net_spare[_net_id[i]] if _net_id[i] >= 0 else 0
		var next: int = stage_at(i, lv + 1)
		var needed: float = tall_value_needed(i, next)
		var allowed: bool = (density[i] == 2 or short > 0.0) and not _needs_school(i, next) \
			and not _needs_water(i, next) and (next < 7 or _skyscraper_problem(i) == "")
		var boost: float = Settings.CBD_TALL_BOOST if district[i] == 2 else 1.0
		if next >= 9:
			boost *= Settings.SUPERTALL_CHANCE
		if allowed and spare > 0 and want >= step * 0.5 and land_value[i] >= needed \
				and _rng.randf() < Settings.TALL_GROWTH_CHANCE * (0.5 + short) * _service_factor(i) * boost:
			levels[i] = lv + 1
			wanted[t] = want - step
			_net_spare[_net_id[i]] -= 1
			grew.append(i)
			grown[i] = true

	# Pass 2: free growth (up to tenements) and decline, in random order.
	for i in zones:
		if grown.has(i):
			continue
		var t: int = tiles[i]
		var lv: int = levels[i]
		if abandoned[i] == 1:
			# Done up again once nothing's wrong and the town wants what it holds.
			var need: int = units_at_stage(t, stage(i))
			var wanting: float = wanted[t]
			if _decline_reason(i, wanting) == "" and wanting >= need * 0.5 \
					and _rng.randf() < Settings.REFURBISH_CHANCE:
				abandoned[i] = 0
				wanted[t] = wanting - need
				_net_spare[_net_id[i]] -= stage(i)
				grew.append(i)
			continue
		if lv > 0 and decline[i] >= Settings.ABANDON_MONTHS and _rng.randf() < Settings.ABANDON_CHANCE \
				and _decline_reason(i, float(wanted[t])) != "":
			# Too long in decline: everyone leaves and the building is boarded up.
			wanted[t] = float(wanted[t]) + units(i)
			abandoned[i] = 1
			decline[i] = 0
			shrank.append(i)
			abandoned_now.append(i)
			continue
		var connected: bool = _connected(i)
		var has_power: bool = powered[i] == 1
		var spare: int = _net_spare[_net_id[i]] if _net_id[i] >= 0 else 0
		var want: float = wanted[t]
		var can_rise: bool = lv < max_level(i)
		var next_stage: int = stage_at(i, lv + 1) if can_rise else 0
		var step: int = step_size(i)
		var down_step: int = units(i) - units_at_stage(t, stage_at(i, lv - 1)) if lv > 0 else 0
		if connected and has_power and spare > 0 and can_rise and next_stage <= Settings.FREE_STAGE \
				and not (t == Tile.HOMES and in_launch_zone(i)) \
				and want >= step * 0.5 and not _needs_school(i, next_stage) and not _needs_water(i, next_stage) \
				and _rng.randf() < Settings.GROWTH_CHANCE * _service_factor(i):
			levels[i] = lv + 1
			wanted[t] = want - step
			_net_spare[_net_id[i]] -= 1
			grew.append(i)
		elif lv > 1 and (not connected or not has_power or want < -down_step * 2.0) \
				and _rng.randf() < Settings.DECLINE_CHANCE * (1.6 - local_service(i)):
			# (Decline stops at the last building: that one is abandoned instead.)
			levels[i] = lv - 1
			wanted[t] = want + down_step
			shrank.append(i)


func _decline_reason(i: int, want: float) -> String:
	# Why a built plot is going downhill, in plain English ("" = it isn't).
	# want = how much more of this zone the town wants. An abandoned building uses
	# no power or water, so for one of those, check there's enough to reopen it.
	# (Road distances and bus cover must be up to date.)
	var t: int = tiles[i]
	if not _connected(i):
		return "no road nearby"
	if t == Tile.HOMES and in_launch_zone(i):
		return "inside the launch site's safety zone"
	_update_water()
	var s: int = stage(i)
	if abandoned[i] == 1:
		if _net_id[i] < 0 or _net_spare[_net_id[i]] < s:
			return "no power"
		if s >= 2 and (_wnet_id[i] < 0 or _wnet_spare[_wnet_id[i]] < s):
			return "no water"
	else:
		if powered[i] == 0:
			return "no power"
		if s >= 2 and watered[i] == 0:
			return "no water"
	if appeal() < Settings.ABANDON_APPEAL:
		# Appeal is happiness now, so name whatever residents mind most.
		var keys := complaint_keys(1)
		if keys.is_empty():
			return "the town is unpopular"
		return "the town is unpopular: %s" % complaint_text(keys[0])
	if want < -_capacity_per_level(t) * Settings.ABANDON_OVERSUPPLY:
		match t:
			Tile.HOMES:
				return "more homes than people want (the town needs more jobs)"
			Tile.SHOPS:
				return "too few customers for all the shops"
			Tile.INDUSTRY:
				return "too few workers for all the industry"
			Tile.OFFICES:
				return "too few office workers for all the offices"
	return ""


func _collect_taxes() -> void:
	# Valuable land pays more: from 0.6x on the worst land to 1.4x on the best.
	_update_land_value()
	var taxable := 0.0
	var taxable_tech := 0.0               # offices and industry in a Tech zone pay its own rate
	for i in w * h:
		if is_zone(tiles[i]) and levels[i] > 0:
			var base := units(i) * (0.6 + 0.8 * land_value[i]) * (Settings.OFFICE_TAX if tiles[i] == Tile.OFFICES else 1.0)
			if tech_taxed(i):
				taxable_tech += base
			else:
				taxable += base
	last_income = roundi((taxable * tax_rate + taxable_tech * tech_tax_rate) * Settings.TAX_BASE) + company_tax()
	# What each start-up still going paid (the Records window adds it up).
	for s: Dictionary in startups:
		var si: int = s["tile"]
		if startup_going(s) and tiles[si] == Tile.OFFICES and levels[si] > 0:
			var paid := units(si) * (0.6 + 0.8 * land_value[si]) * Settings.OFFICE_TAX \
				* (tech_tax_rate if tech_taxed(si) else tax_rate) * Settings.TAX_BASE
			s["tax"] = float(s.get("tax", 0.0)) + paid
	last_tech_relief = roundi(taxable_tech * (tax_rate - tech_tax_rate) * Settings.TAX_BASE)
	# Every running cost is scaled by the difficulty (x1 on Normal).
	last_upkeep = roundi((road_upkeep + park_tiles * Settings.PARK_UPKEEP
		+ service_upkeep() + building_upkeep()) * upkeep_scale())
	money += last_income - last_upkeep
	_pay_loan()


# -------------------------------------------------------------- Tech workers
# Residents with tech skills. Big companies want them (Settings.PROJECTS
# tech_workers). Schools, colleges and a university make them; tech jobs draw
# them in; a happy town keeps them. The share settles towards its target
# slowly (TECH_SETTLE a month), as graduates take years to come through.

func _update_area_groups() -> void:
	# University and research park tiles work as one site: a group of joined-up
	# tiles of the same kind works if a road is beside any of them.
	_group_ok.resize(w * h)
	_group_ok.fill(0)
	if not tiles.has(Tile.UNIVERSITY) and not tiles.has(Tile.RESEARCH_PARK):
		return
	var seen := PackedByteArray()
	seen.resize(w * h)
	for start in w * h:
		var t: int = tiles[start]
		if (t != Tile.UNIVERSITY and t != Tile.RESEARCH_PARK) or seen[start] == 1:
			continue
		var group: Array[int] = [start]
		seen[start] = 1
		var head := 0
		var road := false
		while head < group.size():
			var c := group[head]
			head += 1
			if near_road(c):
				road = true
			var x := c % w
			for n: int in [c - 1 if x > 0 else -1, c + 1 if x < w - 1 else -1, c - w, c + w]:
				if n >= 0 and n < w * h and seen[n] == 0 and tiles[n] == t:
					seen[n] = 1
					group.append(n)
		if road:
			for c in group:
				_group_ok[c] = 1


func _tech_target() -> float:
	# Where the town's share of tech workers is heading.
	var share := schooled_share() * Settings.TECH_SCHOOLS
	var colleges := 0.0
	var uni := 0.0
	for i in w * h:
		var t: int = tiles[i]
		if t == Tile.COLLEGE and building_working(i):
			colleges += float(info(t).get("tech", 0.0))
		elif t == Tile.UNIVERSITY and building_working(i):
			uni += float(info(t).get("tech", 0.0))
	share += minf(colleges, Settings.TECH_COLLEGES_MAX) + minf(uni, Settings.TECH_UNIVERSITY_MAX)
	if population > 0:
		share += float(company_jobs + tech_zone_jobs()) * Settings.TECH_JOB_PULL / population
	share *= 0.6 + 0.4 * happiness
	return clampf(share, 0.0, Settings.TECH_SHARE_MAX)


func _update_tech() -> void:
	var target := _tech_target()
	if tech_share < 0.0:
		tech_share = target
	else:
		tech_share += (target - tech_share) * Settings.TECH_SETTLE


func tech_workers() -> int:
	return roundi(population * maxf(tech_share, 0.0))


func tech_trend() -> String:
	# Rising, falling or steady (for the City panel).
	var target := _tech_target()
	if target > maxf(tech_share, 0.0) + 0.005:
		return "rising"
	if target < tech_share - 0.005:
		return "falling"
	return "steady"


func students() -> int:
	var n := 0
	var each: int = Settings.BUILDINGS["university"].get("students", 0)
	for i in w * h:
		if tiles[i] == Tile.UNIVERSITY and building_working(i):
			n += each
	return n


func research_boost() -> float:
	# How much keener big companies are thanks to research parks: 1 to 1 + RESEARCH_MAX.
	var r := 0.0
	var each: float = Settings.BUILDINGS["research_park"].get("research", 0.0)
	for i in w * h:
		if tiles[i] == Tile.RESEARCH_PARK and building_working(i):
			r += each
	return 1.0 + minf(r, Settings.RESEARCH_MAX)


# ------------------------------------------------------------------- Letters
# Companies write to the mayor (the tech layer). Each month there's a chance of
# a letter, from how keen investors are and what the town offers; letters
# lapse after LETTER_MONTHS. Words come from companies.gd; this decides when
# and what saying yes does.

func _update_letters() -> void:
	new_letters.clear()
	news.clear()
	# Letters nobody answered lapse: the company goes elsewhere.
	var kept: Array[Dictionary] = []
	for letter: Dictionary in letters:
		if month - int(letter.get("month", month)) >= Settings.LETTER_MONTHS:
			_log_answer(int(letter.get("id", -1)), "lapsed")
			if String(letter.get("kind", "")) == "more_power":
				news.append(_refuse_more_power(int(letter.get("deal", -1))))
				_react_to_answer(letter, false)
			elif String(letter.get("kind", "")) == "musk_threat":
				news.append(_musk_kept_tax())
				_react_to_answer(letter, false)
			else:
				news.append(Companies.expired_news(letter))
			_change_appetite(-Settings.APPETITE_NO)
		else:
			kept.append(letter)
	letters = kept
	_update_startups()
	_update_deals()
	_check_musk_tax()
	# A new letter? (Rolled only when someone could write, so towns without a
	# Tech zone play exactly as before.)
	if letters.size() < Settings.MAX_LETTERS:
		var chance := startup_chance()
		if chance > 0.0 and not _has_letter("startup") and _rng.randf() < chance:
			_send_letter(Companies.startup_letter(_rng, _company_names()))
	_tidy_empty_sites()
	if letters.size() < Settings.MAX_LETTERS and not _has_letter("takeover"):
		for site: Dictionary in empty_sites:
			if String(site["kind"]) != "launch_site" and (site["tiles"] as Array).size() >= int(Settings.DC_SCALES[0]["tiles"]) \
					and _rng.randf() < Settings.TAKEOVER_CHANCE * (0.5 + investor_appetite):
				var offer := Companies.takeover_letter(_rng, _deal_companies("data_centre"), String(site["company"]),
					int(site["tiles"][0]))
				if not offer.is_empty():
					_send_letter(offer)
				break
	for kind: String in Settings.PROJECTS:
		if letters.size() >= Settings.MAX_LETTERS or _has_letter(kind) or deal_waiting() >= 0:
			continue
		var odds := project_chance(kind)
		if odds > 0.0 and _rng.randf() < odds:
			var letter := Companies.project_letter(kind, _rng, _deal_companies(kind))
			if not letter.is_empty():
				_send_letter(letter)


func _send_letter(letter: Dictionary) -> int:
	letter_count += 1
	letter["id"] = letter_count
	letter["month"] = month
	letters.append(letter)
	new_letters.append(letter_count)
	_log_letter(letter)
	return letter_count


func _log_letter(letter: Dictionary) -> void:
	# Every letter goes in the Records window's log; when it's full the oldest
	# answered one makes room.
	letter_log.append({"id": int(letter.get("id", 0)), "kind": String(letter.get("kind", "")),
		"company": String(letter.get("company", "")), "subject": String(letter.get("subject", "")),
		"month": int(letter.get("month", month)), "answer": "", "answered": -1, "detail": ""})
	if letter_log.size() > Settings.LETTER_LOG_MAX:
		for k: int in letter_log.size():
			if String(letter_log[k]["answer"]) != "":
				letter_log.remove_at(k)
				break


func _log_answer(id: int, answer: String, detail: String = "") -> void:
	for entry: Dictionary in letter_log:
		if int(entry["id"]) == id:
			entry["answer"] = answer
			entry["answered"] = month
			entry["detail"] = detail
			return


func letter_log_counts() -> Dictionary:
	# How many letters are waiting, said yes to, turned down and left to lapse.
	var out := {"": 0, "yes": 0, "no": 0, "lapsed": 0}
	for entry: Dictionary in letter_log:
		var a: String = entry["answer"]
		out[a] = int(out.get(a, 0)) + 1
	return out


func _has_letter(kind: String) -> bool:
	for letter: Dictionary in letters:
		if String(letter.get("kind", "")) == kind:
			return true
	return false


func _company_names() -> Array:
	var names := []
	for letter: Dictionary in letters:
		names.append(String(letter.get("company", "")))
	for s: Dictionary in startups:
		names.append(String(s.get("name", "")))
	return names


func letter_by_id(id: int) -> Dictionary:
	for letter: Dictionary in letters:
		if int(letter.get("id", -1)) == id:
			return letter
	return {}


func letter_months_left(letter: Dictionary) -> int:
	return maxi(Settings.LETTER_MONTHS - (month - int(letter.get("month", month))), 0)


func _change_appetite(by: float) -> void:
	investor_appetite = clampf(investor_appetite + by, 0.0, 1.0)


func appetite_word() -> String:
	if investor_appetite >= 0.7:
		return "keen"
	if investor_appetite >= 0.4:
		return "warm"
	if investor_appetite >= 0.2:
		return "wary"
	return "cold"


func startup_chance() -> float:
	# The chance a month of a start-up writing: none until the town is big
	# enough and has an empty office plot in a Tech zone to offer; then more
	# with keen investors, a Tech zone tax break and a bigger town.
	if population < Settings.STARTUP_POP or _free_startup_plot() < 0:
		return 0.0
	var size := clampf(float(population) / 2000.0, 0.75, 1.5)
	return Settings.STARTUP_CHANCE * (0.5 + investor_appetite) * (0.6 + 0.4 * tech_pull()) * size \
		* (1.0 + 2.0 * maxf(tech_share, 0.0))


func _free_startup_plot() -> int:
	# The best empty office plot in a Tech zone with a road and power (the most
	# valuable land first), or -1.
	_update_road_distance()
	_update_power()
	var best := -1
	var taken := _startup_tiles()
	for i in w * h:
		if tiles[i] == Tile.OFFICES and district[i] == Settings.TECH_ZONE and levels[i] == 0 \
				and abandoned[i] == 0 and powered[i] == 1 and _connected(i) and not taken.has(i):
			if best < 0 or land_value[i] > land_value[best]:
				best = i
	return best


func _startup_tiles() -> Dictionary:
	# Plots held by start-ups still going.
	var out := {}
	for s: Dictionary in startups:
		if startup_going(s):
			out[int(s["tile"])] = true
	return out


func is_startup(i: int) -> String:
	# The name of the start-up going on this plot ("" if none).
	var s := startup_at(i)
	return String(s.get("name", "")) if not s.is_empty() else ""


func startup_at(i: int) -> Dictionary:
	for s: Dictionary in startups:
		if int(s["tile"]) == i and startup_going(s):
			return s
	return {}


static func startup_going(s: Dictionary) -> bool:
	return String(s.get("status", "going")) == "going"


static func startup_net(s: Dictionary) -> int:
	# What a start-up has made the town so far: its tax and any buy-out, less the grant.
	return roundi(float(s.get("tax", 0.0))) + int(s.get("payout", 0)) - int(s.get("grant", 0))


func startup_jobs(s: Dictionary) -> int:
	return units(int(s["tile"])) if startup_going(s) else 0


func startup_totals() -> Dictionary:
	# Every start-up the town backed, added up (the inbox and the Records window).
	var out := {"backed": startups.size(), "going": 0, "bought": 0, "bust": 0, "closed": 0,
		"grants": 0, "tax": 0, "payouts": 0, "net": 0, "jobs": 0}
	for s: Dictionary in startups:
		var status := String(s.get("status", "going"))
		out[status] = int(out.get(status, 0)) + 1
		out["grants"] = int(out["grants"]) + int(s.get("grant", 0))
		out["tax"] = int(out["tax"]) + roundi(float(s.get("tax", 0.0)))
		out["payouts"] = int(out["payouts"]) + int(s.get("payout", 0))
		out["jobs"] = int(out["jobs"]) + startup_jobs(s)
	out["net"] = int(out["tax"]) + int(out["payouts"]) - int(out["grants"])
	return out


func answer_letter(id: int, yes: bool, choice: int = 0) -> Dictionary:
	# The mayor's answer. Returns {ok, text}: ok false (and nothing changes) if
	# yes can't be done right now, with text saying why.
	var letter := letter_by_id(id)
	if letter.is_empty():
		return {"ok": false, "text": "That letter has gone."}
	var company: String = letter.get("company", "")
	if not yes:
		letters.erase(letter)
		_log_answer(id, "no")
		_change_appetite(-Settings.APPETITE_NO)
		_react_to_answer(letter, false)
		if String(letter.get("kind", "")) == "more_power":
			return {"ok": true, "text": _refuse_more_power(int(letter.get("deal", -1)))}
		if String(letter.get("kind", "")) == "musk_threat":
			return {"ok": true, "text": _musk_kept_tax()}
		return {"ok": true, "text": "You turned down %s." % company}
	match String(letter.get("kind", "")):
		"startup":
			var grant: int = letter.get("grant", 0)
			if money < grant:
				return {"ok": false, "text": "Not enough money to back %s (it asks for %s)." % [company, Companies._pounds(grant)]}
			var plot := _free_startup_plot()
			if plot < 0:
				return {"ok": false, "text": "%s needs an empty office plot with a road and power in your Tech zone." % company}
			money -= grant
			startups.append({"tile": plot, "name": company, "grant": grant, "founded": month, "status": "going",
				"ended": -1, "tax": 0.0, "payout": 0, "best": 1})
			_log_answer(id, "yes", "Backed with %s" % Companies._pounds(grant))
			levels[plot] = 1
			abandoned[plot] = 0
			decline[plot] = 0
			_power_dirty = true
			_value_dirty = true
			layout_version += 1
			letters.erase(letter)
			_change_appetite(Settings.APPETITE_YES)
			recount()
			return {"ok": true, "text": "You backed %s with %s. They've moved into the Tech zone." % [company, Companies._pounds(grant)], "tile": plot}
	var kind: String = letter.get("kind", "")
	if kind == "musk_threat":
		letters.erase(letter)
		var rate: float = letter.get("rate", tech_tax_rate)
		tech_tax_rate = minf(tech_tax_rate, rate)
		_log_answer(id, "yes", "Put the Tech zone tax back to %d%%" % roundi(rate * 100.0))
		_react_to_answer(letter, true)
		_change_appetite(Settings.APPETITE_YES)
		_update_demand()
		return {"ok": true, "text": "The Tech zone tax is back to %d%%. Elon posts a thumbs-up emoji." % roundi(tech_tax_rate * 100.0)}
	if kind == "takeover":
		letters.erase(letter)
		var site := empty_site_at(int(letter.get("site", -1)))
		if site.is_empty():
			_log_answer(id, "yes", "Said yes, but the halls had gone")
			return {"ok": true, "text": "The empty halls have gone, so %s has nothing to take over." % company}
		var k := takeover_scale(site)
		var scale: Dictionary = Settings.DC_SCALES[k]
		var spots: Array = []
		for t in site["tiles"]:
			tiles[int(t)] = Tile.DATA_CENTRE
			spots.append(int(t))
		empty_sites.erase(site)
		deals.append({"id": id, "kind": "data_centre", "company": company, "scale": k, "month": month,
			"tiles": spots, "opened": false, "opens": month, "placed": month, "break_left": 0,
			"priority": bool(scale.get("priority", false)),
			"investment": roundi(int(scale["investment"]) * Settings.TAKEOVER_INVESTMENT)})
		_log_answer(id, "yes", "Let them take over: %s data centre" % String(scale["name"]).to_lower())
		_change_appetite(Settings.APPETITE_YES)
		_index_deals()
		_power_dirty = true
		_value_dirty = true
		layout_version += 1
		recount()
		var hall_tiles: Array[int] = []
		hall_tiles.assign(spots)
		_react_near("takeover", float(Settings.REACTIONS["takeover"]), hall_tiles, "data centre", company)
		return {"ok": true, "text": "%s is moving into the empty halls: a %s data centre, open as soon as it has power." % [
			company, String(scale["name"]).to_lower()]}
	if kind == "more_power":
		var dk := deal_by_id(int(letter.get("deal", -1)))
		letters.erase(letter)
		_log_answer(id, "yes", "Gave it more power")
		_react_to_answer(letter, true)
		if dk < 0:
			return {"ok": true, "text": "OpenAI has gone already."}
		var deal: Dictionary = deals[dk]
		deal["power_x"] = minf(float(deal.get("power_x", 1.0)) + Settings.AI_POWER_STEP, Settings.AI_POWER_MAX)
		deal["tax_x"] = float(deal.get("tax_x", 1.0)) + Settings.AI_TAX_STEP
		deal["power_now"] = deal_power(deal)
		_change_appetite(Settings.APPETITE_YES)
		_power_dirty = true
		recount()
		return {"ok": true, "text": Companies.deal_news("more_power", deal)}
	if Settings.PROJECTS.has(kind):
		var scales: Array = Settings.PROJECTS[kind]["scales"]
		var k := clampi(choice, 0, scales.size() - 1)
		var scale: Dictionary = scales[k]
		var need: int = scale["tiles"]
		var room := tech_open_land()
		var what := project_word(kind)
		if room < need:
			return {"ok": false, "text": "A %s %s needs %d tiles of open land in your Tech zone (you have %d). Paint more Tech zone, or pick a smaller one." % [
				String(scale["name"]).to_lower(), what, need, room]}
		if bool(Settings.PROJECTS[kind].get("near_sea", false)) and not _tech_coast_open():
			return {"ok": false, "text": "A %s has to be on the coast: paint a Tech zone over open land by the sea." % what}
		var deal := {"id": int(letter["id"]), "kind": kind, "company": company, "scale": k, "month": month, "tiles": [],
			"opened": false, "opens": 0, "break_left": int(scale.get("break_years", 0)) * 12,
			"priority": bool(scale.get("priority", false)), "investment": int(scale["investment"]),
			"tax_seen": tech_tax_rate}
		deals.append(deal)
		letters.erase(letter)
		_log_answer(id, "yes", "Agreed: %s %s" % [String(scale["name"]).to_lower(), project_word(kind)])
		_change_appetite(Settings.APPETITE_YES)
		return {"ok": true, "deal": int(letter["id"]),
			"text": "Deal agreed with %s. Now drag out %d tiles in your Tech zone for its %s (within %d months)." % [
				company, need, what, Settings.DC_PLACE_MONTHS]}
	return {"ok": false, "text": "Nothing to do."}


# --- Company projects (deals): data centres, the Gigafactory... (Settings.PROJECTS) ---

func in_launch_zone(i: int) -> bool:
	return _launch_zone.size() == w * h and _launch_zone[i] == 1


func project_tourism() -> float:
	# Tourists come to watch the launches: shop demand, as a share of the population.
	var total := 0.0
	for k: int in deals.size():
		if deal_working(k):
			total += float(deal_scale(deals[k]).get("tourism", 0.0))
	return total


func _tech_coast_open() -> bool:
	# Open land in a Tech zone right by the sea (for a launch site).
	for i in w * h:
		if district[i] == Settings.TECH_ZONE and tiles[i] == Tile.EMPTY and water[i] == 0 and _beside_sea(i):
			return true
	return false


func project_tile(kind: String) -> int:
	var t: int = PROJECT_TILES.get(kind, Tile.DATA_CENTRE)
	return t


func project_word(kind: String) -> String:
	# "data centre", "Gigafactory".
	var p: Dictionary = Settings.PROJECTS.get(kind, Settings.PROJECTS["data_centre"])
	var word: String = p["name"]
	return word


func is_project_tile(t: int) -> bool:
	return PROJECT_TILES.values().has(t)


func deal_kind(deal: Dictionary) -> String:
	var kind: String = deal.get("kind", "data_centre")
	return kind


func _index_deals() -> void:
	# Which deal each project tile belongs to, and how many tiles each has.
	_deal_at.clear()
	for k: int in deals.size():
		var n := 0
		var t_kind := project_tile(deal_kind(deals[k]))
		for t in deals[k]["tiles"]:
			var i := int(t)
			if i >= 0 and i < w * h and tiles[i] == t_kind:
				_deal_at[i] = k
				n += 1
		deals[k]["count"] = n
	# Launch sites' safety zones: no homes may grow there.
	_launch_zone.resize(w * h)
	_launch_zone.fill(0)
	for k: int in deals.size():
		if deal_kind(deals[k]) != "launch_site" or int(deals[k].get("count", 0)) == 0:
			continue
		var r: int = deal_scale(deals[k]).get("zone", 0)
		for t in deals[k]["tiles"]:
			var c := int(t)
			var cx := c % w
			var cy := c / w
			for y in range(maxi(cy - r, 0), mini(cy + r, h - 1) + 1):
				for x in range(maxi(cx - r, 0), mini(cx + r, w - 1) + 1):
					if Vector2(x - cx, y - cy).length() <= r + 0.5:
						_launch_zone[y * w + x] = 1


func deal_scale(deal: Dictionary) -> Dictionary:
	var scales: Array = Settings.PROJECTS[deal_kind(deal)]["scales"]
	var d: Dictionary = scales[clampi(int(deal.get("scale", 0)), 0, scales.size() - 1)]
	return d


func deal_by_id(id: int) -> int:
	# Index in deals, or -1.
	for k: int in deals.size():
		if int(deals[k]["id"]) == id:
			return k
	return -1


func deal_name(k: int) -> String:
	var deal: Dictionary = deals[k]
	return "%s %s (%s)" % [String(deal["company"]), project_word(deal_kind(deal)), String(deal_scale(deal)["name"]).to_lower()]


func _deal_share(i: int, what: String) -> int:
	# A project tile's share of its deal's power or water (none while it's being built).
	if not _deal_at.has(i):
		return 0
	var deal: Dictionary = deals[int(_deal_at[i])]
	if deal_building(int(_deal_at[i])):
		return 0
	var total: float = float(deal_scale(deal)[what])
	if what == "power":
		total *= float(deal.get("power_x", 1.0))     # (OpenAI's grows every year)
	return ceili(total / maxi(int(deal.get("count", 1)), 1))


func deal_building(k: int) -> bool:
	# Placed, but not built yet (see Settings.PROJECTS build_months).
	var deal: Dictionary = deals[k]
	return int(deal.get("count", 0)) > 0 and not bool(deal.get("opened", false)) and month < int(deal.get("opens", 0))


func deal_repairing(k: int) -> bool:
	# A launch site mending itself after a rocket blew up (not the player's doing).
	return int(deals[k].get("repair_until", 0)) > month


func deal_problem(k: int) -> String:
	# "" if this project is running; otherwise why not, in plain words.
	var deal: Dictionary = deals[k]
	var mine: Array[int] = []
	var t_kind := project_tile(deal_kind(deal))
	for t in deal["tiles"]:
		if tiles[int(t)] == t_kind:
			mine.append(int(t))
	if mine.is_empty():
		return "no site yet"
	if deal_building(k):
		return "still being built"
	if int(deal.get("repair_until", 0)) > month:
		return "being repaired after a rocket blew up (%d more months)" % (int(deal["repair_until"]) - month)
	var road := false
	for i in mine:
		if near_road(i):
			road = true
			break
	if not road:
		return "no road within 2 tiles"
	_update_water()
	for i in mine:
		if powered[i] == 0:
			return "not enough power (it needs %d)" % deal_power(deal)
	for i in mine:
		if watered[i] == 0:
			return "not enough water (it needs %d)" % int(deal_scale(deal)["water"])
	if String(deal["company"]) == "Apple":
		_update_land_value()
		for i in mine:
			if pollution[i] >= Settings.APPLE_CLEAN_AIR:
				return "the air round it isn't clean enough for Apple (keep industry away, or plant parks and woodland)"
	return ""


func deal_working(k: int) -> bool:
	return int(deals[k].get("count", 0)) > 0 and deal_problem(k) == ""


func deal_waiting() -> int:
	# The id of a deal agreed but not yet given a site, or -1.
	for deal: Dictionary in deals:
		if int(deal.get("count", 0)) == 0 and not bool(deal.get("opened", false)):
			return int(deal["id"])
	return -1


func deal_months_left(k: int) -> int:
	return maxi(Settings.DC_PLACE_MONTHS - (month - int(deals[k]["month"])), 0)


func place_deal(id: int, spots: Array[int]) -> void:
	# The project's tiles have been laid out: they're this deal's site. Building
	# it takes build_months (the Gigafactory's "six months" is 1-3 years).
	var k := deal_by_id(id)
	if k < 0:
		return
	var list := []
	var t_kind := project_tile(deal_kind(deals[k]))
	for i in spots:
		if tiles[i] == t_kind:
			list.append(i)
	deals[k]["tiles"] = list
	var span: Array = Settings.CAMPUS_BUILD_MONTHS.get(String(deals[k]["company"]), Settings.PROJECTS[deal_kind(deals[k])]["build_months"]) \
		if deal_kind(deals[k]) == "campus" else Settings.PROJECTS[deal_kind(deals[k])]["build_months"]
	deals[k]["opens"] = month + _rng.randi_range(int(span[0]), int(span[1]))
	deals[k]["placed"] = month
	_power_dirty = true
	_value_dirty = true
	recount()


func _deal_companies(kind: String) -> Array:
	# Companies already building (or writing about) this kind of project here.
	var names := []
	for deal: Dictionary in deals:
		if deal_kind(deal) == kind:
			names.append(String(deal["company"]))
	for letter: Dictionary in letters:
		if String(letter.get("kind", "")) == kind:
			names.append(String(letter.get("company", "")))
	return names


func company_tax() -> int:
	# Tax from working data centres past their tax-free years.
	var total := 0
	for k: int in deals.size():
		if int(deals[k].get("break_left", 0)) <= 0 and deal_working(k):
			total += roundi(float(deal_scale(deals[k])["tax"]) * float(deals[k].get("tax_x", 1.0)))
	return total


func campus_jobs() -> int:
	# Jobs at working campuses (well paid: they push house prices up).
	var n := 0
	for k: int in deals.size():
		if deal_kind(deals[k]) == "campus" and deal_working(k):
			n += deal_jobs(deals[k])
	return n


func deal_jobs(deal: Dictionary) -> int:
	# A project's jobs now (Meta's change when it pivots).
	return roundi(float(deal_scale(deal)["jobs"]) * float(deal.get("jobs_x", 1.0)))


func campus_price_rise() -> float:
	# 0 to COST_MAX_RISE: how much campus salaries have pushed home prices up
	# (worked out in recount, as every home's price reads it).
	return _campus_rise


func _measure_campus_rise() -> void:
	var jobs_here := campus_jobs()
	_campus_rise = 0.0 if population <= 0 or jobs_here <= 0 else \
		clampf(float(jobs_here) / population * Settings.CAMPUS_PRICE_EFFECT, 0.0, Settings.COST_MAX_RISE)


func deal_power(deal: Dictionary) -> int:
	# What a project uses now (OpenAI's grows each year it says yes).
	return roundi(float(deal_scale(deal)["power"]) * float(deal.get("power_x", 1.0)))


func company_power() -> int:
	var total := 0
	for k: int in deals.size():
		if int(deals[k].get("count", 0)) > 0 and not deal_building(k):
			total += deal_power(deals[k])
	return total


func bills_feeling() -> float:
	# 0 to BILLS_EFFECT: data centres' share of the town's power, times how
	# stretched the grid is (nothing until it's BILLS_FROM full).
	var dc := company_power()
	if dc <= 0 or power_supply <= 0:
		return 0.0
	var share := clampf(float(dc) / power_supply, 0.0, 1.0)
	var load := float(power_used) / power_supply
	var stretch := clampf((load - Settings.BILLS_FROM) / (1.0 - Settings.BILLS_FROM), 0.0, 1.0)
	return share * stretch * Settings.BILLS_EFFECT


func tech_open_land() -> int:
	# Open land (nothing built, not sea) in Tech zones: room for a data centre.
	var n := 0
	for i in w * h:
		if district[i] == Settings.TECH_ZONE and tiles[i] == Tile.EMPTY and water[i] == 0:
			n += 1
	return n


func project_chance(kind: String) -> float:
	# The chance a month of a letter about this kind of project: from its town
	# size, with open land for its smallest in a Tech zone; likelier with keen
	# investors, spare power, a Tech zone tax break (and a motorway, if it wants one).
	var p: Dictionary = Settings.PROJECTS[kind]
	var small: Dictionary = (p["scales"] as Array)[0]
	if population < int(p["pop"]) or tech_open_land() < int(small["tiles"]):
		return 0.0
	if bool(p.get("near_sea", false)) and not _tech_coast_open():
		return 0.0
	var spare := power_supply - power_used
	var power_ok := 1.0 if spare >= int(small["power"]) else 0.4
	var tax_ok := 1.0 if tech_tax_rate <= tax_rate - 0.03 + 0.001 else 0.6
	var road_ok := 0.5 if bool(p.get("wants_motorway", false)) and not has_motorway() else 1.0
	var school_ok := 0.3 if p.has("wants_schools") and schooled_share() < float(p["wants_schools"]) else 1.0
	var need := int(p.get("tech_workers", 0))
	var tech_ok := 1.0
	if need > 0:
		tech_ok = (1.0 if tech_workers() >= need else 0.25) * research_boost()
	return float(p["chance"]) * (0.5 + investor_appetite) * power_ok * tax_ok * road_ok * school_ok * tech_ok


func has_motorway() -> bool:
	for i in w * h:
		if tiles[i] == Tile.ROAD and road_kind[i] == Settings.MOTORWAY:
			return true
	return false


func _update_deals() -> void:
	# Each month: a deal with no site lapses after DC_PLACE_MONTHS; a data centre
	# that starts running pays its investment; tax-free months count down; one
	# whose site has gone (bulldozed) means the company has left.
	_index_deals()
	var kept: Array[Dictionary] = []
	for k: int in deals.size():
		var deal: Dictionary = deals[k]
		if int(deal.get("count", 0)) == 0:
			if bool(deal.get("opened", false)):
				news.append(Companies.deal_news("left", deal))
				_change_appetite(-Settings.APPETITE_NO * 3.0)
				continue
			if month - int(deal["month"]) >= Settings.DC_PLACE_MONTHS:
				news.append(Companies.deal_news("gave_up", deal))
				_change_appetite(-Settings.APPETITE_NO)
				continue
		elif deal_working(k):
			if not bool(deal.get("opened", false)):
				deal["opened"] = true
				deal["opened_month"] = month
				deal["late"] = month - int(deal.get("placed", deal["month"]))
				money += int(deal.get("investment", 0))
				news.append(Companies.deal_news("open", deal))
			elif int(deal.get("break_left", 0)) > 0:
				deal["break_left"] = int(deal["break_left"]) - 1
			var age := month - int(deal.get("opened_month", month))
			if String(deal["company"]) == "Meta" and deal_kind(deal) == "campus" and String(deal.get("pivot", "")) == "":
				# Meta pivots once, a year to three after opening.
				if int(deal.get("pivot_at", 0)) <= 0:
					deal["pivot_at"] = int(deal.get("opened_month", month)) + _rng.randi_range(
						int(Settings.META_PIVOT_MONTHS[0]), int(Settings.META_PIVOT_MONTHS[1]))
				elif month >= int(deal["pivot_at"]):
					var way: String = "metaverse" if _rng.randf() < 0.5 else "ai"
					var p: Dictionary = Settings.META_PIVOTS[way]
					deal["pivot"] = way
					deal["jobs_x"] = float(p["jobs_x"])
					deal["tax_x"] = float(p["tax_x"])
					deal["power_x"] = float(p["power_x"])
					_power_dirty = true
					news.append(Companies.meta_pivot_news(way))
			if deal_kind(deal) == "ai_data_centre" and age > 0 and age % 12 == 0 \
					and float(deal.get("power_x", 1.0)) < Settings.AI_POWER_MAX - 0.001 and not _has_letter("more_power"):
				# Every year: "we need a bit more power".
				_send_letter(Companies.more_power_letter(int(deal["id"]),
					int(deal.get("refusals", 0)) >= Settings.AI_REFUSALS - 1))
			if deal_kind(deal) == "launch_site" and _rng.randf() < float(deal_scale(deal).get("launches", 0.0)):
				# Lift-off. Now and then the rocket blows up and the site stops for repairs.
				deal["launches"] = int(deal.get("launches", 0)) + 1
				if _rng.randf() < Settings.LAUNCH_FAIL:
					deal["repair_until"] = month + Settings.LAUNCH_REPAIR_MONTHS
					news.append(Companies.deal_news("boom", deal))
				elif int(deal["launches"]) % Settings.LAUNCH_NEWS_EVERY == 0:
					news.append(Companies.deal_news("launch", deal))
		kept.append(deal)
	deals = kept
	_index_deals()


func _refuse_more_power(deal_id: int) -> String:
	# No (or no answer) to OpenAI's yearly "a bit more power": after AI_REFUSALS it leaves.
	var dk := deal_by_id(deal_id)
	if dk < 0:
		return "OpenAI has gone already."
	var deal: Dictionary = deals[dk]
	deal["refusals"] = int(deal.get("refusals", 0)) + 1
	if int(deal["refusals"]) >= Settings.AI_REFUSALS:
		empty_sites.append({"tiles": (deal["tiles"] as Array).duplicate(), "company": String(deal["company"]),
			"kind": deal_kind(deal), "month": month,
			"why": "you said no (or didn't answer) %d times when it asked for more power" % Settings.AI_REFUSALS})
		deals.remove_at(dk)
		_change_appetite(-Settings.APPETITE_NO * 3.0)
		_power_dirty = true
		_index_deals()
		return Companies.deal_news("moved", deal)
	return Companies.deal_news("sulk", deal)


func musk_deals() -> Array[int]:
	# Elon's deals with a site (Tesla's Gigafactory, SpaceX's launch site).
	var out: Array[int] = []
	for k: int in deals.size():
		if Companies.is_musk(deals[k]) and not (deals[k]["tiles"] as Array).is_empty():
			out.append(k)
	return out


func _check_musk_tax() -> void:
	# Elon writes when the Tech zone tax is above what it was when his deal was
	# agreed (one letter for all his companies).
	if _has_letter("musk_threat") or letters.size() >= Settings.MAX_LETTERS:
		return
	var lowest := 1.0
	var names: Array[String] = []
	for k: int in musk_deals():
		var seen: float = deals[k].get("tax_seen", tech_tax_rate)
		if tech_tax_rate > seen + 0.001:
			lowest = minf(lowest, seen)
			if not names.has(String(deals[k]["company"])):
				names.append(String(deals[k]["company"]))
	if not names.is_empty():
		_send_letter(Companies.musk_threat_letter(names, lowest, tech_tax_rate))


func _musk_kept_tax() -> String:
	# No (or no answer) to Elon: he leaves, his buildings stay empty... unless
	# he changes his mind.
	var ks := musk_deals()
	if ks.is_empty():
		return "Elon has nothing left here to move."
	if _rng.randf() < Settings.ELON_BLUFF:
		for k: int in ks:
			deals[k]["tax_seen"] = tech_tax_rate
		return Companies.musk_news("bluff")
	var names: Array[String] = []
	ks.reverse()
	for k: int in ks:
		var deal: Dictionary = deals[k]
		names.append(String(deal["company"]))
		empty_sites.append({"tiles": (deal["tiles"] as Array).duplicate(), "company": String(deal["company"]),
			"kind": deal_kind(deal), "month": month,
			"why": "you raised the Tech zone tax to %d%% and kept it there" % roundi(tech_tax_rate * 100.0)})
		deals.remove_at(k)
	names.reverse()
	_change_appetite(-Settings.APPETITE_NO * 3.0)
	_power_dirty = true
	_value_dirty = true
	_index_deals()
	recount()
	return Companies.musk_news("left", " and ".join(names))


func _tidy_empty_sites() -> void:
	# Bulldozed halls leave the list; a site with none left goes. AI halls with
	# no company and no record (OpenAI left before the record was kept) are
	# added as OpenAI's.
	var listed := {}
	for site: Dictionary in empty_sites:
		for t in site["tiles"]:
			listed[int(t)] = true
	var orphans := []
	for i in w * h:
		if tiles[i] == Tile.AI_DATA_CENTRE and not _deal_at.has(i) and not listed.has(i):
			orphans.append(i)
	if not orphans.is_empty():
		empty_sites.append({"tiles": orphans, "company": "OpenAI", "kind": "ai_data_centre", "month": -1,
			"why": "it asked for more power and didn't get it"})
	var kept: Array[Dictionary] = []
	for site: Dictionary in empty_sites:
		var t_kind := project_tile(String(site["kind"]))
		var still := []
		for t in site["tiles"]:
			if tiles[int(t)] == t_kind and not _deal_at.has(int(t)):
				still.append(int(t))
		if not still.is_empty():
			site["tiles"] = still
			kept.append(site)
	empty_sites = kept


func empty_site_at(i: int) -> Dictionary:
	# The empty halls (left by a company) this tile is part of, or {}.
	if i < 0 or i >= w * h or _deal_at.has(i):
		return {}
	for site: Dictionary in empty_sites:
		if (site["tiles"] as Array).has(i) and tiles[i] == project_tile(String(site["kind"])):
			return site
	return {}


func takeover_scale(site: Dictionary) -> int:
	# The biggest cloud data centre the empty halls hold.
	var n: int = (site["tiles"] as Array).size()
	var k := 0
	for s: int in Settings.DC_SCALES.size():
		if n >= int(Settings.DC_SCALES[s]["tiles"]):
			k = s
	return k


func _update_startups() -> void:
	# Start-ups the town backed: each year one may grow, fold or be bought out.
	# Every one stays on the list (the Records window) with how it ended:
	# bought out (it stays in town as an ordinary office, the town's stake paid
	# out), bust, or closed (its plot was cleared or ran down).
	for s: Dictionary in startups:
		if not startup_going(s):
			continue
		var i: int = s["tile"]
		if tiles[i] != Tile.OFFICES:
			_end_startup(s, "closed")
			news.append(Companies.startup_news("cleared", s))
			continue
		if levels[i] == 0:
			_end_startup(s, "closed")
			news.append(Companies.startup_news("ran_down", s))
			continue
		var age := month - int(s.get("founded", month))
		if age > 0 and age % 12 == 0:
			var roll := _rng.randf()
			if roll < Settings.STARTUP_FOLD:
				levels[i] = 0
				layout_version += 1
				_change_appetite(-Settings.APPETITE_FOLD)
				_end_startup(s, "bust")
				news.append(Companies.startup_news("fold", s))
				shrank.append(i)
				continue
			elif roll < Settings.STARTUP_FOLD + Settings.STARTUP_ACQUIRED:
				var payout: int = int(s.get("grant", 0)) * Settings.STARTUP_PAYOUT
				money += payout
				s["payout"] = payout
				_change_appetite(Settings.APPETITE_YES)
				_end_startup(s, "bought")
				news.append(Companies.startup_news("acquired", s, payout))
				continue
			elif roll < Settings.STARTUP_FOLD + Settings.STARTUP_ACQUIRED + Settings.STARTUP_GROW \
					and levels[i] < max_level(i):
				levels[i] += 1
				layout_version += 1
				news.append(Companies.startup_news("grow", s))
				grew.append(i)
		s["best"] = maxi(int(s.get("best", 1)), levels[i])


func _end_startup(s: Dictionary, status: String) -> void:
	s["status"] = status
	s["ended"] = month
	s["best"] = maxi(int(s.get("best", 1)), levels[int(s["tile"])])


func interest_lines() -> Array[String]:
	# Who's interested in the town and what they're waiting for (the inbox).
	var out: Array[String] = []
	if population < Settings.STARTUP_POP:
		out.append("Start-ups: waiting for a town of %d people" % Settings.STARTUP_POP)
	elif not has_tech_zone():
		out.append("Start-ups: want a Tech zone (Districts, Z) with office plots")
	elif _free_startup_plot() < 0:
		out.append("Start-ups: want an empty office plot with a road and power in your Tech zone")
	else:
		var months := roundi(1.0 / maxf(startup_chance(), 0.01))
		out.append("Start-ups: interested (a letter every %d months or so)" % months)
	for kind: String in Settings.PROJECTS:
		var p: Dictionary = Settings.PROJECTS[kind]
		var small: Dictionary = (p["scales"] as Array)[0]
		var who := Companies.project_who(kind)
		if population < int(p["pop"]):
			out.append("%s: waiting for a town of %s people" % [who, Companies._pounds(int(p["pop"])).trim_prefix("£")])
		elif tech_open_land() < int(small["tiles"]):
			out.append("%s: want at least %d tiles of open land in your Tech zone" % [who, int(small["tiles"])])
		elif bool(p.get("near_sea", false)) and not _tech_coast_open():
			out.append("%s: wants open land on the coast in your Tech zone" % who)
		else:
			var wants: Array[String] = []
			if power_supply - power_used < int(small["power"]):
				wants.append("more spare power (%d at least)" % int(small["power"]))
			if tech_tax_rate > tax_rate - 0.03 + 0.001:
				wants.append("a Tech zone tax at least 3% below the town's")
			if bool(p.get("wants_motorway", false)) and not has_motorway():
				wants.append("a motorway for its lorries")
			if tech_workers() < int(p.get("tech_workers", 0)):
				wants.append("more tech workers (you have %s, they want %s)" % [Companies._pounds(tech_workers()).trim_prefix("£"),
					Companies._pounds(int(p["tech_workers"])).trim_prefix("£")])
			if p.has("wants_schools") and schooled_share() < float(p["wants_schools"]):
				wants.append("schools near more homes (%d%% of residents at least)" % roundi(float(p["wants_schools"]) * 100.0))
			out.append("%s: interested%s" % [who, "" if wants.is_empty() else ", but would like " + " and ".join(wants)])
	for site: Dictionary in empty_sites:
		out.append("Cloud companies: may take over %s's %d empty halls" % [String(site["company"]),
			(site["tiles"] as Array).size()])
	return out


func _load_letters(data: Dictionary) -> void:
	# (Older saves: no letters, start-ups or investors' mood yet.)
	letters.clear()
	for item in data.get("letters", []):
		if typeof(item) == TYPE_DICTIONARY:
			var letter: Dictionary = item
			letter["id"] = int(letter.get("id", 0))
			letter["month"] = int(letter.get("month", 0))
			if letter.has("grant"):
				letter["grant"] = int(letter["grant"])
			if letter.has("deal"):
				letter["deal"] = int(letter["deal"])
			if letter.has("site"):
				letter["site"] = int(letter["site"])
			letters.append(letter)
	startups.clear()
	for item in data.get("startups", []):
		if typeof(item) == TYPE_DICTIONARY:
			var s: Dictionary = item
			var i := int(s.get("tile", -1))
			if i >= 0 and i < w * h:
				startups.append({"tile": i, "name": String(s.get("name", "")), "grant": int(s.get("grant", 0)),
					"founded": int(s.get("founded", 0)), "status": String(s.get("status", "going")),
					"ended": int(s.get("ended", -1)), "tax": float(s.get("tax", 0.0)),
					"payout": int(s.get("payout", 0)), "best": int(s.get("best", 1))})
	# (Older saves: nobody has said anything yet.)
	reactions.clear()
	new_reactions.clear()
	for item in data.get("reactions", []):
		if typeof(item) == TYPE_DICTIONARY:
			var r: Dictionary = item
			var said: Array[String] = []
			for q in r.get("quotes", []):
				said.append(String(q))
			reactions.append({"id": int(r.get("id", 0)), "key": String(r.get("key", "")),
				"month": int(r.get("month", 0)), "tile": int(r.get("tile", -1)),
				"effect": float(r.get("effect", 0.0)), "headline": String(r.get("headline", "")),
				"about": String(r.get("about", "")), "quotes": said, "people": int(r.get("people", 0))})
	reaction_count = int(data.get("reaction_count", reactions.size()))
	# (Older saves: no log; the letters still waiting start it.)
	letter_log.clear()
	for item in data.get("letter_log", []):
		if typeof(item) == TYPE_DICTIONARY:
			var e: Dictionary = item
			letter_log.append({"id": int(e.get("id", 0)), "kind": String(e.get("kind", "")),
				"company": String(e.get("company", "")), "subject": String(e.get("subject", "")),
				"month": int(e.get("month", 0)), "answer": String(e.get("answer", "")),
				"answered": int(e.get("answered", -1)), "detail": String(e.get("detail", ""))})
	if letter_log.is_empty():
		for letter: Dictionary in letters:
			_log_letter(letter)
	deals.clear()
	for item in data.get("deals", []):
		if typeof(item) == TYPE_DICTIONARY:
			var d: Dictionary = item
			var list := []
			for t in d.get("tiles", []):
				list.append(int(t))
			deals.append({"id": int(d.get("id", 0)), "kind": String(d.get("kind", "data_centre")),
				"opens": int(d.get("opens", 0)), "placed": int(d.get("placed", d.get("month", 0))),
				"company": String(d.get("company", "")),
				"scale": int(d.get("scale", 0)), "month": int(d.get("month", 0)), "tiles": list,
				"opened": bool(d.get("opened", false)), "break_left": int(d.get("break_left", 0)),
				"priority": bool(d.get("priority", false)), "investment": int(d.get("investment", 0)),
				"launches": int(d.get("launches", 0)), "repair_until": int(d.get("repair_until", 0)),
				"power_x": float(d.get("power_x", 1.0)), "tax_x": float(d.get("tax_x", 1.0)),
				"refusals": int(d.get("refusals", 0)), "opened_month": int(d.get("opened_month", d.get("opens", 0))),
				"tax_seen": float(d.get("tax_seen", tech_tax_rate)), "jobs_x": float(d.get("jobs_x", 1.0)),
				"pivot": String(d.get("pivot", "")), "pivot_at": int(d.get("pivot_at", 0))})
	_index_deals()
	# (Older saves: no record of who left empty halls; they say so on hover.)
	empty_sites.clear()
	for item in data.get("empty_sites", []):
		if typeof(item) == TYPE_DICTIONARY:
			var e: Dictionary = item
			var list := []
			for t in e.get("tiles", []):
				if int(t) >= 0 and int(t) < w * h:
					list.append(int(t))
			empty_sites.append({"tiles": list, "company": String(e.get("company", "A company")),
				"kind": String(e.get("kind", "ai_data_centre")), "month": int(e.get("month", 0)), "why": String(e.get("why", ""))})
	if tiles.size() == w * h:
		_tidy_empty_sites()
	# (Older saves: no Golden Gate.)
	golden_gate.clear()
	for g in data.get("golden_gate", []):
		if int(g) >= 0 and int(g) < w * h:
			golden_gate.append(int(g))
	investor_appetite = clampf(float(data.get("investor_appetite", Settings.APPETITE_START)), 0.0, 1.0)
	letter_count = int(data.get("letter_count", letters.size()))
	new_letters.clear()
	news.clear()


# ------------------------------------------------------- difficulty and loans

static func level_info(level: int) -> Dictionary:
	var info: Dictionary = Settings.DIFFICULTIES[clampi(level, 0, Settings.DIFFICULTIES.size() - 1)]
	return info


static func start_money(level: int) -> int:
	var amount: int = level_info(level)["money"]
	return amount


func difficulty_name() -> String:
	var n: String = level_info(difficulty)["name"]
	return n


func upkeep_scale() -> float:
	# Multiplies every monthly running cost: 0.8 on Easy, 1 on Normal, 1.25 on Hard.
	var scale: float = level_info(difficulty)["upkeep"]
	return scale


func loan_rate() -> float:
	# Yearly interest on loans, e.g. 0.06 = 6%.
	var rate: float = level_info(difficulty)["loan_rate"]
	return rate


func loan_limit() -> int:
	# The most the town can owe at once.
	var limit: int = level_info(difficulty)["loan_limit"]
	return limit


func last_balance() -> int:
	# Last month's money in minus money out: taxes - upkeep - loan payments.
	return last_income - last_upkeep - last_loan


func loan_interest() -> int:
	# Interest charged next month on what's owed now.
	return roundi(debt * loan_rate() / 12.0)


func loan_repayment() -> int:
	# The slice of the loan paid back next month (on top of the interest).
	if debt <= 0:
		return 0
	var slice := maxi(ceili(debt_peak / float(Settings.LOAN_MONTHS)), Settings.LOAN_MIN_PAYMENT)
	return mini(slice, debt)


func loan_payment() -> int:
	# Next month's loan payment: interest plus repayment.
	return loan_interest() + loan_repayment()


func borrow_problem(amount: int) -> String:
	# "" if the town can borrow this much now; otherwise why not, in a few words.
	if amount <= 0:
		return "nothing to borrow"
	if debt + amount > loan_limit():
		var room := loan_limit() - debt
		if room <= 0:
			return "you already owe the most allowed (%s)" % _pounds(loan_limit())
		return "only %s more can be borrowed" % _pounds(room)
	return ""


func borrow(amount: int) -> bool:
	if borrow_problem(amount) != "":
		return false
	money += amount
	debt += amount
	debt_peak = maxi(debt_peak, debt)
	return true


func repay_problem(amount: int) -> String:
	# "" if the town can pay back this much now (amount < 0: everything owed).
	if debt <= 0:
		return "nothing owed"
	var paying := debt if amount < 0 else mini(amount, debt)
	if money < paying:
		return "not enough money (that takes %s)" % _pounds(paying)
	return ""


func repay(amount: int) -> int:
	# Pay back early, from the town's money (amount < 0: everything owed).
	# Returns how much was paid.
	if repay_problem(amount) != "":
		return 0
	var paying := debt if amount < 0 else mini(amount, debt)
	money -= paying
	debt -= paying
	if debt == 0:
		debt_peak = 0
	return paying


func _pay_loan() -> void:
	# Each month: the interest plus a slice of the loan. It's paid even if the
	# money has run out (the money just goes further below zero).
	last_interest = loan_interest()
	var slice := loan_repayment()
	last_loan = last_interest + slice
	debt -= slice
	money -= last_loan
	if debt <= 0:
		debt = 0
		debt_peak = 0


static func _pounds(amount: int) -> String:
	var digits := str(absi(amount))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	return ("-£" if amount < 0 else "£") + digits + out


# ------------------------------------------------------------- city numbers

func recount() -> void:
	if _sea_dirty:
		_sea_dirty = false
		_measure_sea()
	_index_deals()
	_update_area_groups()
	_check_blocks()
	population = 0
	shop_jobs = 0
	industry_jobs = 0
	office_jobs = 0
	road_tiles = 0
	road_upkeep = 0.0
	plants = 0
	park_tiles = 0
	power_used = 0
	power_supply = 0
	water_supply = 0
	services = [0, 0, 0, 0]
	small_services = [0, 0, 0, 0]
	counts = {}
	# The Golden Gate isn't a tile of its own: it's the bridge it was made from.
	var gg: Array[int] = []
	for g: int in golden_gate:
		if is_bridge(g):
			gg.append(g)
	golden_gate = gg
	if not golden_gate.is_empty():
		counts[Tile.GOLDEN_GATE] = 1
	abandoned_count = 0
	run_down_count = 0
	for i in w * h:
		var t: int = tiles[i]
		if not is_block_part(i) or not is_big(t):     # (a big building counts once)
			counts[t] = int(counts.get(t, 0)) + 1
		if abandoned[i] == 1:
			abandoned_count += 1
		elif decline[i] >= Settings.ABANDON_WARN_MONTHS:
			run_down_count += 1
		power_used += power_use(i)
		if is_service(t):
			services[service_of(t)] += 1
			if service_small(t):
				small_services[service_of(t)] += 1
		if is_building(t):
			var made: int = info(t).get("power", 0)
			if made > 0:
				plants += 1
				power_supply += made
			var supplied: int = info(t).get("water", 0)
			water_supply += supplied
		match t:
			Tile.ROAD:
				road_tiles += 1
				road_upkeep += Settings.ROAD_UPKEEPS[road_kind[i]] * (Settings.BRIDGE_UPKEEP_X if water[i] == 1 else 1)
			Tile.PARK:
				park_tiles += 1
			Tile.HOMES:
				population += units(i)
			Tile.SHOPS:
				shop_jobs += units(i)
			Tile.INDUSTRY:
				industry_jobs += units(i)
			Tile.OFFICES:
				office_jobs += units(i)
	_update_power()
	_update_water()
	_count_big_buildings()
	company_jobs = 0
	for k: int in deals.size():
		if deal_working(k):
			company_jobs += deal_jobs(deals[k])
	_measure_campus_rise()
	var open_before := airports_open
	_update_airports()
	if airports_open != open_before:
		_value_dirty = true           # (an airport opening or closing changes noise and fumes)
	_measure_rubbish()
	_measure_leisure()
	_measure_polluted_homes()
	_update_demand()
	_update_land_value()
	var price_total := 0.0
	var homes := 0
	for i in w * h:
		if tiles[i] == Tile.HOMES and levels[i] > 0:
			price_total += home_price(i) * units(i)
			homes += units(i)
	average_home_price = roundi(price_total / homes) if homes > 0 else 0
	if tech_share < 0.0:
		tech_share = _tech_target()       # (a new or older city: start where the town already is)


func is_zone(t: int) -> bool:
	return t == Tile.HOMES or t == Tile.SHOPS or t == Tile.INDUSTRY or t == Tile.OFFICES


func is_service(t: int) -> bool:
	return service_of(t) >= 0


func service_of(t: int) -> int:
	# Which service (Service.POLICE...) a tile gives, big or small; -1 for anything else.
	if t >= Tile.POLICE and t <= Tile.HOSPITAL:
		return t - Tile.POLICE
	var s: int = SMALL_SERVICES.get(t, -1)
	return s


func service_small(t: int) -> bool:
	return SMALL_SERVICES.has(t)


func service_name(t: int) -> String:
	var names: Array = Settings.SMALL_SERVICE_NAMES if service_small(t) else Settings.SERVICE_NAMES
	var n: String = names[service_of(t)]
	return n


func power_use(i: int) -> int:
	# Zones use one unit per stage; services and other buildings a fixed amount.
	var t: int = tiles[i]
	if is_zone(t):
		return 0 if abandoned[i] == 1 else stage(i)
	if is_service(t):
		return Settings.SMALL_SERVICE_POWER if service_small(t) else Settings.SERVICE_POWER
	if is_project_tile(t):
		return _deal_share(i, "power")
	if is_building(t):
		var use: int = info(t).get("uses_power", 0)
		return use
	return 0


# ------------------------------------------------------------- other buildings

func is_building(t: int) -> bool:
	# Power plants, utilities, leisure and transport (everything in Settings.BUILDINGS).
	return BUILDING_KEYS.has(t)


func info(t: int) -> Dictionary:
	# This building's entry in Settings.BUILDINGS ({} for anything else).
	if not BUILDING_KEYS.has(t):
		return {}
	var d: Dictionary = Settings.BUILDINGS[BUILDING_KEYS[t]]
	return d


func building_name(t: int) -> String:
	var n: String = info(t).get("name", "")
	return n


func count_of(t: int) -> int:
	var n: int = counts.get(t, 0)
	return n


func makes_power(t: int) -> bool:
	return int(info(t).get("power", 0)) > 0


func needs_nothing(t: int) -> bool:
	# Woodland: no road, power or water, and never "not working".
	return bool(info(t).get("no_road", false))


func can_build_here(t: int, i: int) -> String:
	# "" if this building may go on this tile; otherwise why not.
	var d := info(t)
	var unlock: int = d.get("unlock", 0)
	if population < unlock:
		return "%s needs a town of %d people (you have %d)." % [d["name"], unlock, population]
	if bool(d.get("landmark", false)) and count_of(t) > 0:
		return "You can only build one %s." % d["name"]
	if bool(d.get("only_one", false)) and count_of(t) > 0:
		return "The town already has a %s." % String(d["name"]).to_lower()
	if bool(d.get("on_water", false)):
		if water[i] == 0:
			return "%s goes out on the water, on its own rock." % d["name"]
		if _within_land(i, Settings.ALCATRAZ_OFFSHORE):
			return "%s needs to be further out in the Bay (at least %d m from the shore)." % [d["name"], Settings.ALCATRAZ_OFFSHORE * 50]
	if bool(d.get("near_sea", false)) and not _beside_sea(i):
		return "A %s has to be built right by the sea." % String(d["name"]).to_lower()
	if d.has("near"):
		var key: String = d["near"]
		var near_t := -1
		for bt: int in BUILDING_KEYS:
			if String(BUILDING_KEYS[bt]) == key:
				near_t = bt
		if not _within(i, near_t, Settings.NEAR_TILES):
			return "A %s has to be next to a %s (within %d tiles)." % [String(d["name"]).to_lower(),
				String(Settings.BUILDINGS[key]["name"]).to_lower(), Settings.NEAR_TILES]
	return ""


func _within_land(i: int, r: int) -> bool:
	# Any land within r tiles.
	var cx := i % w
	var cy := i / w
	for y in range(maxi(cy - r, 0), mini(cy + r, h - 1) + 1):
		for x in range(maxi(cx - r, 0), mini(cx + r, w - 1) + 1):
			if water[y * w + x] == 0:
				return true
	return false


func _within(i: int, t: int, r: int) -> bool:
	# A tile of kind t within r tiles of i.
	var cx := i % w
	var cy := i / w
	for y in range(maxi(cy - r, 0), mini(cy + r, h - 1) + 1):
		for x in range(maxi(cx - r, 0), mini(cx + r, w - 1) + 1):
			if tiles[y * w + x] == t:
				return true
	return false


func _beside_sea(i: int) -> bool:
	var x := i % w
	var y := i / w
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nx := x + d.x
		var ny := y + d.y
		if nx >= 0 and ny >= 0 and nx < w and ny < h and water[ny * w + nx] == 1:
			return true
	return false


func building_working(i: int) -> bool:
	# Power plants and woodland just work. Everything else needs a road, and power if it uses any.
	var t: int = tiles[i]
	if makes_power(t) or needs_nothing(t):
		return true
	if t == Tile.AIRPORT:
		return airport_problem(i) == ""
	if t == Tile.UNIVERSITY or t == Tile.RESEARCH_PARK:
		_update_power()
		return _group_ok.size() == w * h and _group_ok[i] == 1 and powered[i] == 1
	if is_project_tile(t):
		return _deal_at.has(i) and deal_working(int(_deal_at[i]))
	if is_big(t):
		return _block_working(i)
	if not near_road(i):
		return false
	if int(info(t).get("uses_power", 0)) > 0:
		_update_power()
		return powered[i] == 1
	return true


func building_status(i: int) -> String:
	var t: int = tiles[i]
	if makes_power(t):
		return "making %d units of power" % int(info(t)["power"])
	if needs_nothing(t):
		return "open to visitors, who come by ferry" if t == Tile.ALCATRAZ else "growing"
	if t == Tile.AIRPORT:
		var why := airport_problem(i)
		return "open, flights coming and going" if why == "" else "not open, " + why
	if t == Tile.UNIVERSITY or t == Tile.RESEARCH_PARK:
		if _group_ok.size() != w * h or _group_ok[i] == 0:
			return "not working, no road beside any of its tiles"
		_update_power()
		if powered[i] == 0:
			return "not working, no power"
		return "teaching" if t == Tile.UNIVERSITY else "busy with research"
	if is_project_tile(t):
		if not _deal_at.has(i):
			var site := empty_site_at(i)
			if site.is_empty():
				return "empty: no company runs it (bulldoze it to use the land)"
			return "empty: %s left%s, because %s. A cloud company may take it over, or bulldoze it" % [
				String(site["company"]), "" if int(site["month"]) < 0 else " in " + month_text(int(site["month"])),
				String(site["why"])]
		var k: int = _deal_at[i]
		if deal_building(k):
			if Companies.is_musk(deals[k]):
				return "being built: Elon says six more months"   # (it always is)
			var left := int(deals[k]["opens"]) - month
			return "being built, opens in %d %s%s" % [left, "month" if left == 1 else "months",
				" (exactly, says Google)" if String(deals[k]["company"]) == "Google" else ""]
		var problem := deal_problem(k)
		if t == Tile.LAUNCH_SITE and problem == "":
			return "ready for launch (%d so far)" % int(deals[k].get("launches", 0))
		var busy := "running, servers humming" if t == Tile.DATA_CENTRE else (
			"open, busy with well-paid staff" if t == Tile.TECH_CAMPUS else "running day and night")
		return busy if problem == "" else "not running, " + problem
	if is_big(t):
		if _block_working(i):
			return "open, busy" if t != Tile.ARCOLOGY else "open, %d%% full" % roundi(arcology_fill * 100.0)
		return "not working, needs a road beside it and power"
	if not near_road(i):
		return "not working, " + _no_road_text(i)
	if int(info(t).get("uses_power", 0)) > 0:
		_update_power()
		if powered[i] == 0:
			return "not working, no power"
	return "working"


func building_upkeep() -> int:
	var total := 0
	for t: int in BUILDING_KEYS:
		var each: int = info(t).get("upkeep", 0)
		total += each * count_of(t)
	return total


func _measure_rubbish() -> void:
	# Rubbish made by residents and jobs, against what working landfills,
	# recycling centres and incinerators can take. The rubbish goes to the
	# recycling first, then the incinerators, and the landfill takes the rest,
	# so rubbish_use says how full each kind is (for its hover text).
	rubbish_made = roundi(population + jobs() * Settings.RUBBISH_PER_JOB)
	rubbish_capacity = 0
	var caps := {}
	for t: int in RUBBISH_ORDER:
		caps[t] = 0
	for i in w * h:
		var t: int = tiles[i]
		if caps.has(t) and building_working(i):
			var cap: int = info(t).get("rubbish", 0)
			caps[t] = int(caps[t]) + cap
			rubbish_capacity += cap
	var left := rubbish_made
	rubbish_use = {}
	for t: int in RUBBISH_ORDER:
		var cap: int = caps[t]
		var taken := mini(left, cap)
		left -= taken
		rubbish_use[t] = float(taken) / cap if cap > 0 else 0.0


func rubbish_use_of(t: int) -> float:
	# How full the working landfills (or recycling centres, or incinerators) are: 0 to 1.
	var used: float = rubbish_use.get(t, 0.0)
	return used


func rubbish_shortfall() -> float:
	# 0 = all collected, 1 = none of it.
	if population < Settings.RUBBISH_START_POP or rubbish_made <= 0:
		return 0.0
	return clampf(float(rubbish_made - rubbish_capacity) / rubbish_made, 0.0, 1.0)


func rubbish_word() -> String:
	var r := rubbish_shortfall()
	if population < Settings.RUBBISH_START_POP:
		return "not a problem yet"
	if r <= 0.0:
		return "all collected"
	if r < 0.3:
		return "some piling up"
	return "piling up"


func _measure_leisure() -> void:
	# Leisure buildings and landmarks that are working add appeal (up to a limit).
	var total := 0.0
	var tourists := 0.0
	for i in w * h:
		var t: int = tiles[i]
		if is_building(t) and not is_block_part(i):
			var a: float = info(t).get("appeal", 0.0)
			if a > 0.0 and building_working(i):
				total += a
				if is_big(t):
					tourists += float(info(t).get("visitors", 0.0))
				if is_landmark(t):
					var v: float = info(t).get("visitors", 0.0)
					if t == Tile.ALCATRAZ and count_of(Tile.FERRY_BUILDING) > 0:
						v *= 1.5                        # (the ferry goes from the Ferry Building)
					tourists += v
	if not golden_gate.is_empty():
		var gg: Dictionary = info(Tile.GOLDEN_GATE)
		total += float(gg["appeal"])
		tourists += float(gg["visitors"])
	leisure_appeal = minf(total, Settings.LEISURE_APPEAL_MAX)
	tourism = minf(tourists, Settings.TOURISM_MAX)


func is_landmark(t: int) -> bool:
	return bool(info(t).get("landmark", false))


# ------------------------------------------------------------- airport

func airport_problem(i: int) -> String:
	# Why the airport this tile belongs to isn't open ("" = it is).
	if i >= _airport_group.size() or _airport_group[i] < 0 or _airport_group[i] >= _airport_problems.size():
		return "not laid out yet"
	return _airport_problems[_airport_group[i]]


func airport_role_at(i: int) -> int:
	# AirportRole of a tile (0 for anything that isn't airport), without the direction bits.
	return airport_role[i] & AIRPORT_ROLE_MASK if i < airport_role.size() else 0


func _update_airports() -> void:
	# Group the airport tiles, lay each group out (runway, taxiway, apron,
	# terminal, tower, hangars, grass) and say whether it can open. (It makes its
	# own power: all it needs is the runway, the room and a road.)
	airport_role.resize(w * h)
	airport_role.fill(0)
	_airport_group.resize(w * h)
	_airport_group.fill(-1)
	_airport_problems.clear()
	_airport_terminals.clear()
	airports_open = 0
	if not tiles.has(Tile.AIRPORT):
		return
	_update_road_distance()
	for start in w * h:
		if tiles[start] != Tile.AIRPORT or _airport_group[start] >= 0:
			continue
		var g := _airport_problems.size()
		var members: Array[int] = [start]
		_airport_group[start] = g
		var head := 0
		while head < members.size():
			var i := members[head]
			head += 1
			var x := i % w
			for n: int in [i - 1 if x > 0 else -1, i + 1 if x < w - 1 else -1, i - w, i + w]:
				if n >= 0 and n < w * h and tiles[n] == Tile.AIRPORT and _airport_group[n] < 0:
					_airport_group[n] = g
					members.append(n)
		_airport_problems.append(_lay_out_airport(g, members))
		if _airport_problems[g] == "":
			airports_open += 1


func _lay_out_airport(g: int, members: Array[int]) -> String:
	# The longest straight run of tiles is the runway. Of several as long, the one
	# AIRPORT_APRON_ROWS back from the landside (the tile nearest a road), so
	# there's room for the stands between the terminal and the runway.
	var landside: int = members[0]
	for i in members:
		if _road_dist[i] < _road_dist[landside]:
			landside = i
	var best_len := 0
	var best_start := -1
	var best_off := 0
	var vertical := false
	var ideal: int = Settings.AIRPORT_APRON_ROWS
	for i in members:
		var x := i % w
		if x == 0 or _airport_group[i - 1] != g:
			var n := 0
			while x + n < w and _airport_group[i + n] == g:
				n += 1
			var off := absi(absi(i / w - landside / w) - ideal)
			if n > best_len or (n == best_len and off < best_off):
				best_len = n
				best_start = i
				best_off = off
				vertical = false
		if i < w or _airport_group[i - w] != g:
			var n := 0
			while i + n * w < w * h and _airport_group[i + n * w] == g:
				n += 1
			var off := absi(absi(i % w - landside % w) - ideal)
			if n > best_len or (n == best_len and off < best_off):
				best_len = n
				best_start = i
				best_off = off
				vertical = true
	var step := w if vertical else 1
	var side := 1 if vertical else w          # one tile across the runway
	var turn := AIRPORT_NS if vertical else 0
	for i in members:
		airport_role[i] = AirportRole.GRASS + turn
	for k in best_len:
		var end := AIRPORT_END if (k == 0 or k == best_len - 1) else 0
		airport_role[best_start + k * step] = AirportRole.RUNWAY + turn + end
	# The terminal: the tile off the runway nearest a road (then nearest the middle of the runway).
	var mid := Vector2((best_start % w), (best_start / w)) + Vector2(step % w, step / w) * (best_len - 1) * 0.5
	var terminal := -1
	var terminal_score := INF
	for i in members:
		if airport_role[i] & AIRPORT_ROLE_MASK == AirportRole.RUNWAY:
			continue
		var score: float = _road_dist[i] * 1000.0 + Vector2(i % w, i / w).distance_to(mid)
		if score < terminal_score:
			terminal_score = score
			terminal = i
	if terminal >= 0:
		# How far the terminal is from the runway, along it (u) and across it (v).
		var tu: int = (terminal / w - best_start / w) if vertical else (terminal % w - best_start % w)
		var tv: int = (terminal % w - best_start % w) if vertical else (terminal / w - best_start / w)
		var toward := 1 if tv > 0 else -1
		_lay_out_terminal_side(g, best_start, best_len, step, toward * side, tu, turn, vertical)
		var has_terminal := false
		for i in members:
			if airport_role[i] & AIRPORT_ROLE_MASK == AirportRole.TERMINAL:
				has_terminal = true
				break
		if not has_terminal:
			airport_role[terminal] = AirportRole.TERMINAL + turn     # (no room for the full layout)
	# Can it open?
	if best_len < Settings.AIRPORT_MIN_RUNWAY:
		return "the runway needs a straight run of %d m (the longest here is %d m)" % [
			Settings.AIRPORT_MIN_RUNWAY * 50, best_len * 50]
	if members.size() < Settings.AIRPORT_MIN_TILES or terminal < 0:
		return "it needs more room beside the runway for the terminal (%d tiles in all; it has %d)" % [
			Settings.AIRPORT_MIN_TILES, members.size()]
	if _road_dist[terminal] > Settings.ROAD_REACH:
		return "it needs a road within %d tiles of one side, for the terminal" % Settings.ROAD_REACH
	if airports_open == 0:
		_airport_terminals.append(terminal)
	return ""


func _lay_out_terminal_side(g: int, start: int, length: int, step: int, out: int, centre_u: int,
		turn: int, vertical: bool) -> void:
	# Everything on the terminal's side of the runway, column by column along it (u)
	# and row by row away from it (v: 1 is the taxiway). In the middle, a long
	# terminal with its gates in front and the car parks behind (multi-storey
	# first); the tower, hangars and cargo sheds out to the runway's ends
	# (_airport_end_kind). Looks only: nothing else reads these.
	var depth: Array[int] = []        # airport tiles in a line out from each runway tile
	for u in length:
		var r := start + u * step
		var n := 0
		while _airport_inside(r + (n + 1) * out, g, r, vertical):
			n += 1
		depth.append(n)
	var span: int = clampi(length / 2, mini(Settings.AIRPORT_TERMINAL_MIN, length), Settings.AIRPORT_TERMINAL_MAX)
	var lo: int = mini(3, length - span)                 # room for hangars at the low end
	var hi: int = maxi(lo, length - span - 1)            # and the tower at the high end
	var s0: int = clampi(centre_u - span / 2, lo, hi)
	var s1: int = s0 + span - 1
	var rows := 99
	for u in range(s0, s1 + 1):
		rows = mini(rows, depth[u])
	# Rows: 1 taxiway; then stands (two rows where there's room: an apron lane and the
	# gates); the terminal; a multi-storey car park; surface car parks.
	var aprons: int = 2 if rows >= 5 else (1 if rows >= 3 else 0)
	var term_row: int = 2 + aprons if rows >= 2 else 99
	for u in length:
		var r := start + u * step
		var at_end: bool = u < s0 or u > s1
		var stands := false
		for v in range(1, depth[u] + 1):
			var role: int = AirportRole.GRASS
			if v == 1:
				role = AirportRole.TAXIWAY
			elif not at_end:
				if v < term_row - 1:
					role = AirportRole.APRON
				elif v == term_row - 1:
					role = AirportRole.GATE
				elif v == term_row:
					role = AirportRole.TERMINAL
				elif v == term_row + 1:
					# Multi-storey car parks in pairs, a surface car park between.
					role = AirportRole.CAR_PARK if (u - s0) % 3 == 2 else AirportRole.GARAGE
				elif v <= term_row + Settings.AIRPORT_CAR_PARK_ROWS:
					role = AirportRole.CAR_PARK
			else:
				var kind := _airport_end_kind(u, s0, s1, length)
				if kind != AirportRole.GRASS and depth[u] >= 3:
					if v == 2:
						role = AirportRole.APRON
					elif v == 3:
						role = kind
					elif v == 4:
						role = AirportRole.CAR_PARK       # staff parking and the lorries' yards
					elif v <= term_row + Settings.AIRPORT_CAR_PARK_ROWS:
						# Further back, more sheds; the fuel depot by the runway's ends.
						var far_end: bool = u == 1 or u == length - 2
						role = AirportRole.FUEL if far_end and v == 5 else (AirportRole.CARGO if v % 2 == 1 else AirportRole.CAR_PARK)
			if v == 2 and role != AirportRole.GRASS:
				stands = true
			airport_role[r + v * out] = role + turn
		if stands and depth[u] >= 1:
			airport_role[r + out] = AirportRole.TAXIWAY + turn + AIRPORT_END    # concrete beside the stands


func _airport_end_kind(u: int, s0: int, s1: int, length: int) -> int:
	# What stands beside the runway away from the terminal (columns s0..s1): the
	# tower next to it at the high end, then hangars and cargo sheds in turn
	# (two hangars, three sheds) to the runway's ends, which are left as grass.
	if u == s1 + 1:
		return AirportRole.TOWER
	if u == 0 or u == length - 1:
		return AirportRole.GRASS
	var k: int = (s0 - 1 - u) if u < s0 else (u - s1 - 2)
	return [AirportRole.HANGAR, AirportRole.HANGAR, AirportRole.CARGO, AirportRole.CARGO, AirportRole.CARGO][k % 5]


# ------------------------------------------------------------- blocks
# One building on a square of tiles: four zone plots merged (2 x 2), or a big
# building (convention centre, mall, arena, arcology) placed on its footprint.

var _pending_blocks: Array = []


func is_big(t: int) -> bool:
	# A building that takes a square of tiles (Settings "footprint").
	return is_building(t) and int(info(t).get("footprint", 1)) > 1


func footprint(t: int) -> int:
	if is_zone(t):
		return 2
	return int(info(t).get("footprint", 1)) if is_building(t) else 1


func is_block_part(i: int) -> bool:
	# Part of a block but not its anchor (effects count once, at the anchor).
	return blocks[i] >= 0 and blocks[i] != i


func block_tiles(a: int) -> Array[int]:
	# The tiles of the block whose top-left tile is a.
	var out: Array[int] = []
	var n := footprint(tiles[a])
	for dy in n:
		for dx in n:
			if a % w + dx < w and a / w + dy < h:
				out.append(a + dy * w + dx)
	return out


func is_merged(i: int) -> bool:
	return blocks[i] >= 0 and is_zone(tiles[i])


func block_stage(a: int) -> int:
	# A merged block is drawn as tall as its tallest plot.
	var s := 0
	for k: int in block_tiles(a):
		s = maxi(s, stage(k))
	return s


func place_big(a: int, t: int) -> void:
	# Put a big building down with its top-left on tile a (game3d has checked the tiles).
	var n := footprint(t)
	for dy in n:
		for dx in n:
			set_tile(a + dy * w + dx, t)
	for dy in n:
		for dx in n:
			blocks[a + dy * w + dx] = a


func _break_block(a: int, keep: int) -> void:
	# A block's tiles go back to being separate. A big building can't stand in part:
	# the rest of it is cleared too (keep: the tile being changed, left to the caller).
	var parts: Array[int] = []
	for k in w * h:
		if blocks[k] == a:
			parts.append(k)
	for k: int in parts:
		blocks[k] = -1
	if is_big(tiles[a]) or (keep != a and is_big(tiles[keep])):
		var t: int = tiles[keep]
		for k: int in parts:
			if k != keep and tiles[k] == t:
				set_tile(k, Tile.EMPTY)
	layout_version += 1


func block_has_road(i: int) -> bool:
	# Part of a block that a road reaches somewhere (a block is one building).
	if blocks[i] < 0:
		return false
	for k: int in block_tiles(blocks[i]):
		if has_road_access(k):
			return true
	return false


func _check_blocks() -> void:
	# Every block whole and still allowed (after an undo, a load, a re-zone or a
	# building abandoned); otherwise it comes apart (see _break_block).
	var anchors := {}
	for k in w * h:
		if blocks[k] >= 0:
			anchors[blocks[k]] = true
	for a: int in anchors:
		var ok := blocks[a] == a
		var t: int = tiles[a]
		if ok:
			var parts := block_tiles(a)
			ok = parts.size() == footprint(t) * footprint(t) and (is_zone(t) or is_big(t))
			for k: int in parts:
				if blocks[k] != a or tiles[k] != t:
					ok = false
				elif is_zone(t) and (density[k] != 2 or abandoned[k] == 1 or levels[k] == 0):
					ok = false
		if not ok:
			_break_block(a, a)
	# A big building's tile on its own (its block came apart): cleared.
	for k in w * h:
		if blocks[k] < 0 and is_big(tiles[k]):
			set_tile(k, Tile.EMPTY)


func _block_list() -> Array:
	var out: Array = []
	for k in w * h:
		if blocks[k] == k:
			out.append(k)
	return out


func _restore_blocks() -> void:
	blocks.fill(-1)
	for v in _pending_blocks:
		var a := int(v)
		if a < 0 or a >= w * h:
			continue
		var n := footprint(tiles[a])
		if n < 2 or a % w + n > w or a / w + n > h:
			continue
		for dy in n:
			for dx in n:
				blocks[a + dy * w + dx] = a
	_pending_blocks = []


func _block_working(i: int) -> bool:
	# A big building works if a road reaches any of it and (if it uses power) it's powered.
	var a: int = blocks[i] if blocks[i] >= 0 else i
	var road := false
	var power := int(info(tiles[a]).get("uses_power", 0)) == 0
	_update_power()
	for k: int in block_tiles(a):
		if near_road(k):
			road = true
		if powered[k] == 1:
			power = true
	return road and power


func _count_big_buildings() -> void:
	# Shop jobs in a mall; homes and jobs in an arcology (as far as it has filled).
	for a in w * h:
		if blocks[a] != a or not is_big(tiles[a]) or not building_working(a):
			continue
		var d := info(tiles[a])
		shop_jobs += int(d.get("shop_jobs", 0))
		if d.has("residents"):
			population += roundi(float(d["residents"]) * arcology_fill)
			var jobs_here := float(d.get("arcology_jobs", 0)) * arcology_fill
			shop_jobs += roundi(jobs_here * 0.4)
			office_jobs += roundi(jobs_here * 0.6)


func arcology_people() -> int:
	return roundi(float(info(Tile.ARCOLOGY).get("residents", 0)) * arcology_fill)


func _fill_arcology() -> void:
	# An arcology fills as people want to move to town (a share of the home demand).
	if not tiles.has(Tile.ARCOLOGY):
		arcology_fill = 0.0
		return
	var a := tiles.find(Tile.ARCOLOGY)
	if a < 0 or not building_working(blocks[a] if blocks[a] >= 0 else a):
		return
	var room := float(info(Tile.ARCOLOGY).get("residents", 1))
	var want := maxf(demand_for(Tile.HOMES), 0.0)
	arcology_fill = minf(arcology_fill + minf(Settings.ARCOLOGY_FILL, want / room), 1.0)


func _merge_blocks() -> void:
	# Four neighbouring towers of the same zone may join into one big building
	# (Settings.MERGE_*), if the town wants what the merged block adds.
	merged_now.clear()
	if population < Settings.MERGE_POP:
		return
	var startup_plots := _startup_tiles()
	var spots: Array[int] = []
	for a in w * h:
		if _can_merge(a, startup_plots):
			spots.append(a)
	spots.shuffle()
	for a: int in spots:
		if not _can_merge(a, startup_plots):      # (a neighbour merged first)
			continue
		var t: int = tiles[a]
		var extra := 0.0
		for k: int in [a, a + 1, a + w, a + w + 1]:
			extra += units_at_stage(t, stage(k)) * (Settings.MERGE_BONUS - 1.0)
		if demand_for(t) < extra * 0.5 or _rng.randf() >= Settings.MERGE_CHANCE:
			continue
		for k: int in [a, a + 1, a + w, a + w + 1]:
			blocks[k] = a
		demand[t] = demand_for(t) - extra
		merged_now.append(a)
		layout_version += 1


func _can_merge(a: int, startup_plots: Dictionary) -> bool:
	var t: int = tiles[a]
	if t != Tile.HOMES and t != Tile.SHOPS and t != Tile.OFFICES:
		return false
	if a % w >= w - 1 or a / w >= h - 1:
		return false
	for k: int in [a, a + 1, a + w, a + w + 1]:
		if tiles[k] != t or blocks[k] >= 0 or density[k] != 2 or abandoned[k] == 1 \
				or stage(k) < Settings.MERGE_STAGE or district[k] != district[a] or startup_plots.has(k):
			return false
	return true


func _airport_inside(n: int, g: int, beside: int, vertical: bool) -> bool:
	# Is tile n on the map, in airport g, and in line with runway tile `beside`
	# (same row or column, so a step across never wraps round the map's edge)?
	if n < 0 or n >= w * h or _airport_group[n] != g or airport_role[n] & AIRPORT_ROLE_MASK == AirportRole.RUNWAY:
		return false
	return n / w == beside / w if vertical else n % w == beside % w


func _working_count(t: int) -> int:
	var n := 0
	for i in w * h:
		if tiles[i] == t and building_working(i):
			n += 1
	return n


# ------------------------------------------------------------- water

func water_map() -> PackedByteArray:
	_update_water()
	return watered


func needs_water_to_grow(i: int) -> bool:
	# A zone plot that would grow if it had (more) water.
	var lv: int = levels[i]
	return is_zone(tiles[i]) and lv < max_level(i) and _needs_water(i, stage_at(i, lv + 1))


func _needs_water(i: int, next_stage: int) -> bool:
	# Anything bigger than the first stage (villas, corner shops, small works) needs water.
	if next_stage < 2:
		return false
	_update_water()
	return watered[i] == 0 or _wnet_spare[_wnet_id[i]] <= 0


func _update_water() -> void:
	# Like power: water spreads from each working pump or tower through every
	# touching built tile, and plots nearest the supply get it first.
	_update_power()
	if not _water_dirty:
		return
	_water_dirty = false
	watered.fill(0)
	_wnet_id.fill(-1)
	_wnet_spare.clear()
	water_used = 0
	for start in w * h:
		var st: int = tiles[start]
		if (st != Tile.WATER_PUMP and st != Tile.WATER_TOWER) or _wnet_id[start] != -1:
			continue
		var net := _wnet_spare.size()
		var members: Array[int] = [start]
		_wnet_id[start] = net
		var head := 0
		while head < members.size():
			var i := members[head]
			head += 1
			var x := i % w
			if x > 0:
				_join_water(i - 1, net, members)
			if x < w - 1:
				_join_water(i + 1, net, members)
			if i >= w:
				_join_water(i - w, net, members)
			if i < w * (h - 1):
				_join_water(i + w, net, members)
		var left := 0
		for i in members:
			var t: int = tiles[i]
			if (t == Tile.WATER_PUMP or t == Tile.WATER_TOWER) and building_working(i):
				var supplied: int = info(t).get("water", 0)
				left += supplied
		for i in members:
			var project := is_project_tile(tiles[i])
			if is_zone(tiles[i]) or project:
				var use: int = _deal_share(i, "water") if project else (0 if abandoned[i] == 1 else stage(i))
				if use <= left:
					left -= use
					water_used += use
					watered[i] = 1
			else:
				watered[i] = 1 if left > 0 else 0
		_wnet_spare.append(left)


func _join_water(n: int, net: int, members: Array[int]) -> void:
	if tiles[n] != Tile.EMPTY and _wnet_id[n] == -1:
		_wnet_id[n] = net
		members.append(n)


func home_price(i: int) -> int:
	# What a home on this plot would sell for: land value times the housing shortage.
	_update_land_value()
	var price: float = Settings.BASE_HOME_PRICE * (0.5 + land_value[i]) \
		* (1.0 + Settings.SHORTAGE_PRICE_EFFECT * shortage[Tile.HOMES]) * (1.0 + campus_price_rise())
	return roundi(price / 1000.0) * 1000


func land_value_word(i: int) -> String:
	_update_land_value()
	var v := land_value[i]
	if v >= 0.65:
		return "very high"
	if v >= 0.5:
		return "high"
	if v >= 0.35:
		return "average"
	if v >= 0.2:
		return "low"
	return "very low"


# ------------------------------------------------------------- services

func service_working(i: int) -> bool:
	# A service needs a road and power to do anything (and some funding).
	_update_power()
	var f: float = funding[service_of(tiles[i])]
	return near_road(i) and powered[i] == 1 and f > 0.0


func service_status(i: int) -> String:
	var f: float = funding[service_of(tiles[i])]
	if f <= 0.0:
		return "closed (no funding)"
	if not near_road(i):
		return "not working, " + _no_road_text(i)
	_update_power()
	if powered[i] == 0:
		return "not working, no power"
	return "working"


func service_reach_m(s: int, cell_m: float, small: bool = false) -> int:
	# How far a service reaches at its current funding, in metres.
	return roundi(_service_radius(s, small) * cell_m)


func _service_radius(s: int, small: bool = false) -> float:
	var r: float = Settings.SMALL_SERVICE_RADIUS[s] if small else Settings.SERVICE_RADIUS[s]
	return r * (0.4 + 0.6 * funding[s])     # 50% funding reaches 70% as far


func coverage_at(s: int, i: int) -> float:
	_update_coverage()
	return coverage[s * w * h + i]


func covered(s: int, i: int) -> bool:
	return coverage_at(s, i) >= Settings.COVERED


func services_covering(i: int) -> int:
	var n := 0
	for s in 4:
		if covered(s, i):
			n += 1
	return n


func set_funding(s: int, value: float) -> void:
	funding[s] = clampf(snappedf(value, 0.1), 0.0, Settings.MAX_FUNDING)
	_coverage_dirty = true
	_value_dirty = true


func service_upkeep() -> int:
	var total := 0.0
	for s in 4:
		var each: float = Settings.SERVICE_UPKEEP[s]
		var small_each: float = Settings.SMALL_SERVICE_UPKEEP[s]
		var small: int = small_services[s]
		total += (each * (int(services[s]) - small) + small_each * small) * funding[s]
	return roundi(total)


func _update_coverage() -> void:
	# Each working service covers the tiles around it: fully close by, fading
	# out to nothing at the edge of its reach.
	if not _coverage_dirty:
		return
	_coverage_dirty = false
	coverage.fill(0.0)
	_bus_cover.fill(0)
	_transit.fill(0)
	for i in w * h:
		if (tiles[i] == Tile.BUS_DEPOT or tiles[i] == Tile.STATION) and building_working(i):
			var tr: int = Settings.SKYSCRAPER_TRANSIT
			var tx := i % w
			var ty := i / w
			for y in range(maxi(ty - tr, 0), mini(ty + tr, h - 1) + 1):
				for x in range(maxi(tx - tr, 0), mini(tx + tr, w - 1) + 1):
					if Vector2(x - tx, y - ty).length() <= tr:
						_transit[y * w + x] = 1
		if tiles[i] == Tile.BUS_DEPOT and building_working(i):
			var r: int = info(Tile.BUS_DEPOT).get("bus", 0)
			var bx := i % w
			var by := i / w
			for y in range(maxi(by - r, 0), mini(by + r, h - 1) + 1):
				for x in range(maxi(bx - r, 0), mini(bx + r, w - 1) + 1):
					if Vector2(x - bx, y - by).length() <= r:
						_bus_cover[y * w + x] = 1
	for i in w * h:
		if not is_service(tiles[i]) or not service_working(i):
			continue
		var s: int = service_of(tiles[i])
		var radius := _service_radius(s, service_small(tiles[i]))
		var reach := ceili(radius)
		var cx := i % w
		var cy := i / w
		var offset := s * w * h
		for y in range(maxi(cy - reach, 0), mini(cy + reach, h - 1) + 1):
			for x in range(maxi(cx - reach, 0), mini(cx + reach, w - 1) + 1):
				var d := Vector2(x - cx, y - cy).length()
				var c := clampf((1.0 - d / radius) * 1.6, 0.0, 1.0)
				var k := offset + y * w + x
				if c > coverage[k]:
					coverage[k] = c


func _service_factor(i: int) -> float:
	# Bigger towns grow slowly where there's no police (homes and shops) or
	# no hospital (homes). Homes also grow slowly in polluted air.
	var f := 1.0
	var t: int = tiles[i]
	if t == Tile.HOMES:
		f *= _pollution_factor(i)
	if (t == Tile.HOMES or t == Tile.SHOPS or t == Tile.OFFICES) and population >= Settings.POLICE_NEEDED_POP \
			and not covered(Service.POLICE, i):
		f *= 0.5
	if t == Tile.HOMES and population >= Settings.HOSPITAL_NEEDED_POP \
			and not covered(Service.HOSPITAL, i):
		f *= 0.5
	return f


func _missing_services(i: int) -> String:
	# Which services are slowing this plot down, in words ("" = none).
	var t: int = tiles[i]
	var words: Array[String] = []
	if (t == Tile.HOMES or t == Tile.SHOPS or t == Tile.OFFICES) and population >= Settings.POLICE_NEEDED_POP \
			and not covered(Service.POLICE, i):
		words.append("police station")
	if t == Tile.HOMES and population >= Settings.HOSPITAL_NEEDED_POP \
			and not covered(Service.HOSPITAL, i):
		words.append("hospital")
	return " or ".join(words)


const SKYSCRAPER_WORDS := ["a skyscraper", "a landmark tower", "a supertall tower"]


func height_pop(i: int, s: int) -> int:
	# How big the town must be before plot i can build to stage s (0 below the skyscrapers).
	if s < 7:
		return 0
	var p: int = Settings.HEIGHT_POP[mini(s, Settings.HEIGHT_POP.size() - 1)]
	if district[i] != 2:
		p = maxi(p, Settings.TALL_OUTSIDE_CBD_POP)
	return p


func level_cap(i: int) -> int:
	# The highest level plot i can reach in a town this size (max_level less any
	# skyscraper stages the town isn't big enough for yet).
	var m := max_level(i)
	while m > 1 and population < height_pop(i, stage_at(i, m)):
		m -= 1
	return m


func tall_value_needed(i: int, s: int) -> float:
	# Land value plot i needs to build to stage s: less when the town is short of space.
	var base: float = Settings.TALL_VALUE_NEEDED[mini(s, Settings.TALL_VALUE_NEEDED.size() - 1)]
	if base <= 0.0:
		return 0.0
	return base - Settings.TALL_DEMAND_DISCOUNT * shortage_for(tiles[i])


func height_tier() -> int:
	# How many of the height milestones (HEIGHT_POP, TALL_OUTSIDE_CBD_POP) the town has passed.
	var n := 0
	for p: int in Settings.HEIGHT_POP:
		if p > 0 and population >= p:
			n += 1
	return n


static func _thousands(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out


func _skyscraper_problem(i: int) -> String:
	# Skyscrapers need a big town and transport to bring the people in ("" = fine).
	var next: int = stage_at(i, levels[i] + 1)
	if population < height_pop(i, next):
		return "waiting to build taller: needs a town of %s people" % _thousands(height_pop(i, next))
	_update_coverage()
	if _transit[i] == 0:
		return "waiting to build a skyscraper: needs a railway station or bus depot within %d m" \
			% (Settings.SKYSCRAPER_TRANSIT * 50)
	return ""


func _needs_school(i: int, next_stage: int) -> bool:
	# In a bigger town, families won't move into anything bigger than terraces
	# without a school nearby.
	return tiles[i] == Tile.HOMES and next_stage > 2 and population >= Settings.SCHOOL_NEEDED_POP \
		and not covered(Service.SCHOOL, i)


# --- Each service on its own (the Services view's filter, the hover card, the advisors) ---
# The words _zone_check() uses when a missing service holds a plot back (police,
# fire, school, hospital). Fire has no growth rule: its risk is buildings burning
# down. advisors.gd's REASONS counts the same phrases.
const SERVICE_HELD_PHRASES := ["no police station", "", "waiting for a school", "hospital nearby"]


func service_full_tiles(s: int, small: bool = false) -> float:
	# Tiles round a service building that it covers fully (coverage 1): the
	# first 37.5% of its reach, at its current funding.
	return _service_radius(s, small) * (1.0 - 1.0 / 1.6)


func service_cover_tiles(s: int, small: bool = false) -> float:
	# Tiles round a service building that it covers enough to count (coverage at
	# least Settings.COVERED), at its current funding.
	return _service_radius(s, small) * (1.0 - Settings.COVERED / 1.6)


func cover_strength(s: int, i: int) -> int:
	# 0 no cover, 1 the faint edge of a reach (too weak to count), 2 covered, 3 full cover.
	var c := coverage_at(s, i)
	if c >= 0.999:
		return 3
	if c >= Settings.COVERED:
		return 2
	return 1 if c > 0.0 else 0


func service_matters(s: int, i: int) -> bool:
	# Whether the rules ask for this service at this zone plot: police for homes
	# and shops, fire for every plot, schools and hospitals for homes. (Cover
	# anywhere also adds a little land value, and homes' cover adds to happiness.)
	var t: int = tiles[i]
	if not is_zone(t):
		return false
	match s:
		Service.POLICE:
			return t == Tile.HOMES or t == Tile.SHOPS or t == Tile.OFFICES
		Service.FIRE:
			return true
	return t == Tile.HOMES


func service_needed_from(s: int) -> int:
	# The town size from which missing this service holds plots back (fire: from
	# when fires can break out).
	return [Settings.POLICE_NEEDED_POP, Settings.FIRE_START_POP, Settings.SCHOOL_NEEDED_POP,
		Settings.HOSPITAL_NEEDED_POP][s]


func service_holds_back(s: int, i: int) -> bool:
	# This zone plot is held back right now for want of service s: the reason its
	# hover text gives (police and hospital: growing at half speed; school: can't
	# grow past terraces), or for fire, a building that could burn down.
	if not service_matters(s, i) or covered(s, i):
		return false
	if s == Service.FIRE:
		return levels[i] > 0 and population >= Settings.FIRE_START_POP
	var check := _zone_check(i)
	var why: String = check[1]
	var phrase: String = SERVICE_HELD_PHRASES[s]
	return why.contains(phrase)


func service_report(s: int) -> Dictionary:
	# Town-wide, for the Services view's key: residents within reach of service s
	# (share 0-1, or -1 with nobody living here yet), plots held back for want of
	# it, and how many of its buildings there are and work.
	var people := 0
	var reached := 0
	var held := 0
	var working := 0
	for i in w * h:
		var t: int = tiles[i]
		if t == Tile.HOMES and levels[i] > 0:
			var n := units(i)
			people += n
			if covered(s, i):
				reached += n
		if is_zone(t) and service_holds_back(s, i):
			held += 1
		if service_of(t) == s and service_working(i):
			working += 1
	var built: int = services[s]
	return {"share": float(reached) / people if people > 0 else -1.0, "held": held,
		"built": built, "working": working}


func _reach_of(s: int, at: int, small: bool = false) -> PackedInt32Array:
	# The tiles a building of service s at `at` would cover enough to count.
	var out := PackedInt32Array()
	var radius := _service_radius(s, small)
	var reach := ceili(radius)
	var cx := at % w
	var cy := at / w
	for y in range(maxi(cy - reach, 0), mini(cy + reach, h - 1) + 1):
		for x in range(maxi(cx - reach, 0), mini(cx + reach, w - 1) + 1):
			var d := Vector2(x - cx, y - cy).length()
			if (1.0 - d / radius) * 1.6 >= Settings.COVERED:
				out.append(y * w + x)
	return out


func service_reach(i: int) -> Dictionary:
	# What the service building at i covers by itself: zone plots and residents
	# within the reach that counts ("alone": plots no other building of its kind
	# covers). Nothing while it isn't working.
	var s: int = service_of(tiles[i])
	var plots := 0
	var people := 0
	var alone := 0
	if service_working(i):
		var others: Array[Vector3] = []     # (x, y, reach) of every other building of this service
		for j in w * h:
			if j != i and service_of(tiles[j]) == s and service_working(j):
				others.append(Vector3(j % w, j / w, _service_radius(s, service_small(tiles[j]))))
		for k: int in _reach_of(s, i, service_small(tiles[i])):
			if not is_zone(tiles[k]):
				continue
			plots += 1
			if tiles[k] == Tile.HOMES:
				people += units(k)
			# Covered by another building of the same kind too?
			var spot := Vector2(k % w, k / w)
			var shared := false
			for o: Vector3 in others:
				if (1.0 - spot.distance_to(Vector2(o.x, o.y)) / o.z) * 1.6 >= Settings.COVERED:
					shared = true
					break
			if not shared:
				alone += 1
	return {"plots": plots, "people": people, "alone": alone}


func service_gain(s: int, at: int, small: bool = false) -> Dictionary:
	# What a new building of service s at `at` would add: zone plots that want it
	# and have none now (and their residents), and how many of those are held
	# back right now.
	var plots := 0
	var people := 0
	var held := 0
	for k: int in _reach_of(s, at, small):
		if not service_matters(s, k) or covered(s, k):
			continue
		plots += 1
		if tiles[k] == Tile.HOMES:
			people += units(k)
		if service_holds_back(s, k):
			held += 1
	return {"plots": plots, "people": people, "held": held}


func _fires() -> void:
	# Now and then a building with no fire station nearby burns down.
	burned.clear()
	if population < Settings.FIRE_START_POP:
		return
	for i in w * h:
		if not is_zone(tiles[i]) or levels[i] == 0:
			continue
		var risk: float = Settings.FIRE_CHANCE * (1.0 - coverage_at(Service.FIRE, i))
		if tiles[i] == Tile.INDUSTRY:
			risk *= 2.0
		if _rng.randf() < risk:
			levels[i] = 0
			abandoned[i] = 0
			decline[i] = 0
			burned.append(i)
			shrank.append(i)


# ------------------------------------------------------------- land value

func _measure_sea() -> void:
	# How close each tile is to the sea: 1 on the shore, fading to 0 inland.
	_sea_near.resize(w * h)
	_sea_near.fill(0.0)
	var dist := PackedInt32Array()
	dist.resize(w * h)
	dist.fill(9999)
	var queue: Array[int] = []
	for i in w * h:
		if water[i] == 1:
			dist[i] = 0
			queue.append(i)
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		var d := dist[i]
		if d >= Settings.SEA_VIEW_TILES:
			continue
		var x := i % w
		for n: int in [i - 1 if x > 0 else -1, i + 1 if x < w - 1 else -1, i - w, i + w]:
			if n >= 0 and n < w * h and dist[n] > d + 1:
				dist[n] = d + 1
				queue.append(n)
	for i in w * h:
		if water[i] == 0 and dist[i] <= Settings.SEA_VIEW_TILES:
			_sea_near[i] = 1.0 - float(dist[i] - 1) / Settings.SEA_VIEW_TILES


func land_value_map() -> PackedFloat32Array:
	_update_land_value()
	return land_value


func _update_land_value() -> void:
	# Start from a base value plus the sea, then let nearby things raise or lower it.
	if not _value_dirty:
		return
	_value_dirty = false
	_measure_pollution()
	for i in w * h:
		land_value[i] = Settings.BASE_LAND_VALUE + Settings.SEA_BONUS * _sea_near[i] \
			- Settings.POLLUTION_VALUE_EFFECT * pollution[i]   # nobody wants to breathe smoke
	for i in w * h:
		var t := tiles[i]
		if abandoned[i] == 1:
			# Boarded-up buildings drag the area down a little (and no longer
			# bring in shoppers or smoke).
			_spread(i, Settings.ABANDONED_RADIUS, -Settings.ABANDONED_VALUE_PENALTY)
			continue
		match t:
			Tile.PARK:
				_spread(i, 3, Settings.PARK_BONUS)
			Tile.WOODLAND:
				pass    # (added up below, with a cap)
			Tile.SHOPS:
				if levels[i] > 0:
					_spread(i, 3, Settings.SHOP_BONUS * stage(i))
			Tile.INDUSTRY:
				_spread(i, 4, -Settings.INDUSTRY_PENALTY * maxi(stage(i), 1))
			Tile.OFFICES:
				if levels[i] > 0:
					_spread(i, 3, Settings.OFFICE_BONUS * stage(i))
			_:
				if is_building(t) and not is_project_tile(t) and not is_block_part(i):   # (company projects: capped, below)
					var amount: float = info(t).get("value", 0.0)
					var radius: int = info(t).get("radius", 0)
					if amount != 0.0:
						_spread(i, radius, amount)
	# Woodland: a little land value from the trees round about, never more than
	# WOODLAND_VALUE_MAX however big the forest (so it can't replace parks).
	_sum_woodland(Settings.WOODLAND_VALUE_RADIUS, Settings.WOODLAND_VALUE)
	for i in w * h:
		land_value[i] += minf(_wood_effect[i], Settings.WOODLAND_VALUE_MAX)
	# Airport noise: worse the more of the airport is near, up to a limit.
	if airports_open > 0:
		_sum_woodland(Settings.AIRPORT_NOISE_RADIUS, Settings.AIRPORT_NOISE, Tile.AIRPORT)
		for i in w * h:
			land_value[i] -= minf(_wood_effect[i], Settings.AIRPORT_NOISE_MAX)
	# Company projects: every tile counts, but a big one is no stronger than PROJECT_VALUE_MAX.
	for t: int in PROJECT_TILES.values():
		var amount: float = info(t).get("value", 0.0)
		if amount == 0.0 or not tiles.has(t):
			continue
		_sum_woodland(int(info(t).get("radius", 0)), amount, t)
		for i in w * h:
			land_value[i] += clampf(_wood_effect[i], -Settings.PROJECT_VALUE_MAX, Settings.PROJECT_VALUE_MAX)
	# Data centres hum day and night: homes nearby are worth less (only homes:
	# it's where people sleep).
	_measure_hum()
	for i in w * h:
		if tiles[i] == Tile.HOMES:
			land_value[i] -= _hum[i]
	# Motorway noise, the same way.
	if road_kind.has(Settings.MOTORWAY):
		_sum_woodland(Settings.MOTORWAY_NOISE_RADIUS, Settings.MOTORWAY_NOISE, MOTORWAY_TILES)
		for i in w * h:
			land_value[i] -= minf(_wood_effect[i], Settings.MOTORWAY_NOISE_MAX)
	# Districts: a CBD is where everyone wants to be; the old town has character.
	for i in w * h:
		if district[i] == 2:
			land_value[i] += Settings.CBD_VALUE
		elif district[i] == 1:
			land_value[i] += Settings.CONSERVATION_VALUE
	# Being covered by police, fire, schools and hospitals adds value too.
	_update_coverage()
	for s in 4:
		var bonus: float = Settings.SERVICE_LAND_BONUS[s]
		var offset := s * w * h
		for i in w * h:
			land_value[i] += bonus * coverage[offset + i]
	for i in w * h:
		land_value[i] = clampf(land_value[i], 0.0, 1.0)


const MOTORWAY_TILES := -1     # for _sum_woodland: every motorway tile
const HUM_TILES := [Tile.DATA_CENTRE, Tile.AI_DATA_CENTRE]


func _measure_hum() -> void:
	# Each tile's loss from the nearest working data centre's hum: DC_HUM_VALUE
	# right beside one, fading to nothing past DC_HUM_RADIUS. (Empty halls and
	# ones still being built are quiet.)
	if _hum.size() != w * h:
		_hum.resize(w * h)
	_hum.fill(0.0)
	var r := Settings.DC_HUM_RADIUS
	for i: int in _deal_at:
		if not HUM_TILES.has(tiles[i]) or deal_building(int(_deal_at[i])):
			continue
		var cx := i % w
		var cy := i / w
		for y in range(maxi(cy - r, 0), mini(cy + r, h - 1) + 1):
			for x in range(maxi(cx - r, 0), mini(cx + r, w - 1) + 1):
				var d := Vector2(x - cx, y - cy).length()
				if d <= r + 0.5:
					var j := y * w + x
					_hum[j] = maxf(_hum[j], Settings.DC_HUM_VALUE * (1.0 - maxf(d - 1.0, 0.0) / r))


func hum_at(i: int) -> float:
	# The land value a home here loses to a data centre's hum (0 if none).
	_update_land_value()
	return _hum[i] if _hum.size() == w * h else 0.0


func hum_price_drop(i: int) -> float:
	# 0-1: how much less a home here sells for because of the hum.
	var hum := hum_at(i)
	if hum <= 0.0:
		return 0.0
	return hum / (0.5 + land_value[i] + hum)


func _sum_woodland(radius: int, amount: float, kind: int = Tile.WOODLAND) -> void:
	# Into _wood_effect: every woodland tile's amount, fading out over radius tiles
	# (as _spread does), added up round each tile. (Also used for airport and motorway noise.)
	if _wood_effect.size() != w * h:
		_wood_effect.resize(w * h)
	_wood_effect.fill(0.0)
	var motorways := kind == MOTORWAY_TILES
	if not motorways and not tiles.has(kind):
		return
	for i in w * h:
		if motorways:
			if tiles[i] != Tile.ROAD or road_kind[i] != Settings.MOTORWAY:
				continue
		elif tiles[i] != kind or (kind == Tile.AIRPORT and not building_working(i)):
			continue
		var cx := i % w
		var cy := i / w
		for y in range(maxi(cy - radius, 0), mini(cy + radius, h - 1) + 1):
			for x in range(maxi(cx - radius, 0), mini(cx + radius, w - 1) + 1):
				var d := Vector2(x - cx, y - cy).length()
				if d <= radius + 0.5:
					_wood_effect[y * w + x] += amount * (1.0 - d / (radius + 1.0))


func _spread(i: int, radius: int, amount: float) -> void:
	# Add an effect to every tile within the radius, strongest close by.
	var cx := i % w
	var cy := i / w
	for y in range(maxi(cy - radius, 0), mini(cy + radius, h - 1) + 1):
		for x in range(maxi(cx - radius, 0), mini(cx + radius, w - 1) + 1):
			var d := Vector2(x - cx, y - cy).length()
			if d <= radius + 0.5:
				land_value[y * w + x] += amount * (1.0 - d / (radius + 1.0))


# ------------------------------------------------------------- pollution
# Hooks for other features (a happiness score, advisors):
#   pollution_at(i)          0 (clean air) to 1 (heavy) on map tile i (y * w + x)
#   pollution_band(i)        0 clean, 1 a little, 2 some, 3 polluted, 4 heavy
#   pollution_word(i)        that band in words, for hover text
#   polluted_homes_share()   0-1: share of residents living in polluted air
#   pollution_feeling()      appeal lost to pollution (happiness's "pollution" part,
#                            so it's already in appeal(); don't take it off again)
#   air_word()               the town's air overall, in words
#   pollution_reach_m(t, m)  how far a building type's pollution reaches (0 = clean)
# The map is worked out along with land value (whenever the town changes, and
# every month), so it is never saved: loading a city works it out again.

func pollution_at(i: int) -> float:
	_update_land_value()
	return pollution[i]


func pollution_map() -> PackedFloat32Array:
	_update_land_value()
	return pollution


func pollution_band(i: int) -> int:
	var p := pollution_at(i)
	var band := 0
	for limit: float in Settings.POLLUTION_BANDS:
		if p >= limit:
			band += 1
	return band


func pollution_word(i: int) -> String:
	const WORDS := ["clean air", "a little pollution", "some pollution", "polluted air", "heavy pollution"]
	var word: String = WORDS[pollution_band(i)]
	return word


func polluted_homes_share() -> float:
	return polluted_share


func pollution_feeling() -> float:
	# How much appeal the town loses because people live in polluted air.
	return polluted_share * Settings.POLLUTION_APPEAL_EFFECT


func air_word() -> String:
	if polluted_share <= 0.0:
		return "clean"
	if polluted_share < 0.1:
		return "mostly clean"
	if polluted_share < 0.3:
		return "smoky in places"
	return "polluted"


func pollution_reach_m(t: int, cell_m: float) -> int:
	# How far a kind of building's pollution reaches, in metres (0 = it's clean).
	if t == Tile.INDUSTRY:
		return roundi(Settings.INDUSTRY_POLLUTION_SPREAD * cell_m)
	if not BUILDING_KEYS.has(t):
		return 0
	var key: String = BUILDING_KEYS[t]
	if not Settings.POLLUTION_SOURCES.has(key):
		return 0
	var src: Array = Settings.POLLUTION_SOURCES[key]
	var spread: int = src[1]
	return roundi(spread * cell_m)


func _pollution_source(i: int) -> Vector2:
	# x = how much this tile pollutes, y = how far it spreads in tiles (0, 0 = clean).
	var t: int = tiles[i]
	if t == Tile.INDUSTRY:
		if levels[i] == 0 or abandoned[i] == 1:   # (boarded-up works make no smoke)
			return Vector2.ZERO
		return Vector2(Settings.INDUSTRY_POLLUTION * stage(i), Settings.INDUSTRY_POLLUTION_SPREAD)
	if not BUILDING_KEYS.has(t):
		return Vector2.ZERO
	var key: String = BUILDING_KEYS[t]
	if not Settings.POLLUTION_SOURCES.has(key) or not building_working(i):
		return Vector2.ZERO
	var src: Array = Settings.POLLUTION_SOURCES[key]
	var strength: float = src[0]
	var spread: int = src[1]
	return Vector2(strength, spread)


func _measure_pollution() -> void:
	# Each source adds its strength on its own tile, fading out at the edge of its
	# spread; parks (and golf courses, half as much; woodland, capped) soak a little up. Overlapping
	# sources add up, then the total is eased into 0-1 (1 - e^-total), so a few
	# sources together get close to 1 but never past it.
	pollution.fill(0.0)
	for i: int in w * h:
		var t: int = tiles[i]
		if t == Tile.PARK:
			_spread_pollution(i, Settings.PARK_CLEANING_SPREAD, -Settings.PARK_CLEANING)
		elif t == Tile.GOLF:
			_spread_pollution(i, Settings.PARK_CLEANING_SPREAD, -Settings.PARK_CLEANING * 0.5)
		else:
			var src := _pollution_source(i)
			if src.x > 0.0:
				_spread_pollution(i, int(src.y), src.x)
	# Woodland soaks up a little too, but however big the forest, no more than
	# WOODLAND_CLEANING_MAX round any one tile.
	_sum_woodland(Settings.PARK_CLEANING_SPREAD, Settings.WOODLAND_CLEANING)
	for i: int in w * h:
		pollution[i] = 1.0 - exp(-maxf(pollution[i] - minf(_wood_effect[i], Settings.WOODLAND_CLEANING_MAX), 0.0))


func _spread_pollution(i: int, radius: int, amount: float) -> void:
	var cx := i % w
	var cy := i / w
	for y: int in range(maxi(cy - radius, 0), mini(cy + radius, h - 1) + 1):
		for x: int in range(maxi(cx - radius, 0), mini(cx + radius, w - 1) + 1):
			var d := Vector2(x - cx, y - cy).length()
			if d <= radius + 0.5:
				pollution[y * w + x] += amount * (1.0 - d / (radius + 1.0))


func _measure_polluted_homes() -> void:
	# Share of residents who live where the air counts as polluted.
	_update_land_value()
	var people := 0
	var polluted := 0
	for i: int in w * h:
		if tiles[i] == Tile.HOMES and levels[i] > 0:
			var n := units(i)
			people += n
			if pollution[i] >= Settings.POLLUTED:
				polluted += n
	polluted_share = float(polluted) / people if people > 0 else 0.0


func _pollution_factor(i: int) -> float:
	# Homes grow more slowly in polluted air (1 = clean, full speed).
	return 1.0 - Settings.POLLUTION_GROWTH_EFFECT * pollution_at(i)


func power_map() -> PackedByteArray:
	_update_power()
	return powered


func _update_power() -> void:
	# Power spreads from each plant through every touching built tile:
	# roads, zones, power lines and other plants. Each joined-up group is a
	# network. Plots nearest the plant get power first; if a network runs
	# out, the plots furthest away go dark.
	if not _power_dirty:
		return
	_power_dirty = false
	_water_dirty = true               # pumps need power, so water follows
	powered.fill(0)
	_net_id.fill(-1)
	_net_spare.clear()
	for start in w * h:
		if not makes_power(tiles[start]) or _net_id[start] != -1:
			continue
		var net := _net_spare.size()
		var members: Array[int] = [start]
		_net_id[start] = net
		var head := 0
		while head < members.size():
			var i := members[head]
			head += 1
			var x := i % w
			if x > 0:
				_join_network(i - 1, net, members)
			if x < w - 1:
				_join_network(i + 1, net, members)
			if i >= w:
				_join_network(i - w, net, members)
			if i < w * (h - 1):
				_join_network(i + w, net, members)
		var left := 0
		for i in members:
			var made: int = info(tiles[i]).get("power", 0)
			left += made
		# A data centre whose deal says so gets power before anything else.
		var first: Array[int] = []
		var rest: Array[int] = []
		for i in members:
			if _deal_at.has(i) and bool(deals[int(_deal_at[i])].get("priority", false)):
				first.append(i)
			else:
				rest.append(i)
		if not first.is_empty():
			first.append_array(rest)
			members = first
		for i in members:
			var use: int = power_use(i)
			if use > 0:
				if use <= left:
					left -= use
					powered[i] = 1
			else:
				powered[i] = 1
		_net_spare.append(left)


func _join_network(n: int, net: int, members: Array[int]) -> void:
	if tiles[n] != Tile.EMPTY and _net_id[n] == -1:
		_net_id[n] = net
		members.append(n)


func jobs() -> int:
	return shop_jobs + industry_jobs + office_jobs + company_jobs


func appeal() -> float:
	# How keen people are to move here (1 = normal, below 0 = they leave). It is
	# just happiness on another scale: 0% happy = -1, 33% = 0, 67% = 1, 100% = 2.
	return happiness * 3.0 - 1.0


func business_appeal() -> float:
	# How keen shops and industry are to come here, on the same scale: the parts
	# of happiness businesses care about too (taxes, services, leisure, rubbish).
	return clampf(1.0 + _sum_parts(BUSINESS_PARTS), -1.0, 2.0)


func _measure_happiness() -> void:
	# Add up everything residents care about, each in appeal points (0 = no effect).
	# (Needs services, rubbish and leisure measured first.)
	_update_water()                   # (and power) so cut-off homes are up to date
	var parts := {}
	# Taxes: low taxes please people. High taxes upset them, but much less when
	# they can see them paying for good services. Only high taxes AND poor
	# services drive people away.
	var pain := (tax_rate - Settings.DEFAULT_TAX_RATE) * Settings.TAX_DEMAND_EFFECT
	if pain > 0.0:
		pain *= lerpf(Settings.TAX_TOLERANCE_POOR, Settings.TAX_TOLERANCE_GOOD, service_score)
	parts["taxes"] = -pain
	parts["services"] = services_feeling()
	parts["leisure"] = leisure_appeal
	parts["rubbish"] = -rubbish_shortfall() * Settings.RUBBISH_EFFECT
	# Jobs: a little unemployment is normal; more than that and people get fed up.
	# (Spare jobs or jobless workers also pull people in or put them off directly,
	# in _update_demand, so this mostly explains why.)
	var out_of_work := 0.0
	if population >= Settings.JOBS_START_POP:
		out_of_work = maxf(unemployment() - Settings.JOBS_SLACK, 0.0)
	parts["jobs"] = -out_of_work * Settings.UNEMPLOYMENT_EFFECT
	# Housing: a shortage pushes prices up, and dear homes put people off coming.
	parts["housing"] = -housing_shortage() * Settings.HOUSING_EFFECT
	# Power and water: the share of residents whose homes are cut off.
	var people := 0
	var no_power := 0
	var no_water := 0
	for i in w * h:
		if tiles[i] == Tile.HOMES and levels[i] > 0:
			var n := units(i)
			people += n
			if powered[i] == 0:
				no_power += n
			elif stage(i) >= 2 and watered[i] == 0:   # villas manage without mains water
				no_water += n
	if people > 0:
		parts["power"] = -float(no_power) / people * Settings.NO_POWER_EFFECT
		parts["water"] = -float(no_water) / people * Settings.NO_WATER_EFFECT
	else:
		parts["power"] = 0.0
		parts["water"] = 0.0
	# Pollution: the share of residents breathing polluted air (see pollution_feeling).
	parts["pollution"] = -pollution_feeling()
	# Bills: data centres on a stretched grid push everyone's electricity bills up.
	parts["bills"] = -bills_feeling()
	# Cost of living: big tech salaries push house prices up for everyone.
	parts["cost"] = -campus_price_rise() / Settings.COST_MAX_RISE * Settings.COST_EFFECT
	# Fairness: residents resent a Tech zone paying far less tax than they do.
	parts["fairness"] = -tech_unfairness() * Settings.TECH_FAIRNESS_EFFECT
	# Decisions: what residents made of what the mayor built or agreed lately.
	parts["decisions"] = decisions_feeling()
	happiness_parts = parts
	happiness = (clampf(1.0 + _sum_parts(parts.keys()), -1.0, 2.0) + 1.0) / 3.0


func _sum_parts(names: Array) -> float:
	var total := 0.0
	for key: String in names:
		var v: float = happiness_parts.get(key, 0.0)
		total += v
	return total


# --- Residents' reactions ---
# Build something people mind (or like) near homes, bulldoze it, or answer a
# company's letter, and residents say so: a reaction with a few quotes
# (Residents, residents.gd) and an effect on happiness (Settings.REACTIONS,
# the part "decisions") that fades over REACTION_MONTHS. Only real neighbours
# speak about buildings: at least REACTION_MIN_PEOPLE living within
# REACTION_RADIUS tiles. The same thing near the same place isn't said twice
# within REACTION_COOLDOWN months, so dragging out a zone in pieces is one reaction.

const REACTION_TILES := {Tile.INDUSTRY: "industry", Tile.POWER_PLANT: "coal", Tile.GAS: "gas",
	Tile.NUCLEAR: "nuclear", Tile.LANDFILL: "rubbish", Tile.INCINERATOR: "rubbish",
	Tile.AIRPORT: "airport", Tile.STADIUM: "stadium",
	Tile.DATA_CENTRE: "data_centre", Tile.AI_DATA_CENTRE: "data_centre", Tile.CHIP_FACTORY: "chip_factory",
	Tile.LAUNCH_SITE: "launch_site", Tile.GIGAFACTORY: "gigafactory", Tile.TECH_CAMPUS: "campus",
	Tile.PARK: "park", Tile.WOODLAND: "park",
	Tile.SCHOOL: "school", Tile.COLLEGE: "school", Tile.UNIVERSITY: "school",
	Tile.HOSPITAL: "hospital", Tile.CLINIC: "hospital", Tile.POLICE: "police", Tile.POLICE_OFFICE: "police",
	Tile.FIRE: "fire", Tile.FIRE_SMALL: "fire", Tile.LIBRARY: "library", Tile.MUSEUM: "library",
	Tile.STATION: "transport", Tile.BUS_DEPOT: "transport"}
const PROJECT_REACTIONS := ["data_centre", "chip_factory", "launch_site", "gigafactory", "campus"]


func reaction_key(i: int) -> String:
	# What residents would talk about on this tile ("" for nothing).
	if tiles[i] == Tile.ROAD:
		return "motorway" if road_kind[i] == Settings.MOTORWAY else ""
	var key: String = REACTION_TILES.get(tiles[i], "")
	return key


func _reaction_name(t: int) -> String:
	# "coal power plant", "industrial zone", "school": the thing, in lower case.
	match t:
		Tile.INDUSTRY:
			return "industrial zone"
		Tile.PARK:
			return "park"
		Tile.ROAD:
			return "motorway"
	var n: String = service_name(t) if is_service(t) else building_name(t)
	return n.to_lower() if n != "" else "building"


func people_near(spots: Array[int], r: int) -> int:
	# Residents living within r tiles of any of these tiles (counted once each).
	var seen := {}
	var n := 0
	for i: int in spots:
		var cx := i % w
		var cy := i / w
		for y in range(maxi(cy - r, 0), mini(cy + r, h - 1) + 1):
			for x in range(maxi(cx - r, 0), mini(cx + r, w - 1) + 1):
				var j := y * w + x
				if tiles[j] == Tile.HOMES and levels[j] > 0 and not seen.has(j):
					seen[j] = true
					n += units(j)
	return n


func react_to_drag(spots: Array[int], before: Array[int]) -> int:
	# A drag changed these tiles (before: what each was). If it built or
	# bulldozed something neighbours mind or like, they react. Returns the
	# reaction's id, or -1 if nobody said anything.
	for k: int in spots.size():
		var i := spots[k]
		var was := before[k] if k < before.size() else Tile.EMPTY
		var key := reaction_key(i)
		if key != "" and (was != tiles[i] or key == "motorway"):
			var effect: float = Settings.REACTIONS.get(key, 0.0)
			if key in PROJECT_REACTIONS and population >= Settings.JOBS_START_POP \
					and unemployment() > Settings.JOBS_SLACK:
				effect += Settings.REACTION_JOBS_BONUS
			return _react_near(key, effect, spots, _reaction_name(tiles[i]), "")
	# Bulldozed: losing something people liked hurts; losing something they hated is a relief.
	for k: int in spots.size():
		var i := spots[k]
		if tiles[i] != Tile.EMPTY or k >= before.size():
			continue
		var gone: String = REACTION_TILES.get(before[k], "")
		if gone == "" or gone in PROJECT_REACTIONS:
			continue
		var was_effect: float = Settings.REACTIONS.get(gone, 0.0)
		if was_effect > 0.0:
			return _react_near("lost_good", -was_effect * 1.5, spots, _reaction_name(before[k]), "")
		if was_effect < 0.0:
			return _react_near("gone_bad", -was_effect * 0.5, spots, _reaction_name(before[k]), "")
	return -1


func _react_near(key: String, effect: float, spots: Array[int], what: String, company: String) -> int:
	# Neighbours of these tiles react, if enough live close by.
	if spots.is_empty():
		return -1
	var people := people_near(spots, Settings.REACTION_RADIUS)
	if people < Settings.REACTION_MIN_PEOPLE:
		return -1
	var tile := spots[spots.size() / 2]
	for r: Dictionary in reactions:
		var t: int = r["tile"]
		if String(r["key"]) == key and month - int(r["month"]) < Settings.REACTION_COOLDOWN and t >= 0 \
				and maxi(absi(t % w - tile % w), absi(t / w - tile / w)) <= Settings.REACTION_RADIUS * 2:
			return -1
	var share := clampf(float(people) / Settings.REACTION_FULL_PEOPLE, 1.0 / 3.0, 1.0)
	return _add_reaction(key, effect * share, tile, people, what, company)


func _react_to_answer(letter: Dictionary, yes: bool) -> void:
	# The whole town's view of an answer to a company (or of letting it lapse).
	if population < Settings.REACTION_MIN_PEOPLE:
		return
	var kind := String(letter.get("kind", ""))
	var company := String(letter.get("company", ""))
	var key := ""
	if Settings.PROJECTS.has(kind) and not yes:
		if population >= Settings.JOBS_START_POP and unemployment() > Settings.JOBS_SLACK:
			key = "no_jobs"
		elif kind in ["data_centre", "ai_data_centre", "chip_factory", "launch_site"]:
			key = "no_relief"
		else:
			key = "no_shrug"
	elif kind == "more_power":
		key = "power_yes" if yes else "power_no"
	elif kind == "musk_threat":
		key = "musk_gave_in" if yes else "musk_stood_firm"
	if key != "":
		var effect: float = Settings.REACTIONS.get(key, 0.0)
		_add_reaction(key, effect, -1, population, "", company)


func _add_reaction(key: String, effect: float, tile: int, people: int, what: String, company: String) -> int:
	reaction_count += 1
	var seed := absi(hash("%s %d %d" % [key, tile, month + reaction_count]))
	reactions.append({"id": reaction_count, "key": key, "month": month, "tile": tile, "effect": effect,
		"headline": Residents.headline(key, what, company), "about": Residents.about(key, what, company),
		"quotes": Residents.quotes(key, seed, what, company), "people": people})
	while reactions.size() > Settings.REACTION_LOG_MAX:
		reactions.pop_front()
	new_reactions.append(reaction_count)
	_refresh_decisions()
	return reaction_count


func drop_reaction(id: int) -> void:
	# Undo took the building away again, so nobody said anything after all.
	for k: int in reactions.size():
		if int(reactions[k]["id"]) == id:
			reactions.remove_at(k)
			break
	new_reactions.erase(id)
	_refresh_decisions()


func reaction_by_id(id: int) -> Dictionary:
	for r: Dictionary in reactions:
		if int(r["id"]) == id:
			return r
	return {}


func reaction_now(r: Dictionary) -> float:
	# What a reaction still does to happiness, in appeal points: all of it at
	# first, fading to nothing over REACTION_MONTHS.
	var age := month - int(r["month"])
	if age >= Settings.REACTION_MONTHS or age < 0:
		return 0.0
	return float(r["effect"]) * (1.0 - float(age) / Settings.REACTION_MONTHS)


func decisions_feeling() -> float:
	var total := 0.0
	for r: Dictionary in reactions:
		total += reaction_now(r)
	return clampf(total, -Settings.REACTION_MAX, Settings.REACTION_MAX)


func worst_reaction() -> Dictionary:
	# The reaction still costing the most happiness ({} if none does).
	var worst := {}
	var low := 0.0
	for r: Dictionary in reactions:
		var v := reaction_now(r)
		if v < low:
			low = v
			worst = r
	return worst


func _refresh_decisions() -> void:
	# A reaction changes happiness straight away, not only next month.
	if happiness_parts.is_empty():
		return
	happiness_parts["decisions"] = decisions_feeling()
	happiness = (clampf(1.0 + _sum_parts(happiness_parts.keys()), -1.0, 2.0) + 1.0) / 3.0


func local_view(letter: Dictionary) -> String:
	# What locals would make of saying yes, for the letter card ("" if nothing to say).
	var kind := String(letter.get("kind", ""))
	var lines: Array[String] = []
	var out_of_work := population >= Settings.JOBS_START_POP and unemployment() > Settings.JOBS_SLACK
	if Settings.PROJECTS.has(kind):
		var near := _people_near_tech_zone()
		match kind:
			"data_centre", "ai_data_centre":
				lines.append("neighbours dread the hum")
				var small: Dictionary = (Settings.PROJECTS[kind]["scales"] as Array)[0]
				if power_supply - power_used < int(small["power"]):
					lines[0] += ", and power is tight, so bills would rise"
			"chip_factory":
				lines.append("neighbours will object to the fumes")
			"launch_site":
				lines.append("anyone near the coast will hear every launch")
			"gigafactory":
				lines.append("people like the jobs but not the lorries")
			"campus":
				lines.append("renters fear prices going up" if housing_shortage() > 0.0 else "most like the jobs; renters worry about prices")
		if out_of_work:
			lines.append("with people out of work, saying no would be unpopular")
		var text := "What locals think:"
		for line: String in lines:
			text += " %s%s." % [line.left(1).to_upper(), line.substr(1)]
		if near >= Settings.REACTION_MIN_PEOPLE:
			text += " About %d people live close to your Tech zone." % near
		return text
	match kind:
		"more_power":
			return "What locals think: more power for the robots means higher bills for them. Saying no pleases them."
		"musk_threat":
			return "What locals think: giving in would look unfair. Standing firm pleases them."
		"takeover":
			return "What locals think: the halls' neighbours will hear the hum again."
	return ""


func _people_near_tech_zone() -> int:
	var zone: Array[int] = []
	for i in w * h:
		if district[i] == Settings.TECH_ZONE and water[i] == 0:
			zone.append(i)
	if zone.size() > 2000:
		return 0      # (a huge zone: not worth the count)
	return people_near(zone, Settings.REACTION_RADIUS)


func unemployment() -> float:
	# Share of workers without a job, 0 to 1.
	var workers := population * Settings.WORKER_SHARE
	if workers <= 0.0:
		return 0.0
	return clampf((workers - jobs()) / workers, 0.0, 1.0)


func happiness_word() -> String:
	# 50% is where people stop moving in; below 33% they start to leave.
	if happiness >= 0.8:
		return "delighted"
	if happiness >= 0.6:
		return "happy"
	if happiness >= 0.5:
		return "content"
	if happiness >= 1.0 / 3.0:
		return "unhappy, few want to move in"
	return "angry, people are leaving"


func complaint_keys(count: int = 2, business_only: bool = false) -> Array[String]:
	# The biggest things dragging happiness down, worst first (part names, see
	# COMPLAINTS). Only things that cost at least Settings.COMPLAINT_SIZE count.
	var found: Array[String] = []
	for key: String in happiness_parts:
		if business_only and not BUSINESS_PARTS.has(key):
			continue
		var v: float = happiness_parts[key]
		if v <= -Settings.COMPLAINT_SIZE and COMPLAINTS.has(key):
			found.append(key)
	found.sort_custom(func(a: String, b: String) -> bool:
		return float(happiness_parts[a]) < float(happiness_parts[b]))
	var top: Array[String] = []
	for key: String in found:
		if top.size() >= count:
			break
		top.append(key)
	return top


func unhappy_reasons(count: int = 2) -> Array[String]:
	# The top complaints in plain words, worst first, e.g. ["not enough jobs"].
	# Empty when nothing much is wrong.
	var words: Array[String] = []
	for key: String in complaint_keys(count):
		words.append(complaint_text(key))
	return words


func complaint_text(key: String) -> String:
	var entry: Array = COMPLAINTS.get(key, ["", ""])
	var text: String = entry[0]
	if key == "decisions":
		var worst := worst_reaction()
		if not worst.is_empty():
			text += ", like %s" % String(worst.get("about", ""))
	return text


func complaint_fix(key: String) -> String:
	# What the player can do about a complaint, in plain words.
	var entry: Array = COMPLAINTS.get(key, ["", ""])
	var text: String = entry[1]
	return text


func services_expected() -> float:
	# A village doesn't expect much; a town expects good cover.
	return clampf(float(population) / Settings.SERVICES_EXPECTED_POP, 0.0, 0.7)


func services_feeling() -> float:
	# Above 0 when services are better than people expect, below when worse.
	return (service_score - services_expected()) * Settings.SERVICES_EFFECT


func local_service(i: int) -> float:
	# Average cover of the four services at one plot, 0 to 1.
	_update_coverage()
	var total := 0.0
	for s in 4:
		total += coverage[s * w * h + i]
	return total / 4.0


func _measure_services() -> void:
	# How well the town's homes are covered, weighted by how many live in each.
	var people := 0
	var covered_total := 0.0
	for i in w * h:
		if tiles[i] == Tile.HOMES and levels[i] > 0:
			var n := units(i)
			people += n
			covered_total += n * local_service(i)
	service_score = covered_total / people if people > 0 else 0.0


func _update_demand() -> void:
	_measure_services()
	_measure_happiness()
	var a := appeal()
	var workers := population * Settings.WORKER_SHARE
	var spare_jobs := jobs() - workers          # below 0 = people out of work
	# Homes: people from the region who'd like to move here (more for a bigger,
	# happier town), plus people coming for spare jobs (or put off by unemployment).
	var homes := (Settings.TOWN_PULL + population * Settings.REGION_GROWTH) * a \
		+ spare_jobs * Settings.JOB_PULL + students() * Settings.STUDENT_HOMES
	# Shops follow residents; offices and industry employ the workers they don't.
	# (Visitors' shopping is extra: it adds jobs for more residents to come for,
	# and takes nothing from offices or industry.)
	var shop_target := population * Settings.SHOP_JOBS_PER_PERSON
	var local_shops := shop_target
	demand[Tile.HOMES] = homes
	# Railway stations bring visitors (shop demand); harbours bring trade (industry).
	var stations := mini(_working_count(Tile.STATION), 2)
	var visitors: float = info(Tile.STATION).get("visitors", 0.0) * stations
	var port_jobs: int = info(Tile.HARBOUR).get("port_jobs", 0)
	var trade := port_jobs * _working_count(Tile.HARBOUR)
	# Landmarks bring tourists (more of them with an airport to fly in to).
	visitors += (tourism + project_tourism()) * (Settings.AIRPORT_TOURISM if airports_open > 0 else 1.0)
	# An airport brings visitors, business and freight.
	var office_boost := 1.0
	if airports_open > 0:
		visitors += Settings.AIRPORT_VISITORS
		office_boost += Settings.AIRPORT_OFFICE_BOOST
		trade += Settings.AIRPORT_FREIGHT
	visitor_share = Settings.VISITOR_SHOP_MAX * (1.0 - exp(-visitors / Settings.VISITOR_SHOP_MAX))
	shop_target += population * visitor_share
	var b := business_appeal()
	demand[Tile.SHOPS] = _business_demand(shop_target - shop_jobs, shop_jobs, b)
	# Offices: a share of the workers who aren't in shops (see office_share). Only
	# offices that are built take workers from industry, so a town with no office
	# zone runs exactly as before.
	var office_target := maxf(workers - local_shops, 0.0) * minf(office_share() * office_boost, Settings.OFFICE_SHARE_CAP)
	# A Tech zone's tax break brings firms from outside, on top (see tech_incoming):
	# their jobs don't take the town's workers from industry; they bring people in.
	var incoming := tech_incoming()
	var tech_offices: float = incoming[Tile.OFFICES]
	var tech_industry: float = incoming[Tile.INDUSTRY]
	demand[Tile.OFFICES] = _business_demand(office_target + tech_offices - office_jobs, office_jobs, b)
	var local_offices := maxf(office_jobs - tech_offices, 0.0)
	demand[Tile.INDUSTRY] = _business_demand(workers - local_shops - local_offices - industry_jobs + trade + tech_industry,
		industry_jobs, b)


func demand_room() -> Dictionary:
	# Room left on zoned plots, by density: residents (homes) or jobs each zone's
	# plots could still take if they all grew to their full height.
	# {tile: [low, medium, high]}
	var out := {Tile.HOMES: [0, 0, 0], Tile.SHOPS: [0, 0, 0], Tile.OFFICES: [0, 0, 0], Tile.INDUSTRY: [0, 0, 0]}
	var startup_plots := _startup_tiles()      # (they grow by themselves)
	for i in w * h:
		var t: int = tiles[i]
		if not out.has(t) or abandoned[i] == 1 or startup_plots.has(i):
			continue
		var extra := units_at_stage(t, stage_at(i, level_cap(i))) - units(i)
		if extra > 0:
			var d: int = 0 if t == Tile.INDUSTRY else density[i]
			out[t][d] = int(out[t][d]) + extra
	return out


func plot_holds(t: int, d: int) -> int:
	# What one plot of a zone holds at a density's full height (no district).
	if t == Tile.INDUSTRY:
		return units_at_stage(t, 3)
	return units_at_stage(t, Settings.DENSITY_START[d] + Settings.DENSITY_MAX_LEVEL[d])


func office_share() -> float:
	# The share of non-shop workers who want office work: none in a village, up
	# to OFFICE_SHARE_MAX in a city, and less where homes have no school nearby.
	var size := clampf(float(population - Settings.OFFICE_START_POP)
		/ float(Settings.OFFICE_FULL_POP - Settings.OFFICE_START_POP), 0.0, 1.0)
	var share := Settings.OFFICE_SHARE_MAX * size * lerpf(1.0 - Settings.OFFICE_SCHOOL_SHARE, 1.0, schooled_share())
	# Tech workers all want office work (on top, as a share of the workers).
	var workers := population * Settings.WORKER_SHARE
	if workers > 0.0:
		share += tech_workers() / workers
	return minf(share, Settings.OFFICE_SHARE_CAP)


func schooled_share() -> float:
	# 0-1: the share of residents with a school nearby.
	_update_coverage()
	var people := 0
	var schooled := 0
	for i in w * h:
		if tiles[i] == Tile.HOMES and levels[i] > 0:
			var n := units(i)
			people += n
			if covered(Service.SCHOOL, i):
				schooled += n
	return float(schooled) / people if people > 0 else 0.0


func _office_wait() -> String:
	# Why offices aren't wanted yet, in plain English.
	if population < Settings.OFFICE_START_POP:
		return "waiting, offices need a town of %d people" % Settings.OFFICE_START_POP
	if schooled_share() < 0.5:
		return "waiting, the town needs more office workers first (schools near homes bring them)"
	return "waiting, the town needs more office workers first (more residents)"


func _business_demand(gap: float, jobs_now: int, a: float) -> float:
	# Businesses expand into a gap only as keenly as taxes allow; with very high
	# taxes they start closing down.
	var d := gap * clampf(a, 0.0, 1.5) if gap > 0.0 else gap
	if a < 0.0:
		d += a * jobs_now * 0.2
	return d


func tax_word() -> String:
	# How the tax rate is going down, for the HUD. Only the town-wide things
	# (taxes, services, leisure, rubbish), so jobs or power cuts don't show up as
	# a tax problem; the happiness line covers those.
	var a := business_appeal()
	var high := tax_rate > Settings.DEFAULT_TAX_RATE + 0.005
	if a >= 1.3:
		return "attracting people"
	if a >= 0.7:
		return "worth it for the services" if high else "about right"
	if a >= 0.3:
		return "putting people off"
	if a >= 0.0:
		return "stopping growth"
	return "people are leaving" if not high else "people are leaving (high taxes, poor services)"


func services_built() -> int:
	# How many police, fire, school and hospital buildings the town has.
	var total := 0
	for n in services:
		total += int(n)
	return total


func services_needed() -> bool:
	# The town is big enough for missing services to matter (fires, or police).
	return population >= mini(Settings.FIRE_START_POP, Settings.POLICE_NEEDED_POP)


func services_word() -> String:
	# Honest words first for the cases the cover % can't explain; otherwise how
	# cover compares with what residents expect (the same gap services_feeling uses).
	if services_built() == 0:
		return "none yet" if services_needed() else "not needed yet"
	if population == 0:
		return "not needed yet"
	if service_score < 0.005:
		return "not reaching homes"
	var gap := service_score - services_expected()
	if gap >= 0.15:
		return "excellent"
	if gap >= 0.0:
		return "good"
	if gap >= -0.25:
		return "patchy"
	return "poor"


func demand_bar(t: int) -> float:
	# Demand scaled to -1..1 for the on-screen bars (relative to the town's size,
	# so a big town needs a big demand to fill a bar).
	var size := float(population) * 0.5
	if t == Tile.SHOPS:
		size = shop_jobs
	elif t == Tile.OFFICES:
		size = office_jobs
	elif t == Tile.INDUSTRY:
		size = industry_jobs
	var scale := float(_capacity_per_level(t)) * 10.0 + size * 0.1
	return clampf(float(demand[t]) / scale, -1.0, 1.0)


func _capacity_per_level(t: int) -> int:
	# A typical step of growth (the first stage), used to scale demand and shortage.
	return units_at_stage(t, 1)


func date_text() -> String:
	return month_text(month)


func month_text(m: int) -> String:
	# "Mar 2028" for a month number (date_text is this month's).
	const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
		"Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%s %d" % [MONTHS[posmod(m, 12)], Settings.START_YEAR + floori(m / 12.0)]


# ------------------------------------------------------------- traffic
# A light model: no individual cars, just how many trips a day use each road tile.
#   1. Trip ends. Each home plot with a road sends its working residents to work
#      (TRAFFIC_WORK_TRIPS each) and everyone to the shops (TRAFFIC_SHOP_TRIPS);
#      a working station sends its visitors to the shops and a harbour its lorries
#      to the works. Homes near a bus depot or station make some trips by bus or
#      train instead. A plot's trips start and end at its nearest road tile.
#   2. Where they go. Shops and works are grouped into squares (at most
#      TRAFFIC_MAX_GROUPS). From each group the road network is flooded outwards
#      (steps along the roads). Each origin splits its trips between the groups by
#      size x 1 / (1 + (steps / reach)^2), so near places get most of them.
#   3. Which way. Every trip goes by a shortest way: flowing "downhill" in each
#      group's flood, split evenly wherever two ways are equally short (as water
#      drains), adding to every road tile it passes. Arriving trips are shared out
#      to the group's plots' own roads by their size.
# So spines between homes and jobs are busy, dead ends quiet, and a single link
# between two parts of town carries everything between them. Drivers don't yet
# avoid jams. Deterministic: no random numbers, everything in tile order.
#
# View only, for now: nothing here changes growth, happiness, land value or
# pollution. Hooks for later:
#   traffic_at(i)               car trips a day on map tile i (0 off the roads)
#   traffic_congestion_at(i)    trips / road capacity (1 = full)
#   traffic_band(i)             -1 not a road, 0 free-flowing, 1 busy, 2 heavy, 3 jammed
#   traffic_word(i), traffic_fix(i)   in words, for hover text ("quiet" below TRAFFIC_QUIET)
#   traffic_jammed_share()      0-1: share of the town's driving done in jams
#   traffic_trips, transit_trips   trips a day by car, and by bus or train instead
# Worked out when first asked for after anything changed (every month, after
# building or loading); never saved.

const TRAFFIC_WORDS := ["free-flowing", "busy", "heavy", "jammed"]


func traffic_map() -> PackedFloat32Array:
	_update_traffic()
	return traffic


func traffic_at(i: int) -> float:
	_update_traffic()
	return traffic[i]


func road_capacity(kind: int = 0) -> float:
	# Trips a day a road of this kind takes before it's full.
	var cap: float = Settings.ROAD_CAPACITIES[kind]
	return cap * _capacity_scale


func traffic_congestion_at(i: int) -> float:
	return traffic_at(i) / road_capacity(road_kind[i])


func traffic_band(i: int) -> int:
	if tiles[i] != Tile.ROAD:
		return -1
	return _band_of(traffic_congestion_at(i))


func _band_of(congestion: float) -> int:
	var band := 0
	for limit: float in Settings.TRAFFIC_BANDS:
		if congestion >= limit:
			band += 1
	return band


func traffic_word(i: int) -> String:
	# "quiet", "free-flowing", "busy", "heavy" or "jammed" ("" if not a road).
	var band := traffic_band(i)
	if band < 0:
		return ""
	if traffic_quiet(i):
		return "quiet"
	var word: String = TRAFFIC_WORDS[band]
	return word


func traffic_quiet(i: int) -> bool:
	# A free-flowing road with hardly any traffic (a dead end, a back street).
	return tiles[i] == Tile.ROAD and traffic_congestion_at(i) < Settings.TRAFFIC_QUIET


func traffic_fix(i: int) -> String:
	# Honest, general advice for a heavy or jammed road ("" when it's fine).
	if traffic_band(i) < 2:
		return ""
	if road_kind[i] == 0:
		return "make it an avenue, add parallel roads, or a bus depot nearby"
	if road_kind[i] == 1:
		return "add parallel roads, a motorway round the town, or a bus depot nearby"
	return "add parallel roads, or a bus depot nearby"


func traffic_jammed_share() -> float:
	_update_traffic()
	return jammed_share


func _update_traffic() -> void:
	if not _traffic_dirty:
		return
	_traffic_dirty = false
	var t0 := Time.get_ticks_usec()
	_update_road_distance()
	_update_coverage()
	_update_power()
	_build_road_graph()
	traffic.resize(w * h)
	traffic.fill(0.0)
	traffic_trips = 0
	transit_trips = 0
	jammed_share = 0.0
	var n := _road_tile.size()
	if n == 0:
		traffic_ms = (Time.get_ticks_usec() - t0) / 1000.0
		return

	# --- 1. Places to go: shops and works, grouped into squares.
	var plot_node := PackedInt32Array()     # every working shop or works plot: its road node...
	var plot_group := PackedInt32Array()    # ...its group...
	var plot_shop := PackedFloat32Array()   # ...its shop jobs (customers go by these)...
	var plot_works := PackedFloat32Array()  # ...its works jobs (the harbour's lorries go by these)...
	var plot_office := PackedFloat32Array() # ...and its office jobs
	var plot_tile := PackedInt32Array()
	for i: int in w * h:
		var t: int = tiles[i]
		if (t == Tile.SHOPS or t == Tile.INDUSTRY or t == Tile.OFFICES) and _access[i] >= 0 and _connected(i):
			var u := units(i)
			if u > 0:
				# (One entry per road the plot fronts, sharing its jobs.)
				var ways := _plot_roads(i)
				for a: int in ways:
					plot_node.append(a)
					plot_tile.append(i)
					plot_shop.append(float(u) / ways.size() if t == Tile.SHOPS else 0.0)
					plot_works.append(float(u) / ways.size() if t == Tile.INDUSTRY else 0.0)
					plot_office.append(float(u) / ways.size() if t == Tile.OFFICES else 0.0)
	var size: int = Settings.TRAFFIC_GROUP_TILES
	var group_of := {}
	while true:
		group_of.clear()
		for k: int in plot_tile.size():
			var key := (plot_tile[k] % w) / size * 4096 + (plot_tile[k] / w) / size
			if not group_of.has(key):
				group_of[key] = group_of.size()
		if group_of.size() <= Settings.TRAFFIC_MAX_GROUPS:
			break
		size *= 2
	var groups := group_of.size()
	plot_group.resize(plot_tile.size())
	var g_jobs := PackedFloat32Array()
	var g_shop := PackedFloat32Array()
	var g_works := PackedFloat32Array()
	g_jobs.resize(groups)
	g_shop.resize(groups)
	g_works.resize(groups)
	g_jobs.fill(0.0)
	g_shop.fill(0.0)
	g_works.fill(0.0)
	for k: int in plot_tile.size():
		var g: int = group_of[(plot_tile[k] % w) / size * 4096 + (plot_tile[k] / w) / size]
		plot_group[k] = g
		g_shop[g] += plot_shop[k]
		g_works[g] += plot_works[k]
		g_jobs[g] += plot_shop[k] + plot_works[k] + plot_office[k]

	# --- 2. Flood the roads from each group: the driving time to it from every road
	# node (a tile of avenue or motorway takes less time than a tile of road, so
	# drivers go round by the quick way). Each node's time is settled the first
	# time the flood touches it, as long as nodes are taken nearest first: one
	# queue per kind of road keeps each queue in order.
	var kinds: int = Settings.ROAD_STEPS.size()
	var kind_of := PackedInt32Array()
	var step_of := PackedInt32Array()
	kind_of.resize(n)
	step_of.resize(n)
	for v: int in n:
		kind_of[v] = road_kind[_road_tile[v]]
		step_of[v] = Settings.ROAD_STEPS[kind_of[v]]
	var road_step := float(Settings.ROAD_STEPS[0])
	var queue := PackedInt32Array()
	var q_head := PackedInt32Array()
	var q_tail := PackedInt32Array()
	queue.resize(kinds * n)
	q_head.resize(kinds)
	q_tail.resize(kinds)
	var dist := PackedInt32Array()
	var order := PackedInt32Array()
	var reached := PackedInt32Array()
	dist.resize(groups * n)
	dist.fill(-1)
	order.resize(groups * n)
	reached.resize(groups)
	var next := _road_next
	for g: int in groups:
		var base := g * n
		var tail := base
		for q: int in kinds:
			q_head[q] = q * n
			q_tail[q] = q * n
		for k: int in plot_node.size():
			if plot_group[k] == g and dist[base + plot_node[k]] < 0:
				dist[base + plot_node[k]] = 0
				queue[q_tail[0]] = plot_node[k]
				q_tail[0] += 1
		while true:
			var pick := -1
			var dv := 0x3fffffff
			for q: int in kinds:
				if q_head[q] < q_tail[q]:
					var dq := dist[base + queue[q_head[q]]]
					if dq < dv:
						dv = dq
						pick = q
			if pick < 0:
				break
			var v := queue[q_head[pick]]
			q_head[pick] += 1
			order[tail] = v
			tail += 1
			var e := v * 4
			for s: int in 4:
				var u := next[e + s]
				if u >= 0 and dist[base + u] < 0:
					dist[base + u] = dv + step_of[u]
					var lane := kind_of[u]
					queue[q_tail[lane]] = u
					q_tail[lane] += 1
		reached[g] = tail - base

	# --- 3. Trips from homes (and the station and harbour), split between the groups.
	var workers: float = population * Settings.WORKER_SHARE
	var employed := clampf(float(jobs()) / workers, 0.0, 1.0) if workers > 0.0 else 0.0
	var rail := _near_station()
	var work_from := PackedFloat32Array()   # per road node: car trips to work, to the shops, lorries
	var shop_from := PackedFloat32Array()
	var lorry_from := PackedFloat32Array()
	work_from.resize(n)
	shop_from.resize(n)
	lorry_from.resize(n)
	work_from.fill(0.0)
	shop_from.fill(0.0)
	lorry_from.fill(0.0)
	var by_transit := 0.0
	for i: int in w * h:
		var t: int = tiles[i]
		var a: int = _access[i]
		if a < 0:
			continue
		if t == Tile.HOMES:
			var people := units(i)
			if people <= 0 or not _connected(i):
				continue
			var work := people * Settings.WORKER_SHARE * employed * Settings.TRAFFIC_WORK_TRIPS
			var shop := people * Settings.TRAFFIC_SHOP_TRIPS
			var share := 0.0
			if _bus_cover[i] == 1:
				share += Settings.TRAFFIC_BUS_SHARE
			if rail[i] == 1:
				share += Settings.TRAFFIC_RAIL_SHARE
			by_transit += (work + shop) * share
			var ways := _plot_roads(i)       # (split between the roads the plot fronts)
			var part := (1.0 - share) / ways.size()
			for r: int in ways:
				work_from[r] += work * part
				shop_from[r] += shop * part
		elif t == Tile.STATION and building_working(i):
			var visitors: float = info(t).get("visitors", 0.0)
			shop_from[a] += population * visitors * Settings.TRAFFIC_VISITOR_TRIPS
		elif t == Tile.HARBOUR and building_working(i):
			var port: float = info(t).get("port_jobs", 0)
			lorry_from[a] += port * Settings.TRAFFIC_HARBOUR_LORRIES
		elif t == Tile.AIRPORT and _airport_terminals.has(i):
			shop_from[a] += population * Settings.AIRPORT_VISITORS * Settings.AIRPORT_TRIPS
			lorry_from[a] += Settings.AIRPORT_FREIGHT * Settings.TRAFFIC_HARBOUR_LORRIES
	transit_trips = roundi(by_transit)

	var flow := PackedFloat32Array()        # per group, per road node: trips setting off from there
	flow.resize(groups * n)
	flow.fill(0.0)
	var arrive_shop := PackedFloat32Array() # per group: trips arriving for its shops, its works
	var arrive_works := PackedFloat32Array()
	arrive_shop.resize(groups)
	arrive_works.resize(groups)
	arrive_shop.fill(0.0)
	arrive_works.fill(0.0)
	var pull_work := PackedFloat32Array()
	var pull_shop := PackedFloat32Array()
	var pull_lorry := PackedFloat32Array()
	pull_work.resize(groups)
	pull_shop.resize(groups)
	pull_lorry.resize(groups)
	var work_r2 := 1.0 / (Settings.TRAFFIC_WORK_REACH * Settings.TRAFFIC_WORK_REACH)
	var shop_r2 := 1.0 / (Settings.TRAFFIC_SHOP_REACH * Settings.TRAFFIC_SHOP_REACH)
	var lorry_r2 := 1.0 / (Settings.TRAFFIC_LORRY_REACH * Settings.TRAFFIC_LORRY_REACH)
	var cars := 0.0
	for v: int in n:
		var work := work_from[v]
		var shop := shop_from[v]
		var lorry := lorry_from[v]
		if work <= 0.0 and shop <= 0.0 and lorry <= 0.0:
			continue
		var sum_work := 0.0
		var sum_shop := 0.0
		var sum_lorry := 0.0
		for g: int in groups:
			var d := dist[g * n + v]
			if d < 0:
				pull_work[g] = 0.0
				pull_shop[g] = 0.0
				pull_lorry[g] = 0.0
				continue
			var ds := float(d) / road_step     # (in tiles of ordinary road)
			var d2 := ds * ds
			pull_work[g] = g_jobs[g] / (1.0 + d2 * work_r2)
			pull_shop[g] = g_shop[g] / (1.0 + d2 * shop_r2)
			pull_lorry[g] = g_works[g] / (1.0 + d2 * lorry_r2)
			sum_work += pull_work[g]
			sum_shop += pull_shop[g]
			sum_lorry += pull_lorry[g]
		# (Nowhere to go along the roads from here: those trips go out of town, off the map.)
		var kw := work / sum_work if sum_work > 0.0 else 0.0
		var ks := shop / sum_shop if sum_shop > 0.0 else 0.0
		var kl := lorry / sum_lorry if sum_lorry > 0.0 else 0.0
		for g: int in groups:
			var to_works := pull_work[g] * kw * g_works[g] / g_jobs[g] if g_jobs[g] > 0.0 else 0.0
			var to_shop := pull_work[g] * kw - to_works + pull_shop[g] * ks
			to_works += pull_lorry[g] * kl
			if to_shop + to_works > 0.0:
				flow[g * n + v] += to_shop + to_works
				arrive_shop[g] += to_shop
				arrive_works[g] += to_works
				cars += to_shop + to_works
	traffic_trips = roundi(cars)

	# --- 4. Each group's trips flow downhill to it, split evenly between equally short ways.
	var volume := PackedFloat32Array()
	volume.resize(n)
	volume.fill(0.0)
	for g: int in groups:
		var base := g * n
		for idx: int in range(base + reached[g] - 1, base - 1, -1):
			var v := order[idx]
			var f := flow[base + v]
			if f <= 0.0:
				continue
			var dv := dist[base + v]
			if dv == 0:
				continue                    # arrived (shared out to the plots below)
			volume[v] += f
			var e := v * 4
			var nearer := dv - step_of[v]
			var ways := 0
			for s: int in 4:
				var u := next[e + s]
				if u >= 0 and dist[base + u] == nearer:
					ways += 1
			var part := f / ways
			for s: int in 4:
				var u := next[e + s]
				if u >= 0 and dist[base + u] == nearer:
					flow[base + u] += part
	# Arrivals end on each plot's own road, shared by its size.
	for k: int in plot_node.size():
		var g := plot_group[k]
		var arriving := 0.0
		if g_shop[g] > 0.0:
			arriving += arrive_shop[g] * plot_shop[k] / g_shop[g]
		if g_works[g] > 0.0:
			arriving += arrive_works[g] * plot_works[k] / g_works[g]
		volume[plot_node[k]] += arriving

	var total := 0.0
	var jammed := 0.0
	var jam_level: float = Settings.TRAFFIC_BANDS[Settings.TRAFFIC_BANDS.size() - 1]
	for v: int in n:
		traffic[_road_tile[v]] = volume[v]
		total += volume[v]
		if volume[v] >= road_capacity(kind_of[v]) * jam_level:
			jammed += volume[v]
	jammed_share = jammed / total if total > 0.0 else 0.0
	traffic_ms = (Time.get_ticks_usec() - t0) / 1000.0


func _plot_roads(i: int) -> PackedInt32Array:
	# The road nodes a plot's trips use: every road beside it, or else its nearest road.
	var out := PackedInt32Array()
	var x := i % w
	if x < w - 1 and is_street(i + 1):
		out.append(_road_node[i + 1])
	if x > 0 and is_street(i - 1):
		out.append(_road_node[i - 1])
	if i < w * (h - 1) and is_street(i + w):
		out.append(_road_node[i + w])
	if i >= w and is_street(i - w):
		out.append(_road_node[i - w])
	if out.is_empty() and _access[i] >= 0:
		out.append(_access[i])
	return out


func _near_station() -> PackedByteArray:
	# 1 = within SKYSCRAPER_TRANSIT tiles of a working railway station.
	var near := PackedByteArray()
	near.resize(w * h)
	near.fill(0)
	var r: int = Settings.SKYSCRAPER_TRANSIT
	for i: int in w * h:
		if tiles[i] != Tile.STATION or not building_working(i):
			continue
		var cx := i % w
		var cy := i / w
		for y: int in range(maxi(cy - r, 0), mini(cy + r, h - 1) + 1):
			for x: int in range(maxi(cx - r, 0), mini(cx + r, w - 1) + 1):
				if (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r:
					near[y * w + x] = 1
	return near


func _build_road_graph() -> void:
	# Road tiles as a network (each joined to the roads beside it), and for every
	# tile the nearest road tile within reach (ties go to the first found, in tile order).
	if _graph_version == layout_version and _access.size() == w * h:
		return
	_graph_version = layout_version
	_road_node.resize(w * h)
	_road_node.fill(-1)
	_road_tile.clear()
	for i: int in w * h:
		if tiles[i] == Tile.ROAD:
			_road_node[i] = _road_tile.size()
			_road_tile.append(i)
	var n := _road_tile.size()
	_road_next.resize(n * 4)
	_road_next.fill(-1)
	for v: int in n:
		var i := _road_tile[v]
		var x := i % w
		if x < w - 1:
			_road_next[v * 4] = _road_node[i + 1]
		if x > 0:
			_road_next[v * 4 + 1] = _road_node[i - 1]
		if i < w * (h - 1):
			_road_next[v * 4 + 2] = _road_node[i + w]
		if i >= w:
			_road_next[v * 4 + 3] = _road_node[i - w]
	_access.resize(w * h)
	_access.fill(-1)
	var steps := PackedByteArray()
	steps.resize(w * h)
	steps.fill(255)
	var queue := PackedInt32Array()
	queue.resize(w * h)
	var tail := 0
	for v: int in n:
		var i := _road_tile[v]
		_access[i] = v
		if road_kind[i] == Settings.MOTORWAY:
			continue                         # (nothing opens onto a motorway)
		steps[i] = 0
		queue[tail] = i
		tail += 1
	var head := 0
	while head < tail:
		var i := queue[head]
		head += 1
		var d := steps[i] + 1
		if d > Settings.ROAD_REACH + 1:      # (one further for plots reached by bus)
			continue
		var x := i % w
		for k: int in [i + 1 if x < w - 1 else -1, i - 1 if x > 0 else -1, i + w if i < w * (h - 1) else -1,
				i - w if i >= w else -1]:
			if k >= 0 and steps[k] == 255 and tiles[k] != Tile.ROAD:
				steps[k] = d
				_access[k] = _access[i]
				queue[tail] = k
				tail += 1


# ------------------------------------------------------------- road reach

func _update_road_distance() -> void:
	# Spread outwards from every road tile, counting steps (up to ROAD_REACH).
	if not _roads_dirty:
		return
	_roads_dirty = false
	_road_dist.resize(w * h)
	_road_dist.fill(255)
	var queue: Array[int] = []
	for i in w * h:
		if is_street(i):                      # (plots can't open onto a motorway)
			_road_dist[i] = 0
			queue.append(i)
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		var d := _road_dist[i]
		if d >= Settings.ROAD_REACH + 1:      # one further, for bus routes
			continue
		var x := i % w
		if x > 0:
			_reach(i - 1, d + 1, queue)
		if x < w - 1:
			_reach(i + 1, d + 1, queue)
		if i >= w:
			_reach(i - w, d + 1, queue)
		if i < w * (h - 1):
			_reach(i + w, d + 1, queue)


func _reach(n: int, d: int, queue: Array[int]) -> void:
	if _road_dist[n] > d:
		_road_dist[n] = d
		queue.append(n)


# ------------------------------------------------------------- save / load

func to_save() -> Dictionary:
	return {
		"money": money,
		"difficulty": difficulty,
		"debt": debt,
		"debt_peak": debt_peak,
		"month": month,
		"tax_rate": tax_rate,
		"tech_tax_rate": tech_tax_rate,
		"tech_share": tech_share,
		"letters": letters.duplicate(true),
		"startups": startups.duplicate(true),
		"letter_log": letter_log.duplicate(true),
		"reactions": reactions.duplicate(true),
		"reaction_count": reaction_count,
		"golden_gate": golden_gate.duplicate(),
		"reclaimed": _reclaimed_list(),
		"blocks": _block_list(),
		"arcology_fill": arcology_fill,
		"empty_sites": empty_sites.duplicate(true),
		"deals": deals.duplicate(true),
		"investor_appetite": investor_appetite,
		"letter_count": letter_count,
		"tiles": Array(tiles),
		"levels": Array(levels),
		"density": Array(density),
		"district": Array(district),
		"road_kind": Array(road_kind),
		"decline": Array(decline),
		"abandoned": Array(abandoned),
		"funding": funding.duplicate(),
		# Last month's budget, so a loaded city shows its balance straight away.
		"last_income": last_income,
		"last_upkeep": last_upkeep,
		"last_loan": last_loan,
		"last_interest": last_interest,
	}


func _reclaimed_list() -> Array:
	var out: Array = []
	for i in reclaimed.size():
		if reclaimed[i] == 1:
			out.append(i)
	return out


func from_save(data: Dictionary) -> void:
	_height_tier_seen = -1
	blocks.fill(-1)
	arcology_fill = clampf(float(data.get("arcology_fill", 0.0)), 0.0, 1.0)
	_pending_blocks = data.get("blocks", [])     # (set once the tiles are in: _restore_blocks)
	_restore_coast(data.get("reclaimed", []))     # (before the tiles: they check the water)
	var saved_tiles: Array = data.get("tiles", [])
	var saved_levels: Array = data.get("levels", [])
	tiles.fill(Tile.EMPTY)
	levels.fill(0)
	for i in mini(saved_tiles.size(), tiles.size()):
		var t: int = int(saved_tiles[i])
		tiles[i] = t if t >= Tile.EMPTY and t <= LAST_TILE and (water[i] == 0 or t == Tile.ROAD or t == Tile.ALCATRAZ) \
			else Tile.EMPTY   # (roads on water are bridges; Alcatraz is out on the water)
	for i in mini(saved_levels.size(), levels.size()):
		levels[i] = clampi(int(saved_levels[i]), 0, 8) if is_zone(tiles[i]) else 0
	var saved_district: Array = data.get("district", [])
	district.fill(0)
	road_kind.fill(0)
	for i in mini(saved_district.size(), district.size()):
		district[i] = clampi(int(saved_district[i]), 0, Settings.DISTRICT_NAMES.size() - 1)
	# Kinds of road (saves from before avenues and motorways: all ordinary roads).
	var saved_roads: Array = data.get("road_kind", [])
	road_kind.fill(0)
	for i in mini(saved_roads.size(), road_kind.size()):
		if tiles[i] == Tile.ROAD:
			road_kind[i] = clampi(int(saved_roads[i]), 0, Settings.ROAD_NAMES.size() - 1)
	var saved_density: Array = data.get("density", [])
	if saved_density.size() == density.size():
		for i in density.size():
			density[i] = clampi(int(saved_density[i]), 0, 2) if is_zone(tiles[i]) else 1
			levels[i] = mini(levels[i], max_level(i)) if is_zone(tiles[i]) else 0
	else:
		# A save from before density zoning: pick the density that matches what's built.
		for i in density.size():
			var old: int = levels[i]
			density[i] = 1
			if tiles[i] == Tile.HOMES or tiles[i] == Tile.SHOPS:   # (offices came long after)
				if old >= 1 and old <= 2:
					density[i] = 0                    # villas / small shops: low
				elif old >= 5:
					density[i] = 2                    # modern flats, towers: high
				var start: int = Settings.DENSITY_START[density[i]]
				levels[i] = maxi(old - start, 1) if old > 0 else 0
	# Abandoned buildings and decline (saves from before them have none).
	var saved_decline: Array = data.get("decline", [])
	var saved_abandoned: Array = data.get("abandoned", [])
	decline.fill(0)
	abandoned.fill(0)
	for i in mini(saved_decline.size(), decline.size()):
		if is_zone(tiles[i]) and levels[i] > 0:
			decline[i] = clampi(int(saved_decline[i]), 0, 255)
	for i in mini(saved_abandoned.size(), abandoned.size()):
		if is_zone(tiles[i]) and levels[i] > 0 and int(saved_abandoned[i]) == 1:
			abandoned[i] = 1
			decline[i] = 0
	# Saves from before difficulty and loans load as Normal (running costs x1, as
	# they always were) with nothing owed; their money is left exactly as saved.
	difficulty = clampi(int(data.get("difficulty", Settings.DEFAULT_DIFFICULTY)), 0, Settings.DIFFICULTIES.size() - 1)
	money = int(data.get("money", start_money(difficulty)))
	debt = maxi(int(data.get("debt", 0)), 0)
	debt_peak = maxi(int(data.get("debt_peak", debt)), debt) if debt > 0 else 0
	last_income = int(data.get("last_income", 0))     # (older saves: no balance until a month has passed)
	last_upkeep = int(data.get("last_upkeep", 0))
	last_loan = int(data.get("last_loan", 0))
	last_interest = int(data.get("last_interest", 0))
	month = int(data.get("month", 0))
	tax_rate = float(data.get("tax_rate", Settings.DEFAULT_TAX_RATE))
	tech_tax_rate = clampf(float(data.get("tech_tax_rate", tax_rate)), 0.0, Settings.MAX_TAX_RATE)   # (older saves: the town's rate)
	last_tech_relief = 0
	tech_share = float(data.get("tech_share", -1.0))   # (older saves: worked out afresh)
	_load_letters(data)
	var saved_funding: Array = data.get("funding", [])
	for s in 4:
		funding[s] = clampf(float(saved_funding[s]), 0.0, Settings.MAX_FUNDING) \
			if s < saved_funding.size() else 1.0
	grew.clear()
	shrank.clear()
	abandoned_now.clear()
	burned.clear()
	_roads_dirty = true
	_power_dirty = true
	_value_dirty = true
	_coverage_dirty = true
	_traffic_dirty = true             # (traffic isn't saved: it's worked out again from the town)
	layout_version += 1
	_restore_blocks()
	recount()
