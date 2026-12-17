extends TestBase
## Bag stacks and crafting from the bag plus nearby chests, all or nothing.

func test_bag_stacks_and_overflow() -> void:
	var b := Bag.new(data, 2)
	check(b.add("wood_log", 150) == 0 and b.count("wood_log") == 150, "two stacks of 99")
	check(b.add("wood_log", 100) == 52, "rest doesn't fit")
	check(b.add("potion_heal", 1) == 1, "no free slot")
	check(b.remove("wood_log", 10) == 10 and b.count("wood_log") == 188, "remove")
	check(b.room_for("wood_log") == 10, "room")

func test_unknown_items_kept() -> void:
	var b := Bag.from_dict(data, [{"id": "item_from_the_future", "count": 3}], 4)
	check(b.count("item_from_the_future") == 3, "kept")

func test_gear_slots() -> void:
	var g := Bag.Gear.new(data)
	check(g.worn.size() == 8, "8 slots")
	check(g.wear("weapon_blade_1") == "" and g.worn["main_hand"] == "weapon_blade_1", "wear blade")
	check(g.wear("wood_log") == null, "logs aren't gear")

func test_craft_from_bag_and_near_chest() -> void:
	var cr := Crafting.new(data)
	var bag := Bag.new(data, 10)
	bag.add("ore_copper", 1)
	var near_chest := Bag.new(data, 10)
	near_chest.add("ore_copper", 5)
	near_chest.add("wood_log", 1)
	var far_chest := Bag.new(data, 10)
	far_chest.add("wood_log", 9)
	var chests := [{"bag": near_chest, "pos": Vector3(3, 0, 0)}, {"bag": far_chest, "pos": Vector3(50, 0, 0)}]
	var res := cr.craft("recipe_bar_copper", bag, "station_furnace", Vector3.ZERO, chests, 1)
	check(res["ok"], "crafted")
	check(bag.count("bar_copper") == 1 and bag.count("ore_copper") == 0, "bag used first")
	check(near_chest.count("ore_copper") == 4 and near_chest.count("wood_log") == 0, "near chest used")
	check(far_chest.count("wood_log") == 9, "far chest untouched")

func test_craft_all_or_nothing() -> void:
	var cr := Crafting.new(data)
	var bag := Bag.new(data, 10)
	bag.add("bar_copper", 2)
	bag.add("wood_log", 2)
	var res := cr.craft("recipe_pick_copper", bag, "station_bench", Vector3.ZERO, [], 1)
	check(not res["ok"] and res["reason"] == "craft_missing" and res["args"]["n"] == 1, "one bar short")
	check(bag.count("bar_copper") == 2 and bag.count("wood_log") == 2, "nothing taken")
	check(data.text(res["reason"], res["args"]) == "You need 1 more bar_copper.", "text from file")
	check(cr.check("recipe_blade_1", bag, "station_bench", Vector3.ZERO, [], 1)["reason"] == "craft_level", "level")
	check(cr.check("recipe_bar_copper", bag, "station_bench", Vector3.ZERO, [], 1)["reason"] == "craft_no_station", "station")

func test_craft_refuses_when_bag_full() -> void:
	var cr := Crafting.new(data)
	var bag := Bag.new(data, 1)
	bag.add("reed_fibre", 3)
	check(cr.craft("recipe_potion_heal", bag, "station_bench", Vector3.ZERO, [], 1)["ok"], "inputs free the slot")
	var full := Bag.new(data, 1)
	full.add("wood_log", 1)
	var chest := Bag.new(data, 4)
	chest.add("reed_fibre", 3)
	var res := cr.craft("recipe_potion_heal", full, "station_bench", Vector3.ZERO, [{"bag": chest, "pos": Vector3.ZERO}], 1)
	check(not res["ok"] and res["reason"] == "craft_bag_full" and chest.count("reed_fibre") == 3, "bag full, nothing taken")

func test_kite_parts() -> void:
	var ch := SaveGame.new(data).new_character("Wren")
	check(ch["kite"]["sail"] == "kite_sail_plain", "start kite")
	check(Bag.fit_kite_part(data, ch, "kite_tail_ribbon") == "" and ch["kite"]["tail"] == "kite_tail_ribbon", "fit a tail")
	check(Bag.fit_kite_part(data, ch, "wood_log") == null, "logs aren't kite parts")
	var bag := Bag.new(data, 4)
	bag.add("reed_fibre", 4)
	check(Crafting.new(data).craft("recipe_kite_tail_ribbon", bag, "station_bench", Vector3.ZERO, [], 1)["ok"], "make a kite tail")
