extends RefCounted
## Fictional colony health simulation, not a model of real-world diseases.
const CAPACITY = 3
const MEDICINE_GOAL = 12.0
const DOSE = 1.0
var colony

func attach(owner: Node3D):
	colony = owner

func init_unit(u: Dictionary):
	u.merge({"illness": 0.0, "injury": 0.0, "prenatal_for": -1, "care_retry": 0}, true)

func prenatal_due(u: Dictionary) -> bool:
	return u.gestation >= 0 and u.prenatal_for != u.gestation

func needs_care(u: Dictionary) -> bool:
	return u.health < 75.0 or u.illness >= 35.0 or u.injury >= 30.0 or prenatal_due(u)

func update_condition(u: Dictionary, environmental_damage: float) -> float:
	# Fictional exhaustion syndrome and cold injuries follow simulated exposure.
	var stressed = minf(u.food, u.water) < 25.0 or u.rest < 15.0
	if stressed:
		u.illness = minf(100.0, u.illness + 1.8 / float(u.genes.resilience))
	elif minf(u.food, u.water) >= 55.0 and u.rest >= 45.0:
		u.illness = maxf(0.0, u.illness - 0.8)
	if environmental_damage > 0.0 and u.exposure >= 65.0:
		u.injury = minf(100.0, u.injury + environmental_damage * 0.8)
	elif environmental_damage <= 0.0 and minf(u.food, u.water) >= 50.0 and u.rest >= 40.0:
		u.injury = maxf(0.0, u.injury - 0.6)
	return (u.illness - 70.0) * 0.035 if u.illness > 70.0 else 0.0

func patients_at(site: Vector2i) -> Array:
	var patients = []
	for u in colony.units:
		if u.health > 0.0 and u.task == "treat" and u.site == site and colony.labor.arrived(u) and needs_care(u):
			patients.append(u)
	patients.sort_custom(func(a, b): return urgency(a) > urgency(b))
	return patients

func urgency(u: Dictionary) -> float:
	return 100.0 - u.health + u.illness * 0.6 + u.injury * 0.7 + (15.0 if prenatal_due(u) else 0.0)

func demand() -> int:
	var count = 0
	for u in colony.units:
		if u.health > 0.0 and u.stage != "Bebê" and needs_care(u):
			count += 1
	return count

func can_doctor(u: Dictionary) -> bool:
	return not u.child and u.health >= 45.0 and u.illness < 85.0 and u.injury < 85.0

func request(u: Dictionary) -> bool:
	if u.stage == "Bebê" or u.health <= 0.0 or colony.hour < u.care_retry or not needs_care(u):
		return false
	# Keep at least one potential doctor available, rather than queue everyone.
	var available = false
	for v in colony.units:
		if v.id != u.id and can_doctor(v) and v.task != "treat":
			available = true
			break
	if not available:
		return false
	var target = colony.labor.best_access("clinic", u, "treat", CAPACITY)
	return not target.is_empty() and colony.labor.route_to(u, "treat", "Ir ao hospital", target.dest, target.site)

func wait_for_care(u: Dictionary):
	if not needs_care(u):
		u.care_retry = colony.hour + 4
		colony.labor.choose(u)
		return
	u.target = "Aguardando atendimento"
	u.work_hours += 1
	if u.work_hours >= 6:
		u.care_retry = colony.hour + 4
		colony.labor.choose(u)

func score(u: Dictionary, distance: int) -> float:
	if not can_doctor(u):
		return -INF
	var need = demand()
	# Maintain a small supply, but do not displace essential resource jobs.
	if need == 0 and (colony.stocks.medicine >= MEDICINE_GOAL or colony.stocks.food < 18.0 or colony.stocks.water < 18.0):
		return -INF
	return (80.0 + minf(need * 12.0, 48.0) if need > 0 else 28.0) + (30.0 if u.preference == "clinic" else 0.0) - distance * 1.4

func work(doctor: Dictionary, efficiency: float):
	# Enforce physical presence and staffing even if called outside the scheduler.
	if not can_doctor(doctor) or not colony.labor.arrived(doctor) or doctor.task != "work" or colony.buildings.get(doctor.site, {}).get("kind", "") != "clinic":
		return
	if efficiency <= 0.0:
		return
	var patients = patients_at(doctor.site)
	if not patients.is_empty() and colony.stocks.medicine >= DOSE:
		var u = patients[0]
		colony.stocks.medicine -= DOSE
		u.health = minf(100.0, u.health + 14.0 * efficiency)
		u.illness = maxf(0.0, u.illness - 28.0 * efficiency)
		u.injury = maxf(0.0, u.injury - 24.0 * efficiency)
		if prenatal_due(u):
			u.prenatal_for = u.gestation
			colony.message(u.name + ": consulta pré-natal realizada.")
		u.work_hours = 0
		doctor.target = "Atendendo " + u.name
		return
	# Medical kits are made locally from abstract supplies, not cargo.
	if colony.stocks.medicine < MEDICINE_GOAL and colony.stocks.food >= 18.0 and colony.stocks.water >= 18.0:
		var output = minf(efficiency, MEDICINE_GOAL - colony.stocks.medicine)
		colony.stocks.food -= output
		colony.stocks.water -= output
		colony.stocks.medicine += output
		doctor.target = "Preparando kits médicos"
	else:
		doctor.target = "Hospital: aguardando pacientes / insumos"

func inspect(u: Dictionary) -> String:
	var note = "\nDoença: %d%% | Ferimentos: %d%%" % [int(u.illness), int(u.injury)]
	if u.gestation >= 0:
		note += "\nPré-natal: " + ("pendente" if prenatal_due(u) else "realizado")
	return note
