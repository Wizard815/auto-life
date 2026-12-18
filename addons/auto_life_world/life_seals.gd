class_name LifeSeals
extends LifeModule
## Seals and passes held by one person (docs/08 part G; owner L25: "keep seals"). A seal is a right a faction grants a
## person: to pass its checkpoints, to trade in its towns at a better rate, to travel beyond where their class is
## kept (foreigners near the ports), or to use its shut links (waystones). Anyone can earn one: by paying, by renown,
## by serving (a post, a contract done for its town). It can be revoked (going over to the enemy, turning outlaw),
## and a greedy, dishonest person may forge one, which a checkpoint may catch.
##
## Checkpoints: settlement data "checkpoint": true. A traveller with a named person (merchant, hunter, traveller)
## passing through a checkpoint town without a "pass" seal from its owner (and not serving that owner with a post)
## may be stopped: fined, turned back, or arrested for a while. Armies are not stopped (that's war).
## Kept classes: people class data "kept": { "places": [...], "days": 1.0 } keeps people of that class within
## "days" of those places unless they hold a seal with "travel".
##
## Data "seals": {
##   kinds: { id: { rights: ["pass", "trade", "travel", "waystone"], cost, needs (renown at the faction's seat), days
##                  (how long it lasts, 0 = for life), by (the link kind a waystone right opens) } },
##   checkpoint: { stop: 0.6, fine: 0.1 (share of money), turn_back: 0.4, arrest: 0.1, arrest_days: 10 },
##   forge: { chance: 0.01, caught: 0.3 },   post_seal: kind (post holders get it), service_seal: kind (a contract
##   done for a faction's town), trade_bonus: 0.04, ask_every: 30 }
## Agents carry seals: [{ kind, faction, until, forged }]. Events: seal_granted, seal_revoked, seal_forged, stopped,
## arrested, forgery_caught.

signal seal_changed(agent_id: String, kind: String, faction: String, granted: bool)


func _cfg() -> Dictionary:
	return data.get("seals", {})


func on() -> bool:
	return not _cfg().is_empty()


func _kind(k: String) -> Dictionary:
	return _cfg().get("kinds", {}).get(k, {})


func seals_of(a: Dictionary) -> Array:
	return a.get("seals", []).filter(func(x): return int(x.until) <= 0 or int(x.until) > w.day())


## Does this person hold a right from this faction ("" = from anyone)?
func has_right(a: Dictionary, right: String, faction := "") -> bool:
	for x: Dictionary in seals_of(a):
		if (faction == "" or x.faction == faction) and _kind(x.kind).get("rights", []).has(right):
			return true
	return false


func grant(a: Dictionary, kind: String, faction: String, why := "", forged := false) -> bool:
	var kd := _kind(kind)
	if kd.is_empty() or a.is_empty() or has_seal(a, kind, faction):
		return false
	if not a.has("seals"):
		a.seals = []
	var days := int(kd.get("days", 0))
	a.seals.append({ "kind": kind, "faction": faction, "until": w.day() + days if days > 0 else 0, "forged": forged })
	if kd.get("rights", []).has("waystone"):
		w.map.give_pass(kd.get("by", "waystone"), a.id)
	if not forged:
		w.agents.remember(a, "given a %s seal by %s%s" % [kind, faction, (" (" + why + ")") if why != "" else ""])
		w.event("seal_granted", a.at, "%s is given a %s seal by %s" % [a.get("name", a.id), kind, faction],
			{ "agent": a.id, "faction": faction, "seal": kind, "why": why })
	seal_changed.emit(a.id, kind, faction, true)
	return true


func has_seal(a: Dictionary, kind: String, faction: String) -> bool:
	return seals_of(a).any(func(x): return x.kind == kind and x.faction == faction)


## Takes away every seal from one faction (or all, with ""), e.g. when they go over to the enemy.
func revoke(a: Dictionary, faction := "", why := "") -> void:
	var keep := []
	var lost := []
	for x: Dictionary in a.get("seals", []):
		if faction == "" or x.faction == faction:
			lost.append(x)
		else:
			keep.append(x)
	if lost.is_empty():
		return
	a.seals = keep
	for x: Dictionary in lost:
		var kd := _kind(x.kind)
		if kd.get("rights", []).has("waystone") and w.map.passes.has(kd.get("by", "waystone")):
			w.map.passes[kd.get("by", "waystone")].erase(a.id)
			w.map.clear_cache()
		seal_changed.emit(a.id, x.kind, x.faction, false)
	w.event("seal_revoked", a.at, "%s loses their seals%s" % [a.get("name", a.id), (": " + why) if why != "" else ""], { "agent": a.id, "faction": faction })


# --- Earning one --------------------------------------------------------------------

## A person asks a faction for a seal: free with enough renown known at its seat, else for its cost if they can pay.
func ask(a: Dictionary, kind: String, faction: String) -> bool:
	var kd := _kind(kind)
	if kd.is_empty() or has_seal(a, kind, faction) or w.factions.hostile(a.get("faction", ""), faction):
		return false
	var seat: String = w.factions.fdata(faction).get("seat", "")
	if seat == "":
		var towns := w.factions.settlements_of(faction)
		seat = towns[0] if not towns.is_empty() else ""
	if float(kd.get("needs", 0.0)) > 0.0 and w.renown.renown_at(a.id, seat) >= float(kd.needs):
		return grant(a, kind, faction, "renown")
	var cost := w.to_units(float(kd.get("cost", 0.0)))
	if cost > 0 and int(a.money) >= cost * 2:
		w.pay(a, "money", s.factions[faction], "money", cost)
		return grant(a, kind, faction, "paid")
	# Greedy and dishonest: a forgery.
	var fg: Dictionary = _cfg().get("forge", {})
	var t: Dictionary = a.get("traits", {})
	if w.rng.randf() < float(fg.get("chance", 0.0)) * float(t.get("greed", 0.5)) * (1.0 - float(t.get("honor", 0.5))):
		grant(a, kind, faction, "", true)
		w.event("seal_forged", a.at, "%s carries a forged %s seal of %s" % [a.get("name", a.id), kind, faction], { "agent": a.id, "faction": faction })
		return true
	return false


## A post holder gets their faction's seal.
func on_post(a: Dictionary, faction: String) -> void:
	if on() and _cfg().has("post_seal"):
		grant(a, _cfg().post_seal, faction, "service")


## Work done for a faction's town (a contract): the faction gives a seal.
func on_service(a: Dictionary, faction: String) -> void:
	if on() and _cfg().has("service_seal") and faction != "" and w.factions.kind(faction) == "kingdom":
		grant(a, _cfg().service_seal, faction, "service")


# --- Checkpoints and kept classes -------------------------------------------------

func _check_cfg() -> Dictionary:
	return _cfg().get("checkpoint", {})


## A group reached a stop. True when the checkpoint dealt with it (turned back or arrested): the caller stops there.
func at_stop(g: Dictionary) -> bool:
	if not on() or g.get("agent", "") == "" or not s.settlements.has(g.at) or not data.settlements[g.at].get("checkpoint", false):
		return false
	var a := w.agents.agent(g.agent)
	var owner := w.factions.owner_of(g.at)
	if a.is_empty() or owner == "" or (a.faction == owner and a.get("post", "") != ""):
		return false
	var forged := false
	for x: Dictionary in seals_of(a):
		if x.faction == owner and _kind(x.kind).get("rights", []).has("pass"):
			forged = x.forged
			if not forged:
				return false
	var c := _check_cfg()
	if forged:
		if w.rng.randf() >= float(_cfg().get("forge", {}).get("caught", 0.3)):
			return false
		revoke(a, owner, "a forged seal")
		w.event("forgery_caught", g.at, "%s is caught at %s with a forged seal" % [a.get("name", a.id), g.at], { "agent": a.id, "faction": owner })
		return _arrest(g, a, owner, c)
	if w.rng.randf() >= float(c.get("stop", 0.6)):
		return false
	var fine := LifeWorld.share_units(int(a.money), float(c.get("fine", 0.1)))
	if s.factions.has(owner):
		w.pay(a, "money", s.factions[owner], "money", fine)
	else:
		w.add_money(a, "money", -fine)
	var roll := w.rng.randf()
	if roll < float(c.get("arrest", 0.1)):
		return _arrest(g, a, owner, c)
	var turned := roll < float(c.get("arrest", 0.1)) + float(c.get("turn_back", 0.4))
	w.event("stopped", g.at, "%s is stopped at %s for want of a seal%s" % [a.get("name", a.id), g.at, ", and turned back" if turned else ""],
		{ "agent": a.id, "faction": owner, "fine": w.coins(fine), "turned": turned })
	w.agents.remember(a, "stopped at %s without a seal" % g.at)
	# Next time: ask for one.
	ask(a, _cfg().get("service_seal", "pass") if _kind("pass").is_empty() else "pass", owner)
	if turned:
		w.factions.go_home(g)
		return true
	return false


## Adds units (whole units, docs/19) to a faction's money.
func st_money(faction: String, units: int) -> void:
	if s.factions.has(faction):
		w.add_money(s.factions[faction], "money", units)


func _arrest(g: Dictionary, a: Dictionary, owner: String, c: Dictionary) -> bool:
	w.factions.remove(g)
	a.state = "injured"   # held: out of the world for a while
	a.until = w.day() + int(c.get("arrest_days", 10))
	w.agents.note(a)
	a.at = g.at
	w.agents.remember(a, "held at %s" % g.at)
	w.event("arrested", g.at, "%s is held at %s" % [a.get("name", a.id), g.at], { "agent": a.id, "faction": owner })
	return true


## May this person go to this place (a kept class without a travel seal stays near its places)?
func may_go(a: Dictionary, to: String) -> bool:
	if not on():
		return true
	var kept: Dictionary = data.get("people", {}).get("classes", {}).get(a.get("class", ""), {}).get("kept", {})
	if kept.is_empty() or has_right(a, "travel"):
		return true
	for p: String in kept.get("places", []):
		if w.map.days(p, to) <= float(kept.get("days", 1.0)):
			return true
	return false


## Better prices for a merchant with a trade seal from the town's owner.
func trade_factor(a: Dictionary, place: String) -> float:
	if on() and has_right(a, "trade", w.factions.owner_of(place)):
		return 1.0 + float(_cfg().get("trade_bonus", 0.04))
	return 1.0


## Shut links this person may use (a waystone seal): route as them, not as their faction.
func route_as(agent_id: String) -> String:
	var a := w.agents.agent(agent_id)
	return agent_id if not a.is_empty() and has_right(a, "waystone") else ""


func daily() -> void:
	if not on() or w.day() % int(_cfg().get("ask_every", 30)) != 11:
		return
	# Merchants with money ask the lords whose checkpoints they keep meeting (from memory) for a pass.
	for a: Dictionary in s.agents.values():
		if a.role != "merchant" or a.state != "idle":
			continue
		for m: String in a.memory.slice(-6):
			if m.contains("without a seal"):
				var place: String = m.split("stopped at ")[1].split(" ")[0] if m.contains("stopped at ") else ""
				var owner := w.factions.owner_of(place)
				if owner != "" and not has_right(a, "pass", owner):
					ask(a, "trade" if not _kind("trade").is_empty() else "pass", owner)
