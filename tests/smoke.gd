extends SceneTree
## Run after importing the project:
## godot --headless --path . --script tests/smoke.gd
func _initialize():
	call_deferred("run")

func run():
	var colony = load("res://main.tscn").instantiate()
	root.add_child(colony)
	await process_frame
	colony.speed = 0
	assert(colony.units.size() == 5, "Initial population")
	assert(colony.buildings.size() == 6, "Initial buildings")
	assert(colony.deposits.has(Vector2i(4, 1)), "Guaranteed ore")
	assert(not colony.can_build(Vector2i(0, 0), "home"), "Occupied cell")
	var before = colony.stocks.metal
	colony.place_building(Vector2i(3, 1), "mine")
	assert(colony.count_kind("mine") == 1, "Mine construction")
	assert(colony.stocks.metal == before - 18, "Build cost")
	colony.simulate_hour()
	assert(colony.stocks.metal > before - 18, "Mining production")
	for i in range(80):
		colony.walk_units(5.0)
		colony.simulate_hour()
	assert(colony.hour >= 87, "Simulation progressed")
	print("SMOKE OK: ", colony.units.size(), " humans, ", colony.fauna.size(), " aliens")
	quit(0)
