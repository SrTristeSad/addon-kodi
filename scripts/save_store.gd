extends RefCounted
## Local, versioned saves. Variant serialization preserves integer IDs and vectors.
## Only plain data is serialized; scene nodes and object deserialization are excluded.
const MAGIC = 0x47435331
const VERSION = 20
const MAX_BYTES = 32 * 1024 * 1024
const NUMBER = -1
const PATHS = {"manual": "user://genesis_manual.gcs", "auto": "user://genesis_auto.gcs"}
const HUMAN_FIELDS = {"id": TYPE_INT, "name": TYPE_STRING, "female": TYPE_BOOL, "variant": TYPE_STRING,
	"child": TYPE_BOOL, "born": TYPE_INT, "parents": TYPE_ARRAY, "food": NUMBER, "water": NUMBER,
	"rest": NUMBER, "health": NUMBER, "path": TYPE_ARRAY, "target": TYPE_STRING, "partner": TYPE_INT,
	"bond": NUMBER, "job": TYPE_STRING, "task": TYPE_STRING, "site": TYPE_VECTOR2I,
	"destination": TYPE_VECTOR2I, "work_hours": TYPE_INT, "cargo_kind": TYPE_STRING, "cargo_amount": NUMBER,
	"preference": TYPE_STRING, "genes": TYPE_DICTIONARY, "life_years": NUMBER, "gestation": TYPE_INT,
	"father_id": TYPE_INT, "recovery_until": TYPE_INT, "affinity": TYPE_DICTIONARY, "stage": TYPE_STRING,
	"children": TYPE_ARRAY, "couples": TYPE_ARRAY, "generation": TYPE_INT, "position": TYPE_VECTOR3, "yaw": NUMBER,
	"suit_air": NUMBER, "exposure": NUMBER, "illness": NUMBER, "injury": NUMBER, "prenatal_for": TYPE_INT, "care_retry": TYPE_INT,
	"mood": NUMBER, "education": NUMBER, "temperament": TYPE_STRING, "aptitude": TYPE_STRING, "skills": TYPE_DICTIONARY, "social": TYPE_DICTIONARY, "guard_gear": TYPE_BOOL, "guard_xp": NUMBER, "region": TYPE_STRING}
const ROBOT_FIELDS = {"id": TYPE_INT, "name": TYPE_STRING, "robot": TYPE_BOOL, "battery": NUMBER, "health": NUMBER,
	"child": TYPE_BOOL, "job": TYPE_STRING, "task": TYPE_STRING, "site": TYPE_VECTOR2I, "destination": TYPE_VECTOR2I,
	"path": TYPE_ARRAY, "target": TYPE_STRING, "work_hours": TYPE_INT, "cargo_kind": TYPE_STRING, "cargo_amount": NUMBER,
	"preference": TYPE_STRING, "position": TYPE_VECTOR3, "yaw": NUMBER}
const ANIMAL_FIELDS = {"id": TYPE_INT, "species": TYPE_STRING, "female": TYPE_BOOL, "born": TYPE_INT,
	"health": NUMBER, "food": NUMBER, "state": TYPE_STRING, "goal": TYPE_VECTOR3, "path": TYPE_ARRAY,
	"target_id": TYPE_INT, "plant": TYPE_VECTOR2I, "anchor": TYPE_VECTOR2I, "last_birth": TYPE_INT,
	"due": TYPE_INT, "trust": TYPE_INT, "domestic": TYPE_BOOL, "last_feed": TYPE_INT,
	"eggs": TYPE_INT, "last_egg": TYPE_INT, "mother": TYPE_INT, "position": TYPE_VECTOR3, "yaw": NUMBER}
const RECORD_FIELDS = {"id": TYPE_INT, "name": TYPE_STRING, "female": TYPE_BOOL, "variant": TYPE_STRING,
	"genes": TYPE_DICTIONARY, "born": TYPE_INT, "parents": TYPE_ARRAY, "children": TYPE_ARRAY,
	"couples": TYPE_ARRAY, "generation": TYPE_INT, "death_hour": TYPE_INT, "cause": TYPE_STRING}
var colony

func attach(owner: Node3D):
	colony = owner

func snapshot() -> Dictionary:
	var buildings = {}
	for p in colony.buildings:
		buildings[p] = colony.buildings[p].kind
	var deposits = {}
	for p in colony.deposits:
		deposits[p] = colony.deposits[p].amount
	var plants = {}
	for p in colony.ecology.plants:
		var patch = colony.ecology.plants[p]
		plants[p] = {"biomass": patch.biomass, "model": patch.model, "yaw": patch.node.rotation.y}
	var people = []
	for u in colony.units + colony.settlements.residents:
		var data = u.duplicate(true)
		data.erase("node")
		data.erase("cargo_node")
		data.position = u.node.position
		data.yaw = u.node.rotation.y
		people.append(data)
	var robots = []
	for u in colony.robots.actors:
		var data = u.duplicate(true)
		data.erase("node")
		data.erase("cargo_node")
		data.position = u.node.position
		data.yaw = u.node.rotation.y
		robots.append(data)
	var animals = []
	for a in colony.fauna:
		var data = a.duplicate(true)
		data.erase("node")
		data.position = a.node.position
		data.yaw = a.node.rotation.y
		animals.append(data)
	return {"version": VERSION, "seed": colony.seed_value, "relief": colony.relief_enabled, "rng_state": colony.rng.state,
		"hour": colony.hour, "clock": colony.clock, "next_id": colony.next_id,
		"power": colony.power, "demand": colony.demand, "stocks": colony.stocks.duplicate(true),
		"construction": colony.construction.orders.duplicate(true),
		"ground_transport": colony.ground_transport.vehicles.duplicate(true),
		"landworks": {"graded": colony.landworks.graded.duplicate(), "roads": colony.landworks.roads.duplicate()},
		"terrain": colony.terrain_props.duplicate(true), "buildings": buildings, "deposits": deposits,
		"technology": colony.technology.state.duplicate(true), "trade": colony.trade.state.duplicate(true), "exploration": colony.exploration.state.duplicate(true), "settlements": colony.settlements.state.duplicate(true),
		"people": people, "plants": plants, "animals": animals, "robots": robots,
		"population": {"records": colony.population.records.duplicate(true), "births": colony.population.births,
			"deaths": colony.population.deaths, "history": colony.population.family_history.duplicate(true)},
		"labor": {"delivered": colony.labor.delivered.duplicate(true), "oxygen_generated": colony.labor.oxygen_generated},
		"ecology": {"next_id": colony.ecology.next_id, "births": colony.ecology.births, "deaths": colony.ecology.deaths,
			"hunts": colony.ecology.hunts, "eggs_collected": colony.ecology.eggs_collected},
		"camera": colony.region_view.camera_state(),
		"events": colony.events.duplicate(true), "autosave": colony.autosave_enabled}

func is_number(value) -> bool:
	return typeof(value) in [TYPE_FLOAT, TYPE_INT] and is_finite(float(value))

func shape(value, fields: Dictionary) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	for key in fields:
		if not value.has(key):
			return false
		if fields[key] == NUMBER:
			if not is_number(value[key]):
				return false
		elif typeof(value[key]) != fields[key]:
			return false
	return true

func cell(value) -> bool:
	return typeof(value) == TYPE_VECTOR2I and colony.grid.region.has_point(value)

func position(value) -> bool:
	return typeof(value) == TYPE_VECTOR3 and value.is_finite() and absf(value.x) <= 50 and absf(value.z) <= 50 and absf(value.y) <= 5

func genes_valid(genes) -> bool:
	if not shape(genes, {"height": NUMBER, "metabolism": NUMBER, "resilience": NUMBER, "sociability": NUMBER}):
		return false
	for gene_key in colony.population.TRAITS:
		var bounds = colony.population.TRAIT_BOUNDS[gene_key]
		if genes[gene_key] < bounds.x - 0.00001 or genes[gene_key] > bounds.y + 0.00001:
			return false
	return true

func ids_valid(ids: Array, records: Dictionary) -> bool:
	for id in ids:
		if typeof(id) != TYPE_INT or not records.has(id):
			return false
	return true

func nonnegative(value: Dictionary) -> bool:
	for item in value.values():
		if not is_number(item) or item < 0:
			return false
	return true

func upgrade_legacy(s):
	if typeof(s) != TYPE_DICTIONARY or s.get("version", -1) not in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19]:
		return s
	var migrated = s.duplicate(true)
	if migrated.version == 1:
		migrated.technology = colony.technology.fresh_state()
		if typeof(migrated.get("stocks")) == TYPE_DICTIONARY:
			migrated.stocks.components = 0.0
		if typeof(migrated.get("labor")) == TYPE_DICTIONARY and typeof(migrated.labor.get("delivered")) == TYPE_DICTIONARY:
			migrated.labor.delivered.components = 0.0
	if migrated.version <= 4:
		migrated.robots = []
	if migrated.version <= 5:
		if typeof(migrated.get("stocks")) == TYPE_DICTIONARY:
			migrated.stocks.medicine = 4.0
		if typeof(migrated.get("people")) == TYPE_ARRAY:
			for u in migrated.people:
				if typeof(u) == TYPE_DICTIONARY:
					colony.medicine.init_unit(u)
	if migrated.version <= 6:
		var legacy_hour = migrated.get("hour", 0)
		migrated.trade = colony.trade.fresh_state(maxi(0, legacy_hour) if typeof(legacy_hour) == TYPE_INT else 0)
	if typeof(migrated.get("people")) == TYPE_ARRAY:
		for u in migrated.people:
			if typeof(u) == TYPE_DICTIONARY:
				if migrated.version <= 7:
					colony.society.init_unit(u)
				if migrated.version <= 8:
					colony.defense.init_unit(u)
	if migrated.version <= 11:
		migrated.settlements = colony.settlements.fresh_state()
		if typeof(migrated.get("people")) == TYPE_ARRAY:
			for u in migrated.people:
				if typeof(u) == TYPE_DICTIONARY:
					u.region = ""
	if migrated.version == 12 and typeof(migrated.get("settlements")) == TYPE_DICTIONARY:
		for id in migrated.settlements:
			if typeof(migrated.settlements[id]) == TYPE_DICTIONARY:
				migrated.settlements[id].mine = 0
				migrated.settlements[id].auto_supply = false
	if migrated.version <= 9:
		migrated.exploration = colony.exploration.fresh_state()
	if migrated.version <= 3 and typeof(migrated.get("people")) == TYPE_ARRAY:
		for u in migrated.people:
			if typeof(u) == TYPE_DICTIONARY:
				if migrated.version <= 2:
					u.suit_air = colony.environment.AIR_MAX
					u.exposure = 0.0
				# Existing routes to an old outside access cell continue into the module.
				var site = u.get("site", colony.labor.NONE)
				var destination = u.get("destination", colony.labor.NONE)
				if typeof(migrated.get("buildings")) == TYPE_DICTIONARY and typeof(site) == TYPE_VECTOR2I and typeof(destination) == TYPE_VECTOR2I and typeof(u.get("path")) == TYPE_ARRAY:
					if migrated.buildings.get(site, "") in colony.habitat.ROOM_KINDS and absi(site.x - destination.x) + absi(site.y - destination.y) == 1:
						if u.path.is_empty() or u.path.back() != destination:
							u.path.append(destination)
						u.path.append(site)
						u.destination = site
	if not migrated.has("relief"):
		migrated.relief = false
	if not migrated.has("landworks"):
		migrated.landworks = {"graded": {}, "roads": {}}
	if not migrated.has("ground_transport"):
		migrated.ground_transport = {}
	if not migrated.has("construction"):
		migrated.construction = {}
	if typeof(migrated.get("construction")) == TYPE_DICTIONARY:
		for order in migrated.construction.values():
			if typeof(order) == TYPE_DICTIONARY and not order.has("priority"):
				order.priority = 1
	migrated.version = VERSION
	return migrated

func validate(s) -> String:
	if not shape(s, {"version": TYPE_INT}):
		return "Formato de partida inválido."
	if s.version != VERSION:
		return "Versão de salvamento incompatível."
	if not shape(s, {"seed": TYPE_INT, "relief": TYPE_BOOL, "rng_state": TYPE_INT, "hour": TYPE_INT, "clock": NUMBER,
		"next_id": TYPE_INT, "power": NUMBER, "demand": NUMBER, "stocks": TYPE_DICTIONARY,
		"construction": TYPE_DICTIONARY, "ground_transport": TYPE_DICTIONARY, "landworks": TYPE_DICTIONARY, "terrain": TYPE_DICTIONARY, "buildings": TYPE_DICTIONARY, "deposits": TYPE_DICTIONARY,
		"people": TYPE_ARRAY, "plants": TYPE_DICTIONARY, "animals": TYPE_ARRAY, "robots": TYPE_ARRAY,
		"population": TYPE_DICTIONARY, "labor": TYPE_DICTIONARY, "ecology": TYPE_DICTIONARY,
		"camera": TYPE_DICTIONARY, "events": TYPE_ARRAY, "autosave": TYPE_BOOL, "technology": TYPE_DICTIONARY, "trade": TYPE_DICTIONARY, "exploration": TYPE_DICTIONARY, "settlements": TYPE_DICTIONARY}):
		return "Dados da colônia incompletos."
	if not colony.landworks.valid_state(s.landworks, s):
		return "Infraestrutura de terreno inválida."
	if s.hour < 0 or s.clock < 0 or s.clock >= 1.0 or s.next_id < 0 or s.power < 0 or s.demand < 0:
		return "Relógio ou contadores inválidos."
	if not shape(s.stocks, {"metal": NUMBER, "food": NUMBER, "water": NUMBER, "oxygen": NUMBER, "components": NUMBER, "medicine": NUMBER}) or not nonnegative(s.stocks):
		return "Estoque inválido."
	if not colony.exploration.valid_state(s.exploration, s.buildings):
		return "Exploração inválida."
	if not colony.trade.valid_state(s.trade, s.buildings, s.hour):
		return "Comércio inválido."
	if not colony.technology.valid_state(s.technology):
		return "Pesquisa inválida."
	if not shape(s.camera, {"position": TYPE_VECTOR3, "yaw": NUMBER, "size": NUMBER}) or not position(s.camera.position) or s.camera.size < 12 or s.camera.size > 90:
		return "Câmera inválida."
	if s.events.size() > 4:
		return "Registro de eventos inválido."
	for e in s.events:
		if typeof(e) != TYPE_STRING:
			return "Registro de eventos inválido."
	# All solid cells must be distinct, including the fixed landing vehicles.
	var used = {Vector2i(-3, -3): true, Vector2i(2, 2): true}
	for group in [s.terrain, s.deposits, s.buildings, s.plants, s.construction]:
		if group.size() > 625:
			return "Mapa grande demais para esta versão."
		for p in group:
			if not cell(p) or used.has(p):
				return "Células sobrepostas ou fora do mapa."
			used[p] = true
	if s.buildings.get(Vector2i.ZERO, "") != "core":
		return "Centro de comando ausente."
	for p in s.buildings:
		if typeof(s.buildings[p]) != TYPE_STRING or not colony.BUILD.has(s.buildings[p]) or (p != Vector2i.ZERO and s.buildings[p] == "core") or not colony.technology.unlocked(s.buildings[p], s.technology):
			return "Construção inválida."
	if not colony.construction.valid_state(s.construction, s):
		return "Obras inválidas."
	for item in s.terrain.values():
		if not shape(item, {"model": TYPE_STRING, "width": NUMBER, "yaw": NUMBER}) or item.model not in (colony.ROCKS + colony.FLORA) or item.width <= 0 or item.width > 4:
			return "Decoração inválida."
	for amount in s.deposits.values():
		if not is_number(amount) or amount <= 0 or amount > 120:
			return "Jazida inválida."
	for patch in s.plants.values():
		if not shape(patch, {"biomass": NUMBER, "model": TYPE_STRING, "yaw": NUMBER}) or patch.biomass < 0 or patch.biomass > colony.ecology.PLANT_MAX or patch.model not in ["alien/Plant_1.gltf", "alien/Plant_2.gltf"]:
			return "Vegetação inválida."
	if not shape(s.population, {"records": TYPE_DICTIONARY, "births": TYPE_INT, "deaths": TYPE_INT, "history": TYPE_ARRAY}):
		return "Genealogia inválida."
	var records = s.population.records
	if records.size() > 50000 or s.people.size() > 4000 or s.population.history.size() > 200000 or s.population.births < 0 or s.population.deaths < 0:
		return "Registro populacional inválido ou grande demais."
	for id in records:
		var r = records[id]
		if typeof(id) != TYPE_INT or id <= 0 or id > s.next_id or not shape(r, RECORD_FIELDS):
			return "Registro de colono inválido."
		if r.id != id or r.variant not in (colony.FEMALE_VARIANTS if r.female else colony.MALE_VARIANTS) or not genes_valid(r.genes) or r.born > s.hour or r.death_hour > s.hour or (r.death_hour < -1) or r.generation < 0:
			return "Dados genealógicos inválidos."
		for ids in [r.parents, r.children, r.couples]:
			if not ids_valid(ids, records) or id in ids:
				return "Vínculo familiar inválido."
	for event in s.population.history:
		if not shape(event, {"hour": TYPE_INT, "kind": TYPE_STRING, "people": TYPE_ARRAY}) or not ids_valid(event.people, records):
			return "Histórico familiar inválido."
	var live = {}
	for u in s.people:
		if not shape(u, HUMAN_FIELDS) or live.has(u.id) or not records.has(u.id) or records[u.id].death_hour >= 0:
			return "Colono inválido ou duplicado."
		live[u.id] = true
		if u.variant not in (colony.FEMALE_VARIANTS if u.female else colony.MALE_VARIANTS) or not genes_valid(u.genes) or not position(u.position) or u.born > s.hour or u.generation < 0:
			return "Aparência ou posição de colono inválida."
		if u.task not in ["idle", "work", "deliver", "eat", "drink", "sleep", "rest", "play", "shelter", "treat", "study", "leisure", "evacuate", "hand_mine", "board_rover", "build_pickup", "build_deliver", "construct"] or u.preference not in colony.PREFERENCES or u.stage not in ["Bebê", "Criança", "Adolescente", "Adulto", "Idoso"]:
			return "Tarefa ou profissão inválida."
		if u.task in colony.construction.TASKS and (u.child or u.region != "" or not s.construction.has(u.site) or (u.task == "build_pickup" and u.destination != Vector2i.ZERO) or (u.task != "build_pickup" and absi(u.site.x - u.destination.x) + absi(u.site.y - u.destination.y) != 1)):
			return "Tarefa de construção inválida."
		if u.task == "hand_mine" and (u.child or not cell(u.site) or absi(u.site.x - u.destination.x) + absi(u.site.y - u.destination.y) != 1):
			return "Mineração manual inválida."
		if not colony.defense.valid_unit(u) or (u.task == "evacuate" and s.buildings.get(u.site, "") not in colony.environment.SHELTERS):
			return "Estado de defesa inválido."
		if not colony.society.valid_unit(u, records) or (u.task == "study" and (not u.child or s.buildings.get(u.site, "") != "school")) or (u.task == "leisure" and s.buildings.get(u.site, "") != "core"):
			return "Estado social ou escolar inválido."
		if u.suit_air < 0 or u.suit_air > colony.environment.AIR_MAX or u.exposure < 0 or u.exposure > 100:
			return "Reserva de oxigênio ou exposição inválida."
		for value in [u.food, u.water, u.rest, u.health, u.illness, u.injury]:
			if value < 0 or value > 100:
				return "Necessidades de colono inválidas."
		if u.prenatal_for < -1 or u.care_retry < 0 or (u.task == "treat" and s.buildings.get(u.site, "") != "clinic"):
			return "Atendimento médico inválido."
		if u.cargo_amount < 0 or u.cargo_kind not in ["", "food", "water", "metal", "components"] or (u.cargo_amount > 0.001 and u.cargo_kind == ""):
			return "Carga inválida."
		if (u.site != colony.labor.NONE and not cell(u.site)) or (u.destination != colony.labor.NONE and not cell(u.destination)) or u.path.size() > 625:
			return "Destino inválido."
		for p in u.path:
			if not cell(p):
				return "Rota de colono inválida."
		for id in [u.partner, u.father_id]:
			if id != -1 and not records.has(id):
				return "Parceiro ou pai ausente no registro."
		for id in u.affinity:
			if not records.has(id) or not is_number(u.affinity[id]) or u.affinity[id] < 0 or u.affinity[id] > 100:
				return "Afinidade inválida."
		for ids in [u.parents, u.children, u.couples]:
			if not ids_valid(ids, records):
				return "Família de colono inválida."
	if not colony.ground_transport.valid_state(s.ground_transport, s):
		return "Transporte terrestre inválido."
	if not colony.settlements.valid_state(s.settlements, s.exploration, s.people):
		return "Colônia secundária inválida."
	for id in records:
		if (records[id].death_hour < 0) != live.has(id):
			return "Registro de vivos e falecidos inconsistente."
	var robot_ids = {}
	var docks = s.buildings.values().count("robot_dock")
	if s.robots.size() > docks * 2:
		return "Capacidade robótica excedida."
	for u in s.robots:
		if not shape(u, ROBOT_FIELDS) or u.id <= 0 or u.id > s.next_id or records.has(u.id) or robot_ids.has(u.id) or not u.robot or u.child:
			return "Robô inválido ou duplicado."
		robot_ids[u.id] = true
		if not position(u.position) or u.battery < 0 or u.battery > 100 or u.health < 0 or u.health > 100 or u.task not in ["idle", "work", "deliver", "charge"] or u.preference not in colony.robots.PREFS or u.job not in colony.robots.JOBS:
			return "Estado robótico inválido."
		if u.cargo_amount < 0 or u.cargo_kind not in ["", "water", "metal", "components"] or (u.cargo_amount > 0.001 and u.cargo_kind == ""):
			return "Carga robótica inválida."
		if (u.site != colony.labor.NONE and not cell(u.site)) or (u.destination != colony.labor.NONE and not cell(u.destination)) or u.path.size() > 625:
			return "Destino robótico inválido."
		for p in u.path:
			if not cell(p):
				return "Rota robótica inválida."
	if not shape(s.labor, {"delivered": TYPE_DICTIONARY, "oxygen_generated": NUMBER}) or not shape(s.labor.delivered, {"food": NUMBER, "water": NUMBER, "metal": NUMBER, "components": NUMBER}) or not nonnegative(s.labor.delivered) or s.labor.oxygen_generated < 0:
		return "Contadores de produção inválidos."
	if not shape(s.ecology, {"next_id": TYPE_INT, "births": TYPE_INT, "deaths": TYPE_INT, "hunts": TYPE_INT, "eggs_collected": TYPE_INT}) or not nonnegative(s.ecology) or s.animals.size() > colony.ecology.MAX_TOTAL:
		return "Contadores da fauna inválidos."
	var animal_ids = {}
	var counts = {"grazer": 0, "predator": 0}
	for a in s.animals:
		if not shape(a, ANIMAL_FIELDS) or animal_ids.has(a.id) or a.id <= 0 or a.id > s.ecology.next_id or not counts.has(a.species):
			return "Animal inválido ou duplicado."
		animal_ids[a.id] = true
		counts[a.species] += 1
		if counts[a.species] > colony.ecology.SPECIES[a.species].limit or not position(a.position) or not position(a.goal) or not cell(a.anchor):
			return "Posição ou população animal inválida."
		if a.food < 0 or a.food > 100 or a.health < 0 or a.health > 100 or a.trust < 0 or a.trust > 100 or a.eggs < 0 or a.eggs > 6 or a.born > s.hour:
			return "Necessidades ou reprodução animal inválidas."
		if a.path.size() > 625 or (a.plant != colony.ecology.NONE and not cell(a.plant)):
			return "Rota animal inválida."
		for p in a.path:
			if not position(p):
				return "Rota animal inválida."
	return ""

func failure(detail: String) -> Dictionary:
	return {"ok": false, "error": detail}

func digest(payload: PackedByteArray) -> PackedByteArray:
	var context = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(payload)
	return context.finish()

func read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return failure("Nenhuma partida encontrada neste espaço.")
	var file = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return failure("Não foi possível abrir o arquivo.")
	if file.get_length() < 40 or file.get_length() > MAX_BYTES + 40 or file.get_32() != MAGIC:
		return failure("Cabeçalho inválido ou arquivo corrompido.")
	var size = file.get_32()
	if size <= 0 or size > MAX_BYTES or file.get_length() != size + 40:
		return failure("Tamanho de salvamento inválido.")
	var expected = file.get_buffer(32)
	var payload = file.get_buffer(size)
	file.close()
	if payload.size() != size or digest(payload) != expected:
		return failure("Integridade inválida. Tente recuperar o backup.")
	# bytes_to_var does not permit decoding Objects (unlike its _with_objects variant).
	var state = upgrade_legacy(bytes_to_var(payload))
	var problem = validate(state)
	if problem != "":
		return failure(problem)
	return {"ok": true, "state": state}

func write_file(path: String, state: Dictionary) -> Dictionary:
	var problem = validate(state)
	if problem != "":
		return failure(problem)
	var payload = var_to_bytes(state)
	if payload.size() <= 0 or payload.size() > MAX_BYTES:
		return failure("A partida excede o limite de armazenamento.")
	var temporary = path + ".tmp"
	var backup = path + ".bak"
	var file = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return failure("Não foi possível criar o arquivo temporário.")
	file.store_32(MAGIC)
	file.store_32(payload.size())
	file.store_buffer(digest(payload))
	file.store_buffer(payload)
	file.flush()
	var error = file.get_error()
	file.close()
	if error != OK or not read_file(temporary).ok:
		return failure("A gravação temporária não passou na verificação.")
	# Keep the previous valid save. Never replace a valid backup with corrupt data.
	if FileAccess.file_exists(path):
		if read_file(path).ok:
			if FileAccess.file_exists(backup) and DirAccess.remove_absolute(backup) != OK:
				return failure("Não foi possível preparar o backup.")
			if DirAccess.rename_absolute(path, backup) != OK:
				return failure("Não foi possível preservar a partida anterior.")
		elif DirAccess.remove_absolute(path) != OK:
			return failure("Não foi possível substituir o arquivo inválido.")
	if DirAccess.rename_absolute(temporary, path) != OK:
		if not FileAccess.file_exists(path) and FileAccess.file_exists(backup):
			DirAccess.copy_absolute(backup, path)
		return failure("Falha ao concluir a gravação. O backup foi preservado, se existia.")
	return {"ok": true}

func has_slot(slot: String) -> bool:
	return PATHS.has(slot) and (FileAccess.file_exists(PATHS[slot]) or FileAccess.file_exists(PATHS[slot] + ".bak"))

func save_slot(slot: String) -> Dictionary:
	if not PATHS.has(slot):
		return failure("Espaço de salvamento desconhecido.")
	return write_file(PATHS[slot], snapshot())

func load_slot(slot: String, backup: bool = false) -> Dictionary:
	if not PATHS.has(slot):
		return failure("Espaço de salvamento desconhecido.")
	var result = read_file(PATHS[slot] + (".bak" if backup else ""))
	if not result.ok:
		return result
	return restore(result.state)

func restore(state: Dictionary) -> Dictionary:
	state = upgrade_legacy(state)
	# Validation is completed before changing any live world state.
	var problem = validate(state)
	if problem != "":
		return failure(problem)
	var s = state.duplicate(true)
	colony.region_view.leave()
	colony.speed = 0.0
	colony.world.free()
	colony.world = Node3D.new()
	colony.add_child(colony.world)
	colony.units.clear()
	colony.settlements.residents.clear()
	colony.robots.actors.clear()
	colony.buildings.clear()
	colony.deposits.clear()
	colony.terrain_props.clear()
	colony.ecology.animals.clear() # Keep the colony.fauna alias intact.
	colony.ecology.plants.clear()
	colony.reset_grid()
	colony.seed_value = s.seed
	colony.relief_enabled = s.relief
	colony.rng.seed = s.seed
	colony.hour = s.hour
	colony.clock = s.clock
	colony.next_id = s.next_id
	colony.power = s.power
	colony.demand = s.demand
	colony.stocks = s.stocks
	colony.technology.state = s.technology
	colony.trade.state = s.trade
	colony.exploration.state = s.exploration
	colony.settlements.state = s.settlements
	colony.events = s.events
	colony.autosave_enabled = s.autosave
	colony.population.records = s.population.records
	colony.population.births = s.population.births
	colony.population.deaths = s.population.deaths
	colony.population.family_history = s.population.history
	colony.labor.delivered = s.labor.delivered
	colony.labor.oxygen_generated = s.labor.oxygen_generated
	colony.ecology.next_id = s.ecology.next_id
	colony.ecology.births = s.ecology.births
	colony.ecology.deaths = s.ecology.deaths
	colony.ecology.hunts = s.ecology.hunts
	colony.ecology.eggs_collected = s.ecology.eggs_collected
	colony.landworks.graded = s.landworks.graded
	colony.landworks.roads = s.landworks.roads
	colony.generate_land(false)
	for p in colony.landworks.roads:
		colony.landworks.add_road_visual(p)
	for p in s.terrain:
		var data = s.terrain[p]
		colony.place_decoration(p, data.model, data.width, data.yaw)
	for p in s.deposits:
		colony.place_deposit(p, s.deposits[p])
	for p in s.buildings:
		colony.place_building(p, s.buildings[p], true)
	colony.place_landing_vehicles()
	colony.trade.sync_ship()
	for p in s.plants:
		var data = s.plants[p]
		colony.ecology.place_plant(p, data.model, data.yaw, data.biomass)
	colony.construction.restore(s.construction)
	for u in s.people:
		var sex = "female" if u.female else "male"
		var model = colony.make_model("human/character-" + sex + "-" + u.variant + ".glb", 1.65, Color("c3a8da") if u.female else Color("a6c6e2"), true)
		model.position = u.position
		model.rotation.y = u.yaw
		u.erase("position")
		u.erase("yaw")
		u.node = model
		u.cargo_node = null
		# Variant serialization copies arrays. Restore the original shared family links.
		var record = colony.population.records[u.id]
		u.children = record.children
		u.couples = record.couples
		if u.region == "":
			colony.units.append(u)
		else:
			colony.settlements.residents.append(u)
			model.hide()
		colony.population.apply_growth(u, false)
		colony.labor.sync_cargo(u)
		colony.environment.sync_visual(u)
		colony.play_anim(model, colony.labor.animation(u))
	for u in s.robots:
		var pos: Vector3 = u.position
		var yaw: float = u.yaw
		u.erase("position")
		u.erase("yaw")
		colony.robots.attach_model(u, pos, yaw)
		colony.robots.actors.append(u)
	for a in s.animals:
		var spec = colony.ecology.SPECIES[a.species]
		var model = colony.make_model(spec.model, spec.width, Color("a3ce70") if a.species == "grazer" else Color("ab6559"))
		model.position = a.position
		model.rotation.y = a.yaw
		a.erase("position")
		a.erase("yaw")
		a.node = model
		colony.ecology.animals.append(a)
		colony.ecology.grow(a)
		colony.play_anim(model, spec.idle if a.path.is_empty() else spec.move)
	colony.ground_transport.restore(s.ground_transport)
	# Restore after all scene reconstruction, so loading consumes no simulation RNG.
	colony.rng.state = s.rng_state
	colony.camera_pivot.position = s.camera.position
	colony.camera_pivot.rotation.y = s.camera.yaw
	colony.camera.size = s.camera.size
	colony.selected = -1
	colony.selected_site = colony.labor.NONE
	colony.selected_animal = -1
	colony.selected_plant = colony.ecology.NONE
	if colony.build_mode != "":
		colony.select_build(colony.build_mode)
	colony.cursor.visible = false
	colony.family_window.hide()
	colony.technology.close_window()
	colony.trade.window.hide()
	colony.exploration.window.hide()
	colony.settlements.window.hide()
	colony.society.window.hide()
	var popup = colony.game_menu.get_popup()
	popup.set_item_checked(popup.get_item_index(5), colony.autosave_enabled)
	colony.log_label.text = "REGISTRO\n" + "\n\n".join(PackedStringArray(colony.events))
	colony.sync_daylight()
	colony.refresh_ui()
	return {"ok": true}
