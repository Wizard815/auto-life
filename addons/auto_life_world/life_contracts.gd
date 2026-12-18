class_name LifeContracts
extends LifeModule
## How a town answers a threat: the response ladder.
##
## Every day each settlement looks at its own place and the sites it cares for. A raid or a fallen site there makes a
## THREAT against the lair behind it. The town guesses the lair's strength (it can be wrong) and climbs:
##   1. guards    enough spare guards? send them (the town is weaker while they're away)
##   2. contract  post a job on the town's board: a reward, and a "needs at least" strength. NPC mercenaries and
##                adventurers in reach weigh reward, danger, fame and grudges; a player can take it too.
##                Unanswered, the reward climbs every day; merchants who were robbed add their own bounty.
##   3. lord      still unanswered after escalate_days: the town asks its lord. The lord may send an army, or refuse
##                (busy with a war, not loyal enough, too weak). Refused: ask again later. The contract stays up.
## A failed attempt teaches the town: the guess goes up, and so does the reward.
##
## Player API: contracts_at(place), accept(cid, actor), and the game calls w.report_lair_cleared(place, actor)
## when the player wipes the lair on screen. Whoever clears the target is paid (contract_paid signal).

func setup() -> void:
	s.threats = {}
	s.contracts = {}


func rules(id: String, default: float) -> float:
	return float(data.get("contract_rules", {}).get(id, default))


# --- Player / UI ----------------------------------------------------------------

## Open contracts on boards within reach_days of place.
func contracts_at(place: String, reach_days := 0.0) -> Array:
	return s.contracts.values().filter(func(c): return c.state == "open" and w.map.days(place, c.town) <= reach_days)


func accept(cid: String, actor: String) -> bool:
	var c: Dictionary = s.contracts.get(cid, {})
	if c.is_empty() or c.state != "open":
		return false
	c.state = "taken"
	c.taker = actor
	c.taken_day = w.day()
	c.player = not s.agents.has(actor)
	w.event("contract_taken", c.town, "%s takes the job against %s at %s" % [actor, c.faction, c.target], { "contract": cid, "actor": actor })
	return true


## A player gives up (or the game says they did nothing for too long).
func abandon(cid: String) -> void:
	var c: Dictionary = s.contracts.get(cid, {})
	if c.get("state", "") == "taken":
		c.state = "open"
		c.taker = ""


# --- The day ----------------------------------------------------------------------

func daily() -> void:
	_scan()
	for key: String in s.threats.keys():
		_step(key, s.threats[key])
	for cid: String in s.contracts:
		var c: Dictionary = s.contracts[cid]
		if c.state == "taken" and c.player and w.day() - int(c.taken_day) > int(rules("player_hold_days", 20)):
			c.state = "open"
			c.taker = ""
			w.event("contract_reopened", c.town, "nobody has dealt with %s; the job is posted again" % c.target, { "contract": cid })


func _scan() -> void:
	var since := int(s.hour) - 3 * 24
	var recent := []
	for i in range(s.events.size() - 1, -1, -1):
		if int(s.events[i].hour) < since:
			break
		if s.events[i].kind in ["raid", "raid_failed", "site_overrun"]:
			recent.push_front(s.events[i])
	if recent.is_empty():
		return
	for town: String in s.settlements:
		var watched: Array = [town]
		for id: String in w.sites.sites_of_town(town):
			watched.append(w.sites.site_data(id).place)
		for e: Dictionary in recent:
			if not watched.has(e.place):
				continue
			var lair: String = e.get("lair", "")
			if lair == "" and e.has("site"):
				lair = s.sites[e.site].lair
			if lair == "" or not s.lairs.has(lair):
				continue
			var key := town + "|" + lair
			if not s.threats.has(key):
				var guess := w.factions.lair_strength(lair) * w.rng.randf_range(0.7, 1.3)
				s.threats[key] = { "town": town, "lair": lair, "faction": s.lairs[lair].faction, "guess": guess,
					"state": "new", "since": w.day(), "contract": "", "asked": -999, "losses": 0 }
				w.event("threat", town, "%s fears the %s at %s (about %d strong)" % [town, s.lairs[lair].faction, lair, int(guess)],
					{ "lair": lair })
			if e.kind == "raid":
				s.threats[key].losses = int(s.threats[key].losses) + 1


func _step(key: String, t: Dictionary) -> void:
	if t.state == "done":
		return
	var town: String = t.town
	var st: Dictionary = s.settlements.get(town, {})
	var margin := rules("margin", 1.3)
	match t.state:
		"new":
			var spare := float(st.guards) * rules("guard_share", 0.5)
			var spare_power := spare * w.factions.might(st.owner)
			if spare_power >= float(t.guess) * margin and st.owner != "":
				st.guards = float(st.guards) - spare
				w.factions.send(st.owner, "guards", town, t.lair, spare, "clear", { "threat": key })
				w.event("guards_sent", town, "%s sends %d guards against %s" % [town, int(spare), t.lair], { "lair": t.lair })
				t.state = "guards"
			else:
				_post(key, t)
		"posted", "lord":
			var c: Dictionary = s.contracts[t.contract]
			if c.state == "open":
				var cap := w.coins(st.get("treasury", 0)) * rules("max_treasury_share", 0.7)
				c.reward = minf(maxf(cap, float(c.reward)), float(c.reward) * (1.0 + rules("raise_per_day", 0.06)) + float(t.losses) * rules("per_loss", 10.0))
				t.losses = 0
			if t.state == "posted" and c.state == "open" and w.day() - int(c.posted_day) >= int(rules("escalate_days", 8)) \
					and w.day() - int(t.asked) >= int(rules("ask_again_days", 12)):
				_ask_lord(key, t)


func _post(key: String, t: Dictionary) -> void:
	var st: Dictionary = s.settlements[t.town]
	var cid := "c%d" % w.new_id()
	var reward := minf(w.coins(st.treasury) * rules("max_treasury_share", 0.7), rules("base_reward", 100.0) + float(t.guess) * rules("reward_per_strength", 6.0))
	s.contracts[cid] = { "id": cid, "town": t.town, "target": t.lair, "faction": t.faction, "kind": "clear_lair",
		"reward": reward, "needs": float(t.guess) * rules("margin", 1.3), "posted_day": w.day(), "state": "open",
		"taker": "", "taken_day": -1, "player": false, "threat": key, "bounty_from": [] }
	t.contract = cid
	t.state = "posted"
	w.event("contract_posted", t.town, "%s posts a job: clear the %s at %s, reward %d" % [t.town, t.faction, t.lair, int(reward)],
		{ "contract": cid, "lair": t.lair })


func _ask_lord(key: String, t: Dictionary) -> void:
	t.asked = w.day()
	var owner: String = s.settlements[t.town].owner
	var lord := w.agents.lord_of(owner)
	var answer := w.agents.lord_answers_call(lord, owner, float(t.guess) * rules("margin", 1.3), t.town)
	if answer.is_empty():
		w.event("lord_refused", t.town, "%s's call for help is refused by %s (%s)" % [t.town, lord if lord != "" else owner,
			w.agents.last_reason], { "lair": t.lair, "lord": lord })
		return
	var from: String = answer.from
	s.factions[owner].pool = float(s.factions[owner].pool) - float(answer.men)
	w.factions.send(owner, "army", from, t.lair, float(answer.men), "clear", { "threat": key, "agent": "" })
	t.state = "lord"
	w.event("lord_sends", t.town, "%s sends %d men from %s against %s" % [lord if lord != "" else owner, int(answer.men), from, t.lair],
		{ "lair": t.lair, "lord": lord })


## NPCs: the best open contract for this agent, or {}.
func best_for(agent: Dictionary) -> Dictionary:
	var best := {}
	var best_score := 0.0
	var power := float(agent.power)
	for cid: String in s.contracts:
		var c: Dictionary = s.contracts[cid]
		if c.state != "open":
			continue
		var reach := w.map.days(agent.at, c.town) + w.map.days(c.town, c.target)
		if reach > float(agent.get("reach", 8.0)):
			continue
		var bravery := float(agent.traits.get("bravery", 0.5))
		if power < float(c.needs) * (1.0 - 0.35 * bravery):
			continue
		if float(c.reward) < float(agent.get("min_fee", 0.0)):
			continue
		var danger := float(c.needs) / maxf(1.0, power)
		var grudge := float(agent.get("grudges", {}).get(c.faction, 0.0))
		var score := float(c.reward) * (0.5 + float(agent.traits.get("greed", 0.5))) / (1.0 + reach * 0.15)
		score += float(c.needs) * 3.0 * bravery + grudge * 50.0
		score -= float(c.reward) * danger * (1.0 - bravery) * 0.6
		if score > best_score:
			best_score = score
			best = c
	return best


## A merchant with a grudge puts money on contracts against that faction. amount: units, from the agent's money
## (the reward, in coins, grows by as much).
func add_bounty(agent: Dictionary, faction: String, amount: int) -> bool:
	for cid: String in s.contracts:
		var c: Dictionary = s.contracts[cid]
		if c.faction == faction and c.state == "open" and w.map.days(agent.at, c.town) <= 6.0 and not c.bounty_from.has(agent.id):
			c.reward = float(c.reward) + w.coins(amount)
			c.bounty_from.append(agent.id)
			w.add_money(agent, "money", -amount)
			w.event("bounty", c.town, "%s adds %d to the job against %s" % [agent.id, int(w.coins(amount)), c.target], { "agent": agent.id, "contract": cid })
			return true
	return false


# --- Results ----------------------------------------------------------------------

func clear_result(g: Dictionary, won: bool, found_nothing: bool) -> void:
	if won or found_nothing:
		return
	clear_failed(g)


## A group sent against a lair lost (at the lair, or met on the road).
func clear_failed(g: Dictionary) -> void:
	if g.threat != "" and s.threats.has(g.threat):
		var t: Dictionary = s.threats[g.threat]
		if s.lairs.has(t.lair):
			t.guess = maxf(float(t.guess) * 1.3, w.factions.lair_strength(t.lair))
		if t.state == "guards" or t.state == "lord":
			if t.contract == "":
				_post(g.threat, t)
			else:
				t.state = "posted"
				s.contracts[t.contract].needs = float(t.guess) * rules("margin", 1.3)
	if g.contract != "" and s.contracts.has(g.contract):
		var c: Dictionary = s.contracts[g.contract]
		if c.state == "taken":
			c.state = "open"
			c.taker = ""
			c.reward = float(c.reward) * 1.2
			var t2: Dictionary = s.threats.get(c.threat, {})
			if not t2.is_empty() and s.lairs.has(t2.lair):
				t2.guess = maxf(float(t2.guess) * 1.3, w.factions.lair_strength(t2.lair))
				c.needs = float(t2.guess) * rules("margin", 1.3)


## The lair is gone (by anyone). Every contract on it pays whoever did it, if they took it or it was still open.
func lair_gone(place: String, by: String) -> void:
	for key: String in s.threats.keys():
		var t: Dictionary = s.threats[key]
		if t.lair != place or t.state == "done":
			continue
		t.state = "done"
		if t.contract == "":
			continue
		var c: Dictionary = s.contracts[t.contract]
		if c.state == "done":
			continue
		var paid_to := ""
		if c.state == "taken" and c.taker == by:
			paid_to = by
		elif c.state == "open" or c.taker == by:
			paid_to = by
		c.state = "done" if paid_to != "" else "void"
		if paid_to == "" or paid_to == "hunger" or s.factions.has(paid_to):
			if paid_to != "":
				c.state = "void"
			continue
		var st: Dictionary = s.settlements[c.town]
		var amount := mini(w.to_units(float(c.reward)), int(st.treasury) + w.to_units(float(c.reward) * 0.3))
		w.add_money(st, "treasury", -amount)
		c.paid = amount   # units
		if s.agents.has(paid_to):
			w.agents.paid(paid_to, amount, c)   # the treasury pays the agent: the same units
		w.event("contract_done", c.town, "%s is paid %d for clearing %s" % [paid_to, int(w.coins(amount)), place], { "contract": c.id, "actor": paid_to, "major": true })
		w.add_reputation(paid_to, s.settlements[c.town].owner, rules("reputation_per_job", 5.0))
		w.contract_paid.emit(c.id, paid_to, w.coins(amount))   # in coins, as before
	# Forget threats from this lair, so a new band moving in later is noticed afresh.
	for key: String in s.threats.keys():
		if s.threats[key].lair == place:
			s.threats.erase(key)
