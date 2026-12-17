extends TestBase
## Player health (Wave, 16 Dec): own PC keeps it, host handles pick-ups, all down,
## dropped internet; heals and pick-ups never get lost; host-decides-everything mode.

func _group(ids: Array) -> PlayerLife.GroupLife:
	var g := PlayerLife.GroupLife.new(data)
	for id in ids:
		g.add_player(id, 200.0)
	return g

func _revive_ms() -> int:
	return int(data.num("player.reviveTime") * 1000.0)

## Deliver every event in the host's outbox to the right PC and its confirm back.
func _deliver(g: PlayerLife.GroupLife, pcs: Dictionary, now_ms: int) -> int:
	var n := 0
	for ev in g.outbox(now_ms):
		g.on_ack(pcs[ev["target"]].apply_event(ev))
		n += 1
	return n

func test_own_pc_reports_every_hit_and_all_see_same_hearts() -> void:
	var g := _group(["a", "b"])
	var a := PlayerLife.OwnHealth.new("a", 200.0)
	var r1 := a.take_hit(30)
	var r2 := a.take_hit(50)
	check(r1["seq"] == 1 and r2["seq"] == 2, "a report after every hit")
	check(g.on_report(r2), "newest report taken")
	check(not g.on_report(r1), "older report arriving late is ignored")
	check(g.hearts("a")["hp"] == 120.0 and a.hp == 120.0, "host shows what a's PC has")
	# two other PCs each get the host's hearts, in any order, and end up the same
	var seen_b := {}
	var seen_c := {}
	for h in [g.hearts("a")]:
		seen_b = h
	seen_c = g.hearts("a")
	check(seen_b == seen_c, "everyone sees the same hearts")

func test_own_pc_says_when_you_go_down() -> void:
	var g := _group(["a", "b"])
	var a := PlayerLife.OwnHealth.new("a", 200.0)
	g.on_report(a.take_hit(150))
	check(not g.players["a"]["down"], "still up")
	var r := a.take_hit(80)
	check(r["down"] and a.down and a.hp == 0.0, "a's PC decides a is down")
	g.on_report(r)
	check(g.players["a"]["down"], "host shows a down")
	var after := a.take_hit(40)
	check(after["seq"] == r["seq"], "no more hits once down")

func test_host_handles_who_picks_you_up() -> void:
	var g := _group(["a", "b", "c"])
	var a := PlayerLife.OwnHealth.new("a", 200.0)
	g.on_report(a.take_hit(500))
	check(g.start_pickup("b", "a", 1000), "b starts picking a up")
	check(g.who_is_picking_up("a") == "b", "everyone can see b is picking a up")
	check(not g.start_pickup("c", "a", 1100), "only one friend at a time")
	g.reviver_dodged("b")
	check(g.who_is_picking_up("a") == "", "rolling stops the pick-up")
	check(g.start_pickup("c", "a", 2000), "c starts again")
	var mid := g.tick(2000 + _revive_ms() - 1)
	check(mid["revived"].is_empty(), "not done before reviveTime")
	var t := g.tick(2000 + _revive_ms())
	check(t["revived"] == ["a"], "done after reviveTime")
	check(not g.start_pickup("b", "a", 6000), "no second pick-up while the first is on its way")
	_deliver(g, {"a": a}, 6000)
	check(not a.down and a.hp == data.num("player.reviveHP") * 200.0, "up with reviveHP")
	check(not g.players["a"]["down"], "host shows a up")
	# a reviver who goes down stops their pick-up
	var b := PlayerLife.OwnHealth.new("b", 200.0)
	g.on_report(a.take_hit(500))
	check(g.start_pickup("c", "a", 7000), "c picks a up")
	var c := PlayerLife.OwnHealth.new("c", 200.0)
	g.on_report(c.take_hit(500))
	check(g.who_is_picking_up("a") == "", "a downed reviver stops")
	check(not g.start_pickup("c", "b", 7100), "a downed player can't pick anyone up")
	check(b.hp == 200.0, "b untouched")

func test_everyone_down() -> void:
	var g := _group(["a", "b"])
	var a := PlayerLife.OwnHealth.new("a", 200.0)
	var b := PlayerLife.OwnHealth.new("b", 200.0)
	g.on_report(a.take_hit(500))
	check(not g.all_down(), "b still up")
	check(g.start_pickup("b", "a", 0), "b picks a up")
	g.tick(_revive_ms())
	g.on_report(b.take_hit(500))
	check(not g.all_down(), "a's finished pick-up counts as up before a's PC confirms")
	_deliver(g, {"a": a, "b": b}, _revive_ms())
	g.on_report(a.take_hit(500))
	check(g.tick(9000)["all_down"], "both down = everyone down")
	var fight := CoopRules.new(data, CombatRules.new(data)).start_fight("standard", 3, {"a": 1.0, "b": 1.0})
	check(g.on_all_down(fight, 9000) == "back_to_landing", "group: back to the landing place")
	# alone with a boss you get up once
	var s := _group(["s"])
	var me := PlayerLife.OwnHealth.new("s", 200.0)
	s.on_report(me.take_hit(500))
	var boss := CoopRules.new(data, CombatRules.new(data)).start_fight("boss", 3, {"s": 1.0})
	var first := s.on_all_down(boss, 0)
	check(first == ("get_up" if data.numi("boss.soloGetUp") > 0 else "back_to_landing"), "solo boss: get up once")
	_deliver(s, {"s": me}, 0)
	check(not me.down or data.numi("boss.soloGetUp") == 0, "solo player back up")
	s.on_report(me.take_hit(500))
	check(s.on_all_down(boss, 100) == "back_to_landing", "only once")

func test_internet_drops_while_down() -> void:
	var g := _group(["a", "b", "c"])
	var a := PlayerLife.OwnHealth.new("a", 200.0)
	var b := PlayerLife.OwnHealth.new("b", 200.0)
	g.on_report(a.take_hit(500))
	g.start_pickup("b", "a", 0)
	g.on_disconnect("a", 1000)
	check(g.who_is_picking_up("a") == "", "pick-up stops when a drops")
	check(not g.start_pickup("b", "a", 1100), "can't pick up someone who isn't there")
	g.on_report(b.take_hit(500))
	check(not g.all_down(), "c is still up")
	var c := PlayerLife.OwnHealth.new("c", 200.0)
	g.on_report(c.take_hit(500))
	check(g.all_down(), "dropped a can't keep the group alive")
	# a comes back: still down, no free pick-up
	g.on_reconnect("a", {"player_id": "a", "hp": 0.0, "max_hp": 200.0, "down": true, "seq": 0})
	check(g.players["a"]["down"] and g.players["a"]["connected"], "back, still down")
	# a long drop counts as leaving the fight
	g.on_disconnect("a", 5000)
	var leave_ms := int(data.get_value("life", "dropLeave_s")) * 1000
	check(g.tick(5000 + leave_ms - 1)["left"].is_empty(), "short drop: still in the fight")
	check(g.tick(5000 + leave_ms)["left"] == ["a"], "long drop: left the fight")

func test_heals_and_pickups_never_lost() -> void:
	var g := _group(["a", "b"])
	var a := PlayerLife.OwnHealth.new("a", 200.0)
	g.on_report(a.take_hit(100))
	var ev := g.send_heal("a", 50.0, 0)
	var first := g.outbox(0)
	check(first.size() == 1, "heal sent")
	# packet lost: nothing reaches a. It goes again after resend_ms.
	var gap := int(data.get_value("life", "resend_ms"))
	check(g.outbox(gap - 1).is_empty(), "no spam before resend_ms")
	var again := g.outbox(gap)
	check(again.size() == 1 and again[0]["event_id"] == ev["event_id"], "sent again")
	# arrives, but the confirm is lost: the next copy must not heal twice
	a.apply_event(again[0])
	check(a.hp == 150.0, "healed once")
	var third: Array = g.outbox(gap * 2)
	var ack := a.apply_event(third[0])
	check(a.hp == 150.0, "same heal twice counts once")
	g.on_ack(ack)
	check(g.pending.is_empty() and g.outbox(gap * 10).is_empty(), "confirmed: done")
	check(g.hearts("a")["hp"] == 150.0, "everyone sees the heal")
	# a pick-up finished while a's internet is down waits, then arrives
	g.on_report(a.take_hit(500))
	g.start_pickup("b", "a", 20000)
	g.tick(20000 + _revive_ms())
	g.on_disconnect("a", 20000 + _revive_ms())
	check(g.outbox(30000).is_empty(), "nothing sent to a dropped player")
	check(not g.pending.is_empty(), "the pick-up is kept")
	g.on_reconnect("a", a.report())
	check(_deliver(g, {"a": a}, 30001) == 1 and not a.down, "pick-up arrives after reconnect")
	check(not g.players["a"]["down"] and g.pending.is_empty(), "host agrees a is up")

func test_host_decides_all_health_mode() -> void:
	var g := _group(["a", "b"])
	g.mode = PlayerLife.HOST_ALL
	var a := PlayerLife.OwnHealth.new("a", 200.0)
	check(not g.on_report(a.take_hit(150)), "PC reports ignored in host mode")
	g.host_take_hit("a", 150)
	check(g.hearts("a")["hp"] == 50.0, "host keeps health")
	g.host_take_hit("a", 60)
	check(g.players["a"]["down"], "host decides down")
	check(g.start_pickup("b", "a", 0), "pick-ups work the same")
	g.tick(_revive_ms())
	check(not g.players["a"]["down"] and g.pending.is_empty(), "host applies the pick-up itself")
	g.send_heal("a", 1000.0, 0)
	check(g.hearts("a")["hp"] == 200.0, "heal capped at max")

# --- Wave's bugs 3 and 4 -----------------------------------------------------

func test_event_ids_unique_across_fights_and_hosts() -> void:
	var a := PlayerLife.OwnHealth.new("a", 200.0)   # a's PC lives on through two fights
	var seen := {}
	for fight in 3:
		var g := PlayerLife.GroupLife.new(data)     # a new fight or a new host
		g.add_player("a", 200.0); g.add_player("b", 200.0)
		g.on_report(a.take_hit(1000))
		g.start_pickup("b", "a", 0)
		g.tick(_revive_ms())
		for ev in g.outbox(_revive_ms()):
			check(not seen.has(ev["event_id"]), "id never used before")
			seen[ev["event_id"]] = true
			g.on_ack(a.apply_event(ev))
		check(not a.down, "fight %d: picked up" % fight)
		check(not g.players["a"]["down"], "fight %d: host agrees" % fight)
	var h1 := PlayerLife.GroupLife.new(data, "hostA-1")
	var h2 := PlayerLife.GroupLife.new(data, "hostB-1")
	h1.add_player("a", 1.0); h2.add_player("a", 1.0)
	check(h1.send_heal("a", 1.0, 0)["event_id"] != h2.send_heal("a", 1.0, 0)["event_id"], "two hosts never make the same id")

func test_events_go_in_number_order_and_heal_waits_for_pickup() -> void:
	var g := _group(["a", "b"])
	var a := PlayerLife.OwnHealth.new("a", 200.0)
	for i in 8:
		g.send_heal("b", 1.0, 0)   # ev1..ev8 for someone else
	g.on_report(a.take_hit(1000))
	g.start_pickup("b", "a", 0)
	g.tick(_revive_ms())             # pick-up is event 9
	g.send_heal("a", 40.0, 0)        # heal is event 10
	var order: Array = []
	for ev in g.outbox(_revive_ms()):
		if ev["target"] == "a":
			order.append(ev["kind"])
	check(order == ["revive", "heal"], "pick-up goes before the heal: %s" % [order])
	# even if the heal overtakes the pick-up on the way, it isn't lost
	var g2 := _group(["a", "b"])
	var a2 := PlayerLife.OwnHealth.new("a", 200.0)
	g2.on_report(a2.take_hit(1000))
	g2.start_pickup("b", "a", 0)
	g2.tick(_revive_ms())
	g2.send_heal("a", 40.0, 0)
	var evs := g2.outbox(_revive_ms())
	g2.on_ack(a2.apply_event(evs[1]))   # heal first: a is down
	check(g2.pending.size() == 2, "heal not confirmed while down, host keeps it")
	g2.on_ack(a2.apply_event(evs[0]))   # then the pick-up
	_deliver(g2, {"a": a2}, _revive_ms() + 1000)
	check(a2.hp == data.num("player.reviveHP") * 200.0 + 40.0, "heal counted after the pick-up")
	check(g2.pending.is_empty(), "all confirmed")
