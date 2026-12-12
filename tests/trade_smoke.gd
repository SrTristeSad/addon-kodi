extends SceneTree
var failures = 0

func _initialize():
	call_deferred("run")

func check(condition: bool, detail: String):
	if not condition:
		failures += 1
		printerr("FAIL: " + detail)

func run():
	var colony = load("res://main.tscn").instantiate()
	root.add_child(colony)
	colony.set_process(false)
	colony.autosave_enabled = false
	colony.set_speed(0.0)
	var trade = colony.trade
	var pad = Vector2i(1, 0)
	for u in colony.units:
		colony.labor.idle(u)
		u.node.position = colony.position_of(Vector2i.ZERO)
	colony.hour = 24
	trade.tick()
	check(not trade.active() and trade.state.next_visit == 25, "No ship without landing pad")
	var metal = float(colony.stocks.metal)
	check(colony.can_build(pad, "landing_pad"), "Landing pad accessible")
	colony.place_building(pad, "landing_pad")
	check(colony.stocks.metal == metal - 20, "Landing pad construction cost")
	colony.hour = trade.state.next_visit
	colony.power = 15
	trade.tick()
	check(trade.active() and is_instance_valid(trade.ship) and trade.state.visits == 1, "Merchant arrives at constructed platform")
	if not trade.active():
		quit(1)
		return
	var quote = trade.state.market.metal
	var credits = trade.state.credits
	metal = float(colony.stocks.metal)
	var inventory = quote.stock
	var demand = quote.demand
	check(trade.exchange("metal", 5, true), "Purchase succeeds")
	check(colony.stocks.metal == metal + 5 and trade.state.credits == credits - quote.buy * 5 and quote.stock == inventory - 5, "Purchase conserves credits and inventory")
	check(trade.exchange("metal", 5, false), "Sale succeeds")
	check(colony.stocks.metal == metal and trade.state.credits == credits - (quote.buy - quote.sell) * 5 and quote.demand == demand - 5, "Sale consumes stock and demand, no arbitrage")
	credits = trade.state.credits
	check(not trade.exchange("metal", -5, true) and not trade.exchange("metal", 100, true) and not trade.exchange("unknown", 1, false) and trade.state.credits == credits, "Invalid trades do not mutate state")
	colony.power = 0
	check(not trade.exchange("metal", 1, true), "No trading without power")
	colony.power = 15
	colony.stocks.food = 20.0
	check(not trade.recruit(), "Insufficient food prevents recruitment")
	colony.stocks.food = 45.0
	colony.stocks.water = 45.0
	colony.stocks.oxygen = 55.0
	var people = colony.units.size()
	var births = colony.population.births
	var passengers = trade.state.passengers.size()
	check(trade.recruit(), "Adult passenger joins")
	check(colony.units.size() == people + 1 and colony.population.births == births and trade.state.passengers.size() == passengers - 1 and trade.state.credits == credits - trade.RECRUIT_COST, "Recruitment conserves passenger, credits and birth counters")
	check(not trade.recruit(), "Housing capacity limits recruitment")
	var saved = colony.save_store.snapshot()
	check(colony.save_store.validate(saved) == "", "Active merchant save validates")
	var invalid = saved.duplicate(true)
	invalid.trade.market.metal.stock = -1
	check(colony.save_store.validate(invalid) != "", "Negative merchant inventory rejected")
	var old = saved.duplicate(true)
	old.version = 6
	old.trade = {}
	old.stocks.medicine = 2.0
	old.people[0].illness = 40.0
	var migrated = colony.save_store.upgrade_legacy(old)
	check(colony.save_store.validate(migrated) == "" and migrated.stocks.medicine == 2.0 and migrated.people[0].illness == 40.0, "Migration preserves medicine and initializes trade")
	check(colony.save_store.restore(saved).ok, "Restore active merchant")
	check(trade.state == saved.trade and is_instance_valid(trade.ship) and colony.units.size() == people + 1, "Market, ship and recruited colonist restored")
	colony.hour = trade.state.departure
	trade.tick()
	check(not trade.active() and trade.state.market.is_empty() and trade.state.passengers.is_empty() and trade.state.next_visit == colony.hour + trade.INTERVAL, "Departure clears market and schedules return")
	check(not trade.exchange("metal", 1, true), "No trade after departure")
	print("TRADE: ", failures, " failures")
	quit(0 if failures == 0 else 1)
