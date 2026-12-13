class_name LifeFactions
extends LifeModule
## Factions, settlements, lairs, travelling groups, battles and wars.
##
## Faction kinds (data "factions": { id: {...} }):
##   kingdom  holds settlements, recruits men from them, sends armies at its enemies (data "wars"), answers calls
##            for help (LifeContracts asks its lord). Fields: might, pool, recruit_per_town, army_fraction, war_range,
##            aggression, margin, lord, seat. "alive": false starts it fallen (a pretender house; with rules.revive_fallen
##            its old towns can rise for it).
##   monster  lives in lairs. Lairs EAT: every member needs goods each day (needs). Fed lairs grow, starving ones
##            shrink, hungry ones raid sites and villages in reach for what they need, and take over sites they keep
##            raiding (then they also live off them). Fields: might, needs, growth, starve, cap, raid_range,
##            raid_fraction, raid_hunger, carry, keeps_site_share. Monsters fight everyone but themselves.
##   bandit   the same as monster (rōnin bands, brigands), only named differently for the data.
##   free     merchants, mercenaries, adventurers (their groups belong to it). Hostile only to monsters by default.
##   player   a player band or house: just another faction, so all hostility and ownership rules cover it.
##
## Groups travel the map hour by hour: { id, faction, kind, strength, at, path, leg_left, job, target, home, cargo,
## agent, contract, threat, returning, shown_by }. Hostile groups standing at the same place fight. Jobs: trade,
## travel, raid, attack (a settlement), clear (a lair), settle (found a lair / reinforce), return.

const FIGHTERS := ["raid", "attack", "clear", "settle", "patrol", "siege", "roam", "lie_in_wait", "take", "relic"]


func setup() -> void:
	s.factions = {}
	for id: String in data.get("factions", {}):
		var fd: Dictionary = data.factions[id]
		s.factions[id] = { "pool": float(fd.get("pool", 0)), "money": float(fd.get("money", 0)), "alive": fd.get("alive", true) }
	s.settlements = {}
	for id: String in data.get("settlements", {}):
		var sd: Dictionary = data.settlements[id]
		s.settlements[id] = { "owner": sd.get("owner", ""), "guards": float(sd.get("guards", 10)),
			"treasury": float(sd.get("treasury", 200)), "taken_day": -999, "unrest": 0.0, "founder": sd.get("owner", "") }
		# A town that starts the world already wrecked ("start_ruined": days left to rebuild).
		if sd.has("start_ruined"):
			s.settlements[id].ruined_from = 0
			s.settlements[id].ruined_until = int(sd.start_ruined)
			s.settlements[id].unrest = 0.8
	s.lairs = {}
	for l: Dictionary in data.get("lairs", []):
		make_lair(l.place, l.faction, float(l.members), false)
	s.wars = []
	for pair: Array in data.get("wars", []):
		s.wars.append(pair.duplicate())
	s.posts = {}
	_setup_feelings()


# --- Feelings between nations ---------------------------------------------------------
## Each kingdom can hate one nation and like one (owner, 2026-12-08): faction data "likes"/"hates": { faction: 0..1 },
## or data diplomacy "feelings": { "random": true, "min": 0.1, "max": 1.0 } to pick one of each at random every
## new world (the same nation may be both liked and hated by different kingdoms, or even by one).
## Hate makes war likelier, peace harder, and its towns the first target; liking does the opposite.

func _setup_feelings() -> void:
	s.feelings = {}
	var cfg: Dictionary = data.get("diplomacy", {}).get("feelings", {})
	var kings: Array = data.get("factions", {}).keys().filter(func(f): return kind(f) == "kingdom" and data.factions[f].get("alive", true))
	kings.sort()
	for f: String in kings:
		var fd := fdata(f)
		var row := { "likes": fd.get("likes", {}).duplicate(), "hates": fd.get("hates", {}).duplicate() }
		if cfg.get("random", false) and kings.size() > 1:
			var others := kings.filter(func(o): return o != f)
			var lo := float(cfg.get("min", 0.1))
			var hi := float(cfg.get("max", 1.0))
			var h: String = others[w.rng.randi() % others.size()]
			var l: String = others[w.rng.randi() % others.size()]
			row.hates[h] = snappedf(w.rng.randf_range(lo, hi), 0.01)
			row.likes[l] = snappedf(w.rng.randf_range(lo, hi), 0.01)
		if not row.likes.is_empty() or not row.hates.is_empty():
			s.feelings[f] = row


## -1 (hate) .. 1 (like): how f feels about other (likes minus hates; a nation can be both).
func feeling(f: String, other: String) -> float:
	var row: Dictionary = s.get("feelings", {}).get(f, {})
	return float(row.get("likes", {}).get(other, 0.0)) - float(row.get("hates", {}).get(other, 0.0))


func hate(f: String, other: String) -> float:
	return float(s.get("feelings", {}).get(f, {}).get("hates", {}).get(other, 0.0))


func like(f: String, other: String) -> float:
	return float(s.get("feelings", {}).get(f, {}).get("likes", {}).get(other, 0.0))


# --- Questions --------------------------------------------------------------------

func fdata(f: String) -> Dictionary:
	var d: Dictionary = data.get("factions", {}).get(f, {})
	if d.is_empty() and s.has("founded"):
		return s.founded.get(f, {})
	return d


func kind(f: String) -> String:
	return fdata(f).get("kind", "free")


## Monsters and bandits: live in lairs, eat, raid, fight everyone but their own.
func lairfolk(f: String) -> bool:
	return kind(f) in ["monster", "bandit"]


func might(f: String) -> float:
	return float(fdata(f).get("might", 1.0))


func owner_of(place: String) -> String:
	return s.settlements.get(place, {}).get("owner", "")


func settlements_of(f: String) -> Array:
	return s.settlements.keys().filter(func(p): return s.settlements[p].owner == f)


func is_occupied(place: String) -> bool:
	return s.settlements.has(place) and w.day() - int(s.settlements[place].taken_day) < 10


func at_war(f: String) -> bool:
	for pair: Array in s.wars:
		if pair.has(f):
			return true
	return false


func enemies_of(f: String) -> Array:
	var out := []
	for pair: Array in s.wars:
		if pair[0] == f:
			out.append(pair[1])
		elif pair[1] == f:
			out.append(pair[0])
	return out


func hostile(a: String, b: String) -> bool:
	if a == b or a == "" or b == "":
		return false
	if s.hostility.has(a + "|" + b):
		return bool(s.hostility[a + "|" + b])
	if lairfolk(a) or lairfolk(b):
		return true
	if enemies_of(a).has(b):
		return true
	return fdata(a).get("hostile", []).has(b) or fdata(b).get("hostile", []).has(a)


func guards_posted(place: String) -> float:
	return float(s.posts.get(place, 0.0))


func lair_strength(place: String) -> float:
	var l: Dictionary = s.lairs.get(place, {})
	if l.is_empty():
		return 0.0
	return float(l.members) * might(l.faction) * gear_bonus(l) * float(data.get("rules", {}).get("lair_bonus", 1.2))


## How much better armed a lair is from what it has made or bought: 1 + sum(gear * its bonus) per member, capped.
func gear_bonus(l: Dictionary) -> float:
	var fd := fdata(l.faction)
	var bonus := 0.0
	for item: String in l.get("gear", {}):
		bonus += float(l.gear[item]) * float(fd.get("gear", {}).get(item, {}).get("bonus", 0.0))
	return 1.0 + minf(float(fd.get("max_gear_bonus", 1.0)), bonus / maxf(1.0, float(l.members)))


func group(id: int) -> Dictionary:
	for g: Dictionary in s.groups:
		if int(g.id) == id:
			return g
	return {}


func group_place(g: Dictionary) -> String:
	return g.at


func groups_of(f: String, job := "") -> Array:
	return s.groups.filter(func(g): return g.faction == f and (job == "" or g.job == job))


## Off-screen fight by dice: { a_wins, a_left, b_left } (strength left on each side).
func battle(a: float, b: float) -> Dictionary:
	var luck := w.rule("fight_luck", 0.3)
	var ra := a * w.rng.randf_range(1.0 - luck, 1.0 + luck)
	var rb := b * w.rng.randf_range(1.0 - luck, 1.0 + luck)
	if b <= 0.0:
		return { "a_wins": true, "a_left": a, "b_left": 0.0 }
	var a_wins := ra > rb
	var ratio := minf(1.0, (rb / maxf(ra, 0.01)) if a_wins else (ra / maxf(rb, 0.01)))
	var win_left := (a if a_wins else b) * (1.0 - 0.5 * ratio)
	var lose_left := (b if a_wins else a) * w.rng.randf_range(0.0, 0.3)
	return { "a_wins": a_wins, "a_left": win_left if a_wins else lose_left, "b_left": lose_left if a_wins else win_left }


# --- Groups -----------------------------------------------------------------------

## A new group leaves from -> to. Returns it, or {} when there is no way.
func send(faction: String, kind_name: String, from: String, to: String, strength: float, job: String, extra := {}) -> Dictionary:
	# A person with a waystone seal travels their own shut links (LifeSeals).
	var who := faction
	if extra.get("agent", "") != "" and w.seals.route_as(extra.agent) != "":
		who = extra.agent
		extra = extra.duplicate()
		extra.route_as = who
	var way := w.map.route(from, to, who)
	if way.is_empty():
		return {}
	var path: Array = way.stops.duplicate()
	path.pop_front()
	var g := { "id": w.new_id(), "faction": faction, "kind": kind_name, "strength": strength, "at": from, "path": path,
		"leg_left": 0.0, "job": job, "target": to, "home": from, "cargo": {}, "agent": "", "contract": "", "threat": "",
		"returning": false, "shown_by": "", "left_day": w.day(), "leg_total": 0.0, "changed": w.hour, "wait_until": -1 }
	g.merge(extra, true)
	s.groups.append(g)
	w.renown.army_leaves(g)
	if path.is_empty():
		_arrive(g)
	return g


func go_home(g: Dictionary) -> void:
	g.returning = true
	g.job = "return"
	g.target = g.home
	var way := w.map.route(g.at, g.home, g.get("route_as", g.faction))
	if way.is_empty() or g.at == g.home:
		g.path = []
		_arrive(g)
		return
	g.path = way.stops.duplicate()
	g.path.pop_front()


func remove(g: Dictionary) -> void:
	if s.groups.has(g):
		s.groups.erase(g)
		s.removed.append({ "id": int(g.id), "hour": w.hour })
		w.renown.release(g)
		while s.removed.size() > 0 and int(s.removed[0].hour) < w.hour - 24 * 30:
			s.removed.pop_front()


## The group was beaten (by the sim or by the game via hand_back).
func group_lost(g: Dictionary, by: String) -> void:
	remove(g)
	w.risings.on_loss(g.faction, g, by)
	_remains(g)
	if g.agent != "":
		w.agents.group_lost(g, by)
	if g.contract != "" or g.threat != "":
		w.contracts.clear_failed(g)
	if g.kind == "caravan":
		w.agents.caravan_lost(g, by)
	if g.has("dungeon"):
		w.dungeons.group_lost(g)


func hourly() -> void:
	for g: Dictionary in s.groups.duplicate():
		if g.shown_by != "" or not s.groups.has(g):
			continue
		if float(g.leg_left) > 0.0:
			g.leg_left = float(g.leg_left) - w.weather.pace(g)   # 1.0 without weather; snow and storms slow, 0 = snowed in
			if float(g.leg_left) <= 0.0:
				var was: String = g.at
				g.at = g.path.pop_front()
				g.changed = w.hour
				w.gossip.group_moved(g, was, g.at)
				# A checkpoint may stop a traveller without a seal (LifeSeals).
				if w.seals.at_stop(g):
					continue
				if g.path.is_empty():
					_arrive(g)
		elif not g.path.is_empty():
			var next: String = g.path[0]
			var who: String = g.get("route_as", g.faction)
			var leg := w.map.leg_days(g.at, next, who)
			if not w.map.can_pass(g.at, next, who) or leg == INF:
				var way := w.map.route(g.at, g.target, who)
				if way.is_empty():
					go_home(g)
				else:
					g.path = way.stops.duplicate()
					g.path.pop_front()
				continue
			g.leg_left = leg * 24.0
			g.leg_total = g.leg_left
			g.changed = w.hour
		elif int(g.get("wait_until", -1)) >= 0 and w.hour >= int(g.wait_until):
			g.wait_until = -1
			go_home(g)
	_meetings()


func _meetings() -> void:
	var by_place := {}
	for g: Dictionary in s.groups:
		if float(g.leg_left) <= 0.0 and g.shown_by == "":
			if not by_place.has(g.at):
				by_place[g.at] = []
			by_place[g.at].append(g)
	for place: String in by_place:
		var here: Array = by_place[place]
		for a: Dictionary in here:
			for b: Dictionary in here:
				if int(a.id) < int(b.id) and s.groups.has(a) and s.groups.has(b) and hostile(a.faction, b.faction) \
						and (FIGHTERS.has(a.job) or FIGHTERS.has(b.job)):
					_clash(a, b, place)


func _clash(a: Dictionary, b: Dictionary, place: String) -> void:
	var men_a := float(a.strength)
	var men_b := float(b.strength)
	var lead_a := w.renown.lead(a)
	var lead_b := w.renown.lead(b)
	var r := battle(men_a * might(a.faction) * lead_a, men_b * might(b.faction) * lead_b)
	var win: Dictionary = a if r.a_wins else b
	var lose: Dictionary = b if r.a_wins else a
	w.renown.after_battle(a, r.a_wins, men_a, place, b)
	w.renown.after_battle(b, not r.a_wins, men_b, place, a)
	win.strength = (r.a_left if r.a_wins else r.b_left) / (might(win.faction) * (lead_a if r.a_wins else lead_b))
	for good: String in lose.cargo:
		win.cargo[good] = float(win.cargo.get(good, 0.0)) + float(lose.cargo[good])
	w.event("clash", place, "%s %s beat %s %s near %s" % [win.faction, win.kind, lose.faction, lose.kind, place],
		{ "winner": win.faction, "loser": lose.faction, "loser_agent": lose.agent, "winner_agent": win.agent })
	group_lost(lose, win.faction if win.agent == "" else win.agent)
	if win.job == "raid" and not win.cargo.is_empty():
		go_home(win)


func _arrive(g: Dictionary) -> void:
	match g.job:
		"return":
			if g.has("warlord"):
				w.risings.host_home(g)
			_disband(g)
		"trade", "travel":
			w.agents.arrived(g)
		"raid":
			_raid_arrive(g)
		"attack":
			_attack_arrive(g)
		"clear":
			_clear_arrive(g)
		"settle":
			_settle_arrive(g)
		"take":
			w.plans.take_arrive(g)
		"relic":
			w.relics.team_arrive(g)
		"roam", "patrol", "prowl":
			g.wait_until = w.hour + int(g.get("wait_hours", 24))
		"ambush":
			g.job = "lie_in_wait"
			g.wait_until = w.hour + int(g.get("wait_hours", 48))
		_:
			go_home(g)


func _disband(g: Dictionary) -> void:
	remove(g)
	if g.agent != "":
		w.agents.arrived(g)
		return
	if lairfolk(g.faction) and not _roam(g.faction).is_empty() and not (s.lairs.has(g.home) and s.lairs[g.home].faction == g.faction) \
			and not s.settlements.has(g.home):
		_rehome(g, "homeless")
		return
	if s.lairs.has(g.home) and s.lairs[g.home].faction == g.faction:
		var l: Dictionary = s.lairs[g.home]
		if g.job == "return" and g.kind == "prowlers":
			l.prowl = maxf(0.0, float(l.get("prowl", 0.0)) - float(g.strength))
		l.members = float(l.members) + float(g.strength)
		l.out = maxf(0.0, float(l.out) - float(g.get("members", g.strength)))
		for good: String in g.cargo:
			l.stock[good] = float(l.stock.get(good, 0.0)) + float(g.cargo[good])
	elif s.settlements.has(g.home) and owner_of(g.home) == g.faction:
		if g.kind == "guards":
			s.settlements[g.home].guards = float(s.settlements[g.home].guards) + float(g.strength)
		else:
			s.factions[g.faction].pool = float(s.factions[g.faction].pool) + float(g.strength)
	elif s.factions.has(g.faction):
		s.factions[g.faction].pool = float(s.factions[g.faction].pool) + float(g.strength)


# --- Lairs (monster factions) -----------------------------------------------------

func make_lair(place: String, faction: String, members: float, tell := true) -> void:
	s.lairs[place] = { "faction": faction, "members": members, "stock": {}, "out": 0.0, "founded": w.day(), "hunger": 0.0 }
	for g: String in fdata(faction).get("needs", {}):
		s.lairs[place].stock[g] = members * float(fdata(faction).needs[g]) * 3.0
	if tell:
		w.event("lair_founded", place, "%s make a lair at %s (%d strong)" % [faction, place, int(members)], { "faction": faction })


func destroy_lair(place: String, by: String) -> void:
	if not s.lairs.has(place):
		return
	var f: String = s.lairs[place].faction
	s.lairs.erase(place)
	w.risings.on_loss(f)
	w.event("lair_cleared", place, "the %s lair at %s is destroyed by %s" % [f, place, by], { "faction": f, "by": by })
	w.sites.free_sites_of_lair(place, by)
	w.contracts.lair_gone(place, by)
	# Its raiders out in the world scatter (with "roam", they look for a new home when they get back; see _rehome).
	var keep := str(_roam(f).get("homeless", "scatter" if _roam(f).is_empty() else "join")) != "scatter"
	for g: Dictionary in s.groups.duplicate():
		if g.home == place and g.faction == f and not keep:
			remove(g)


func _lairs_daily() -> void:
	for place: String in s.lairs.keys():
		var l: Dictionary = s.lairs[place]
		var fd := fdata(l.faction)
		var hunger := 0.0
		var needs: Dictionary = fd.get("needs", {})
		# Overrun sites feed the lair a share of what they make.
		for id: String in s.sites:
			if s.sites[id].lair == place:
				for good: String in w.sites.site_data(id).get("produces", {}):
					l.stock[good] = float(l.stock.get(good, 0.0)) + float(w.sites.site_data(id).produces[good]) * float(fd.get("keeps_site_share", 0.3))
		for good: String in needs:
			var want := float(l.members) * float(needs[good])
			var have := float(l.stock.get(good, 0.0))
			l.stock[good] = maxf(0.0, have - want)
			hunger += clampf(1.0 - have / maxf(0.01, want * 4.0), 0.0, 1.0)
		hunger /= maxf(1.0, needs.size())
		l.hunger = hunger
		var cap := float(fd.get("cap", 100))
		if hunger < 0.35:
			l.members = minf(cap, float(l.members) * (1.0 + float(fd.get("growth", 0.02))))
		elif hunger > 0.8:
			l.members = float(l.members) * (1.0 - float(fd.get("starve", 0.03)))
		if float(l.members) + float(l.out) + float(l.get("prowl", 0.0)) < 2.0:
			s.lairs.erase(place)
			w.event("lair_starved", place, "the %s at %s starve and scatter" % [l.faction, place], { "faction": l.faction })
			w.sites.free_sites_of_lair(place, "hunger")
			w.contracts.lair_gone(place, "hunger")
			continue
		_lair_uses(place, l, fd)
		# raid_chance (per day, default always) x raid_seasons { season: multiplier }: tides, festivals, winters.
		var chance := float(fd.get("raid_chance", 1.0)) * float(fd.get("raid_seasons", {}).get(w.season(), 1.0))
		if float(l.out) <= 0.0 and hunger > float(fd.get("raid_hunger", 0.25)) and w.rng.randf() < chance:
			_lair_raid(place, l, fd)
		# Full and crowded: some leave to found a new lair (the problem spreads if nobody deals with it).
		if float(l.members) >= cap * 0.95 and w.rng.randf() < float(fd.get("swarm_chance", 0.05)):
			_swarm(place, l, fd)
		if fd.has("roam"):
			_prowl(place, l, fd.roam)
	_deadlines()


## What a lair does with its loot beyond eating it (data per faction, so each kind of monster acts its own way):
##   "crafts": [{ "in": {good: qty}, "out": item, "per_day": n }]   e.g. ore -> crude blades (a raider lair arms up)
##   "gear":   { item: { "bonus": strength per item per member } }  what each item is worth in a fight
##   "fence":  { "places": [...], "goods": [...], "keep_days": 10 }  sell spare loot at a black market for money
##   "buys":   [{ "item", "cost", "max" }]                            spend money: magic, guns, hired muscle
## A lair left alone gets better armed over time, and a smart one turns raids into money and magic.
func _lair_uses(place: String, l: Dictionary, fd: Dictionary) -> void:
	l.gear = l.get("gear", {})
	l.money = float(l.get("money", 0.0))
	for c: Dictionary in fd.get("crafts", []):
		var n := float(c.get("per_day", 1.0))
		for g: String in c.get("in", {}):
			n = minf(n, float(l.stock.get(g, 0.0)) / float(c.in[g]))
		if n < 0.1:
			continue
		for g: String in c.get("in", {}):
			l.stock[g] = float(l.stock[g]) - float(c.in[g]) * n
		var before := int(float(l.gear.get(c.out, 0.0)) / maxf(1.0, float(l.members)) * 1.5)
		l.gear[c.out] = float(l.gear.get(c.out, 0.0)) + n
		if int(float(l.gear[c.out]) / maxf(1.0, float(l.members)) * 1.5) > before:
			w.event("lair_armed", place, "the %s at %s are better armed (%s)" % [l.faction, place, c.out], { "faction": l.faction, "item": c.out })
	var fence: Dictionary = fd.get("fence", {})
	for g: String in fence.get("goods", []):
		var keep := float(l.members) * float(fd.get("needs", {}).get(g, 0.0)) * float(fence.get("keep_days", 10))
		var extra := float(l.stock.get(g, 0.0)) - keep
		if extra < 2.0:
			continue
		# The nearest fence in reach that deals in this good.
		for market: String in fence.get("places", []):
			if not w.economy.has_market(market) or not s.markets[market].price.has(g) \
					or w.map.days(place, market) > float(fd.get("raid_range", 4.0)) * 1.5:
				continue
			l.stock[g] = keep
			w.economy.add_stock(market, g, extra)
			l.money = float(l.money) + extra * w.economy.price(market, g) * float(fence.get("cut", 0.5))
			w.event("fenced", market, "stolen %s turns up for sale in %s" % [g, market], { "faction": l.faction, "lair": place, "good": g })
			break
	for b: Dictionary in fd.get("buys", []):
		if float(l.money) >= float(b.cost) and float(l.gear.get(b.item, 0.0)) < float(b.get("max", 99)):
			l.money = float(l.money) - float(b.cost)
			l.gear[b.item] = float(l.gear.get(b.item, 0.0)) + 1.0
			w.event("lair_bought", place, "the %s at %s get %s" % [l.faction, place, b.item], { "faction": l.faction, "item": b.item })


# --- Home, range and return (research report #16) -------------------------------------------------
## A lair faction's "roam": { range_days, prowl, prowl_share, linger_hours, prowl_kinds, return_days, late, homeless }:
##   range_days    the lair's home range: raids (and prowls) go no further (default raid_range)
##   prowl         chance a day that a fed lair sends a small band to wander its range (default 0): it goes to a
##                 place there (of prowl_kinds, default any place that is not a town), waits linger_hours (12), comes
##                 back; on the way it meets whoever is on the roads (traders, travellers, players' parties)
##   prowl_share   share of the lair's members in a band (0.15)
##   return_days   a deadline: a band out longer than this (raid, prowl, swarm) strays (default 0: none)
##   late          what a band past its deadline does: "settle" (makes a lair where it is, if no town and no lair is
##                 there, else as homeless) or "scatter" (it is gone); default "settle"
##   homeless      a band whose lair is gone when it gets back: "join" (the nearest lair of its own in range, else
##                 settle), "settle" (makes a lair there) or "scatter"; default "join"
## Without "roam" lairs act as before. API: lair_range(place), in_range(lair, place), bands_of(lair).
## Events: lair_strays { lair, band }, lair_rehomed { lair, to, how }.

func _roam(f: String) -> Dictionary:
	return fdata(f).get("roam", {})


## How far a lair's home range goes, in days.
func lair_range(place: String) -> float:
	var l: Dictionary = s.lairs.get(place, {})
	if l.is_empty():
		return 0.0
	var fd := fdata(l.faction)
	var r := float(fd.get("raid_range", 4.0))
	var ro: Dictionary = fd.get("roam", {})
	return minf(r, float(ro.range_days)) if ro.has("range_days") else r


func in_range(lair: String, place: String) -> bool:
	return s.lairs.has(lair) and w.map.days(lair, place) <= lair_range(lair)


## The bands of a lair that are out (raiders, prowlers, swarms), by group id.
func bands_of(lair: String) -> Array:
	var out: Array = []
	for g: Dictionary in s.groups:
		if g.home == lair and lairfolk(g.faction):
			out.append(g)
	return out


func _prowl(place: String, l: Dictionary, ro: Dictionary) -> void:
	var chance := float(ro.get("prowl", 0.0))
	if chance <= 0.0 or float(l.hunger) > 0.8 or float(l.members) < 4.0 or float(l.get("prowl", 0.0)) > 0.0:
		return
	if w.rng.randf() >= chance:
		return
	var kinds: Array = ro.get("prowl_kinds", [])
	var spots: Array = []
	for near: Dictionary in w.map.within(place, lair_range(place), kinds):
		if near.id != place and not s.settlements.has(near.id):
			spots.append(near.id)
	if spots.is_empty():
		return
	var to: String = spots[w.rng.randi() % spots.size()]
	var n := float(l.members) * float(ro.get("prowl_share", 0.15))
	var g := send(l.faction, "prowlers", place, to, n, "prowl", { "members": 0.0, "wait_hours": int(ro.get("linger_hours", 12)) })
	if g.is_empty():
		return
	l.members = float(l.members) - n
	l.prowl = float(l.get("prowl", 0.0)) + n


## Bands out past their lair's return_days stray (once a day; groups the game has spawned are the game's).
var _roam_any := -1


func _deadlines() -> void:
	if _roam_any < 0:
		_roam_any = 0
		for f: String in data.get("factions", {}):
			if float(data.factions[f].get("roam", {}).get("return_days", 0.0)) > 0.0:
				_roam_any = 1
	if _roam_any == 0:
		return
	var late: Array = []
	for g: Dictionary in s.groups:
		if g.shown_by != "" or not lairfolk(g.faction) or g.has("warlord") or g.has("rampage"):
			continue
		var ro := _roam(g.faction)
		var days := float(ro.get("return_days", 0.0))
		if days > 0.0 and w.day() - int(g.left_day) > days and float(g.leg_left) <= 0.0:
			late.append(g)
	for g: Dictionary in late:
		var home := str(g.home)
		w.event("lair_strays", str(g.at), "a %s band from %s strays at %s" % [g.faction, home, g.at],
			{ "faction": g.faction, "lair": home, "band": int(g.id), "_because": "deadline" })
		_unhome(g)
		if str(_roam(g.faction).get("late", "settle")) == "scatter":
			remove(g)
		else:
			_rehome(g, "late")


## The lair no longer waits for this band: what it took out is gone from its count.
func _unhome(g: Dictionary) -> void:
	var l: Dictionary = s.lairs.get(str(g.home), {})
	if l.is_empty() or l.faction != g.faction:
		return
	if g.kind == "prowlers":
		l.prowl = maxf(0.0, float(l.get("prowl", 0.0)) - float(g.strength))
	else:
		l.out = maxf(0.0, float(l.out) - float(g.get("members", g.strength)))


## A band with no lair to go back to: joins one of its own in range, or makes a lair where it stands, or scatters.
func _rehome(g: Dictionary, why: String) -> void:
	remove(g)
	var place := str(g.at)
	var how := str(_roam(g.faction).get("homeless", "join")) if why == "homeless" else "settle"
	if how == "scatter":
		w.event("lair_rehomed", place, "the %s band scatters" % g.faction, { "faction": g.faction, "lair": g.home, "to": "", "how": "scatter", "_because": why })
		return
	if how == "join":
		for near: Dictionary in w.map.within(place, float(_roam(g.faction).get("range_days", fdata(g.faction).get("raid_range", 4.0)))):
			var l: Dictionary = s.lairs.get(near.id, {})
			if not l.is_empty() and l.faction == g.faction:
				l.members = float(l.members) + float(g.strength)
				for good: String in g.cargo:
					l.stock[good] = float(l.stock.get(good, 0.0)) + float(g.cargo[good])
				w.event("lair_rehomed", near.id, "the %s band joins the lair at %s" % [g.faction, near.id],
					{ "faction": g.faction, "lair": g.home, "to": near.id, "how": "join", "_because": why })
				return
	if not s.settlements.has(place) and not s.lairs.has(place):
		make_lair(place, g.faction, float(g.strength))
		for good: String in g.cargo:
			s.lairs[place].stock[good] = float(s.lairs[place].stock.get(good, 0.0)) + float(g.cargo[good])
		w.event("lair_rehomed", place, "the %s band makes a new lair at %s" % [g.faction, place],
			{ "faction": g.faction, "lair": g.home, "to": place, "how": "settle", "_because": why })
		return
	var lr: Dictionary = s.lairs.get(place, {})
	if not lr.is_empty() and lr.faction == g.faction:
		lr.members = float(lr.members) + float(g.strength)
		w.event("lair_rehomed", place, "the %s band joins the lair at %s" % [g.faction, place],
			{ "faction": g.faction, "lair": g.home, "to": place, "how": "join", "_because": why })
		return
	w.event("lair_rehomed", place, "the %s band scatters" % g.faction, { "faction": g.faction, "lair": g.home, "to": "", "how": "scatter", "_because": why })


func _lair_raid(place: String, l: Dictionary, fd: Dictionary) -> void:
	# Raid for what they eat AND what they craft with.
	var wants: Array = fd.get("needs", {}).keys()
	for c: Dictionary in fd.get("crafts", []):
		for g: String in c.get("in", {}):
			if not wants.has(g):
				wants.append(g)
	var strength := float(l.members) * float(fd.get("raid_fraction", 0.5))
	var carry := strength * float(fd.get("carry", 2.0))
	var best := ""
	var best_score := 0.0
	for near: Dictionary in w.map.within(place, lair_range(place)):
		var value := 0.0
		var guard := 0.0
		for id: String in w.sites.sites_at(near.id):
			if s.sites[id].lair == place:
				continue
			for good: String in wants:
				value += minf(float(s.sites[id].store.get(good, 0.0)) + float(w.sites.site_data(id).get("produces", {}).get(good, 0.0)) * 2.0, carry)
			guard += w.sites.defense(id)
		if w.economy.has_market(near.id):
			for good: String in wants:
				value += minf(w.economy.stock(near.id, good), carry)
			if wants.is_empty():
				value += 10.0  # they want no goods: they come for the people (terror raids)
			guard += float(s.settlements.get(near.id, {}).get("guards", 0.0))
			# "prefers": [factions] they hate most (towns those hold are worth more to hit).
			if fd.get("prefers", []).has(owner_of(near.id)):
				value *= 3.0
		if value <= 0.0:
			continue
		var desperate := (1.0 + float(l.hunger) * 2.0) / float(fd.get("caution", 1.0))
		var score: float = value / (1.0 + float(near.days)) / (1.0 + guard / maxf(1.0, strength * might(l.faction)) * 3.0 / desperate)
		if score > best_score:
			best_score = score
			best = near.id
	if best == "":
		return
	l.members = float(l.members) - strength
	l.out = strength
	# Raiders carry the lair's gear with them; "strength" counts it, "members" does not.
	send(l.faction, "raiders", place, best, strength * gear_bonus(l), "raid", { "members": strength, "wants": wants, "carry": carry })


func _raid_arrive(g: Dictionary) -> void:
	var place: String = g.at
	var res := {}
	var site_ids: Array = w.sites.sites_at(place).filter(func(id): return s.sites[id].lair != g.home)
	if not site_ids.is_empty():
		res = w.sites.raid(site_ids[0], g.faction, float(g.strength) * might(g.faction), g.get("wants", []), float(g.get("carry", 10)), g.home)
	elif w.economy.has_market(place):
		res = _raid_market(g, place)
	if res.is_empty() or not res.won:
		if res.has("left") and float(res.left) <= 0.5:
			group_lost(g, owner_of(place))
			return
		if res.has("left"):
			g.strength = float(res.left) / might(g.faction)
	else:
		g.strength = float(res.left) / might(g.faction)
		g.cargo = res.loot
	# A rising's host goes on to the next town after a win (LifeRisings).
	if g.has("rampage") and w.risings.host_goes_on(g, not res.is_empty() and res.won):
		return
	go_home(g)


func _raid_market(g: Dictionary, place: String) -> Dictionary:
	var st: Dictionary = s.settlements.get(place, {})
	var guard := float(st.get("guards", 0.0)) * might(st.get("owner", "")) * w.relics.ward_factor(place, g.faction)
	var r := battle(float(g.strength) * might(g.faction), guard)
	if not st.is_empty():
		st.guards = r.b_left / maxf(0.01, might(st.owner))
	if not r.a_wins:
		w.event("raid_failed", place, "%s raiders are beaten off at %s" % [g.faction, place], { "faction": g.faction, "lair": g.home })
		# Beaten off against the odds: someone of the town stood in the gap (a feat, not for every raid).
		if guard > 0.0 and float(g.strength) * might(g.faction) >= guard * w.rule("held_odds", 0.8):
			w.renown.held_town(place, g.faction)
		return { "won": false, "left": r.a_left }
	var loot := {}
	var space := float(g.get("carry", 10))
	for good: String in g.get("wants", []):
		var take := minf(w.economy.stock(place, good) * 0.5, space)
		if take > 0.0:
			w.economy.add_stock(place, good, -take)
			loot[good] = take
			space -= take
	if not st.is_empty():
		st.unrest = minf(1.0, float(st.unrest) + 0.2)
	w.event("raid", place, "%s raid %s" % [g.faction, place], { "faction": g.faction, "lair": g.home, "loot": loot })
	if (fdata(g.faction).get("ruins", false) or g.get("sacks", false)) and not st.is_empty():
		ruin(place, g.faction)
	return { "won": true, "left": r.a_left, "loot": loot }


# --- Ruin (giant beasts, great fires, floods) -----------------------------------------------
## A faction with "ruins": true wrecks a town it beats: the market makes and uses a fraction of normal, guards are
## nearly gone, people flee to neighbouring towns (they use more for a while), and it rebuilds over rebuild_days
## (settlement data, or rules.rebuild_days). Its history keeps it.

func is_ruined(place: String) -> bool:
	return int(s.settlements.get(place, {}).get("ruined_until", -1)) > w.day()


func ruin(place: String, by: String) -> void:
	if not w.allows("ruin", { "place": place, "by": by }):
		return
	var st: Dictionary = s.settlements[place]
	var days := int(data.settlements[place].get("rebuild_days", w.rule("rebuild_days", 180)))
	st.ruined_until = w.day() + days
	st.ruined_from = w.day()
	st.guards = float(st.guards) * 0.1
	st.unrest = 1.0
	s.place_changed[place] = w.hour
	w.economy._use_day = -1
	for good: String in s.markets.get(place, {}).get("stock", {}):
		s.markets[place].stock[good] = float(s.markets[place].stock[good]) * 0.3
	w.event("town_ruined", place, "%s is ruined by %s" % [place, by], { "faction": by, "major": true, "_because": "sacked" })
	w.history.note_conquest(place, st.owner, st.owner, "ruined by " + by)


## A beaten group of a faction with "leaves": { good: qty } leaves that much where it fell (a giant's corpse: parts
## that scholars, armies and the court all want). It goes into the nearest market.
func _remains(g: Dictionary) -> void:
	var leaves: Dictionary = fdata(g.faction).get("leaves", {})
	if leaves.is_empty():
		return
	var market: String = g.at if w.economy.has_market(g.at) else ""
	if market == "":
		for near: Dictionary in w.map.within(g.at, 3.0):
			if w.economy.has_market(near.id):
				market = near.id
				break
	if market == "":
		return
	for good: String in leaves:
		w.economy.add_stock(market, good, float(leaves[good]))
	w.event("remains", market, "%s remains are hauled into %s" % [g.faction, market], { "faction": g.faction, "major": true })


func _swarm(place: String, l: Dictionary, fd: Dictionary) -> void:
	for near: Dictionary in w.map.within(place, float(fd.get("raid_range", 4.0)) * 1.5, ["fort", "lair", "wild"]):
		if near.id != place and not s.lairs.has(near.id) and not s.settlements.has(near.id):
			var n := float(l.members) * 0.4
			l.members = float(l.members) - n
			send(l.faction, "swarm", place, near.id, n, "settle")
			w.event("swarm", place, "a %s band leaves %s for %s" % [l.faction, place, near.id], { "faction": l.faction })
			return


func _settle_arrive(g: Dictionary) -> void:
	remove(g)
	var place: String = g.at
	if lairfolk(g.faction):
		if s.lairs.has(place):
			s.lairs[place].members = float(s.lairs[place].members) + float(g.strength)
		elif not s.settlements.has(place):
			make_lair(place, g.faction, float(g.strength))
	elif owner_of(place) == g.faction:
		s.settlements[place].guards = float(s.settlements[place].guards) + float(g.strength)


## A group sent to wipe out a lair (guards, hunters, an army, a hero).
func _clear_arrive(g: Dictionary) -> void:
	var place: String = g.at
	if not s.lairs.has(place):
		w.contracts.clear_result(g, false, true)
		go_home(g)
		return
	var odds := lair_strength(place) / maxf(0.01, float(g.strength) * might(g.faction))
	var r := battle(float(g.strength) * might(g.faction), lair_strength(place))
	var l: Dictionary = s.lairs[place]
	if r.a_wins:
		g.strength = r.a_left / might(g.faction)
		var lf: String = l.faction
		var members := float(l.members)
		destroy_lair(place, g.agent if g.agent != "" else g.faction)
		var hero: String = g.agent if g.agent != "" else str(g.get("commander", ""))
		w.renown.lair_feats(w.agents.agent(hero), place, lf, members, odds)
		w.contracts.clear_result(g, true, false)
		if s.groups.has(g):
			go_home(g)
	else:
		l.members = r.b_left / (might(l.faction) * float(data.get("rules", {}).get("lair_bonus", 1.2)))
		w.event("clear_failed", place, "%s %s fail to clear the %s at %s" % [g.faction, g.kind, l.faction, place],
			{ "faction": g.faction, "agent": g.agent })
		w.contracts.clear_result(g, false, false)
		if r.a_left > 0.5:
			g.strength = r.a_left / might(g.faction)
			go_home(g)
		else:
			group_lost(g, l.faction)


# --- Kingdoms and war ---------------------------------------------------------------

func _kingdoms_daily() -> void:
	for p: String in s.settlements:
		var st: Dictionary = s.settlements[p]
		var sd: Dictionary = data.settlements[p]
		var cap := float(sd.get("guard_cap", 40))
		st.guards = minf(cap, float(st.guards) + float(sd.get("guard_growth", 0.5)))
		st.treasury = float(st.treasury) + float(sd.get("tax", 5)) * (1.0 - float(st.unrest) * 0.5)
		st.unrest = maxf(0.0, float(st.unrest) - 0.01)
		if st.owner != "" and s.factions.has(st.owner):
			s.factions[st.owner].pool = float(s.factions[st.owner].pool) + float(fdata(st.owner).get("recruit_per_town", 1.0)) * float(sd.get("size", 1.0)) * w.laws.value(st.owner, "recruit", 1.0)
			s.factions[st.owner].money = float(s.factions[st.owner].money) + float(sd.get("tax", 5)) * 0.5 * w.laws.value(st.owner, "tax", 1.0)
	_overextension()
	for f: String in s.factions:
		if kind(f) == "kingdom" and s.factions[f].alive:
			if settlements_of(f).is_empty():
				s.factions[f].alive = false
				w.event("faction_fell", "", "%s holds no more towns" % f, { "faction": f })
				continue
			_war_decision(f)


func _war_decision(f: String) -> void:
	var fd := fdata(f)
	if groups_of(f, "attack").size() + groups_of(f, "siege").size() >= int(fd.get("max_armies", 1)):
		return
	# Armies rest and refit between campaigns.
	if w.day() - int(s.factions[f].get("last_march", -999)) < int(fd.get("march_every", w.rule("march_every", 12))):
		return
	var aggression := float(s.factions[f].get("aggression", fd.get("aggression", 0.3))) * w.agents.lord_aggression(f)
	if w.rng.randf() > aggression:
		return
	var army := float(s.factions[f].pool) * float(fd.get("army_fraction", 0.6))
	var best := {}
	for enemy: String in enemies_of(f):
		for target: String in settlements_of(enemy):
			# A town just taken is being fortified and isn't attacked again at once.
			if w.day() - int(s.settlements[target].taken_day) < int(w.rule("retake_cooldown", 20)):
				continue
			var defense := float(s.settlements[target].guards) * might(enemy) * float(data.settlements[target].get("fort", 1.5))
			if army * might(f) < defense * float(fd.get("margin", 1.3)):
				continue
			for mine: String in settlements_of(f):
				var d := w.map.days(mine, target)
				# A hated enemy's towns count as nearer (they go for them first).
				var score := d / (1.0 + hate(f, enemy) * 2.0)
				if d <= float(fd.get("war_range", 6.0)) and (best.is_empty() or score < best.score):
					best = { "from": mine, "to": target, "days": d, "score": score }
	if best.is_empty():
		return
	s.factions[f].pool = float(s.factions[f].pool) - army
	s.factions[f].last_march = w.day()
	send(f, "army", best.from, best.to, army, "attack", { "agent": "" })
	w.event("march", best.from, "%s marches %d men from %s on %s" % [f, int(army), best.from, best.to], { "faction": f, "target": best.to })


## An army reaches an enemy town: it does not storm it at once. It sits down to a SIEGE for
## fort * rules.siege_days_per_fort days. While besieged no trade gets in or out, the garrison goes hungry, the
## besiegers fall sick, and the owner can send a relief army (it fights the besiegers). Then: surrender (if the
## garrison is hopeless and the town is not stubborn) or an assault.
func _attack_arrive(g: Dictionary) -> void:
	var place: String = g.at
	var st: Dictionary = s.settlements.get(place, {})
	if st.is_empty() or st.owner == g.faction:
		if not st.is_empty():
			st.guards = float(st.guards) + float(g.strength) * 0.5
			g.strength = float(g.strength) * 0.5
		go_home(g)
		return
	if not hostile(g.faction, st.owner):
		go_home(g)
		return
	var fort := float(data.settlements[place].get("fort", 1.5))
	g.job = "siege"
	s.place_changed[place] = w.hour
	g.siege_end = w.day() + int(ceil(fort * w.rule("siege_days_per_fort", 5.0)))
	st.besieged_by = g.faction
	w.event("siege", place, "%s besieges %s" % [g.faction, place], { "faction": g.faction, "defender": st.owner })


func _sieges_daily() -> void:
	for g: Dictionary in s.groups.duplicate():
		if g.job != "siege" or not s.groups.has(g) or g.shown_by != "":
			continue
		var place: String = g.at
		var st: Dictionary = s.settlements[place]
		if st.owner == g.faction or not hostile(g.faction, st.owner):
			st.besieged_by = ""
			go_home(g)
			continue
		st.guards = float(st.guards) * (1.0 - w.rule("siege_hunger", 0.02))
		g.strength = float(g.strength) * (1.0 - w.rule("siege_sickness", 0.01))
		st.unrest = minf(1.0, float(st.unrest) + 0.01)
		if w.day() < int(g.siege_end):
			continue
		st.besieged_by = ""
		var sd: Dictionary = data.settlements[place]
		var fort := float(sd.get("fort", 1.5))
		var them := float(st.guards) * might(st.owner) * fort
		var lead := w.renown.lead(g)
		var us := float(g.strength) * might(g.faction) * lead
		if us > them * 3.0 and w.rng.randf() > float(sd.get("stubborn", 0.3)):
			change_owner(place, g.faction, "surrender")
			st.guards = float(g.strength) * 0.5
			g.strength = float(g.strength) * 0.5
			go_home(g)
			continue
		var r := battle(us, them)
		w.renown.after_battle(g, r.a_wins, float(g.strength), place)
		if r.a_wins:
			change_owner(place, g.faction, "storm")
			var left: float = r.a_left / (might(g.faction) * lead)
			st.guards = left * float(w.rule("garrison_share", 0.7))
			g.strength = left - float(st.guards)
			go_home(g)
		else:
			st.guards = r.b_left / (might(st.owner) * fort)
			w.event("siege_failed", place, "%s holds %s against %s" % [st.owner, place, g.faction], { "faction": st.owner, "attacker": g.faction, "major": float(sd.get("stubborn", 0.3)) > 0.7 })
			if r.a_left > 1.0:
				g.strength = r.a_left / (might(g.faction) * lead)
				go_home(g)
			else:
				remove(g)


## Every change of hands goes through here, so each town keeps its own history.
## how: storm, surrender, defection, betrayal, revolt, rising (a new faction founded there), script.
func change_owner(place: String, to: String, how: String, by := "") -> void:
	var st: Dictionary = s.settlements[place]
	var old: String = st.owner
	if old == to:
		return
	st.owner = to
	st.taken_day = w.day()
	s.place_changed[place] = w.hour
	st.besieged_by = ""
	w.economy._use_day = -1
	if how in ["storm", "surrender"]:
		st.unrest = minf(1.0, float(st.unrest) + 0.4)
	else:
		st.unrest = maxf(0.0, float(st.unrest) - 0.3)
	var texts := { "storm": "%s storms %s, taking it from %s", "surrender": "%s takes %s: it surrenders, abandoning %s",
		"defection": "%s gains %s: the town goes over, leaving %s", "betrayal": "%s gains %s: its leader betrays %s",
		"revolt": "%s regains %s: the town rises against %s", "rising": "%s rises in %s against %s", "script": "%s takes %s from %s" }
	w.event("town_taken", place, texts.get(how, texts.script) % [to, place, old], { "faction": to, "from": old, "how": how, "by": by, "major": true, "_because": how })
	w.history.note_conquest(place, to, old, how)


## Holding too much (rules.overextension_free towns and up): every town a kingdom took from someone else grows
## more restless each day, the more it holds, so big conquests can rise back up (anti-snowball). 0 = off.
func _overextension() -> void:
	var free := int(w.rule("overextension_free", 0))
	if free <= 0:
		return
	var held := {}
	for p: String in s.settlements:
		held[s.settlements[p].owner] = int(held.get(s.settlements[p].owner, 0)) + 1
	for p: String in s.settlements:
		var st: Dictionary = s.settlements[p]
		var n := int(held.get(st.owner, 0))
		if n <= free or kind(st.owner) != "kingdom" or data.settlements[p].get("loyal_to", st.founder) == st.owner:
			continue
		st.unrest = minf(1.0, float(st.unrest) + w.rule("overextension_unrest", 0.004) * float(n - free) / float(n))


# --- Allegiance: towns that change sides without a battle ----------------------------
## Each town has data "loyal_to" (its true lord) and "stubborn" 0..1. Every rules.allegiance_every days:
##   defection  most of the towns around it (within allegiance_reach days, by size) belong to a faction at war with
##              its owner: it may go over. Stubborn towns almost never do (they hold out alone).
##   betrayal   the same, but because its leader (data "leader", an agent) has little loyalty or honour.
##   revolt     held by someone who isn't its true lord, and unhappy (raids, sieges, hunger): it rises and goes back.
func _allegiance_daily() -> void:
	var every := int(w.rule("allegiance_every", 10))
	if every <= 0 or w.day() % every != 0:
		return
	for p: String in s.settlements:
		var st: Dictionary = s.settlements[p]
		var sd: Dictionary = data.settlements[p]
		if kind(st.owner) != "kingdom" or w.day() - int(st.taken_day) < int(w.rule("retake_cooldown", 20)) or st.get("besieged_by", "") != "":
			continue
		var stubborn := float(sd.get("stubborn", 0.3))
		var loyal: String = sd.get("loyal_to", st.founder)
		# Revolt back to the true lord.
		var revive: bool = w.rule("revive_fallen", 0.0) > 0.0 and s.factions.has(loyal) and kind(loyal) == "kingdom"
		if loyal != st.owner and (s.factions.get(loyal, {}).get("alive", false) or revive) and float(st.unrest) > 0.5:
			if w.rng.randf() < w.rule("revolt_chance", 0.3) * float(st.unrest) * (0.5 + stubborn):
				if not s.factions[loyal].alive:
					s.factions[loyal].alive = true
					s.factions[loyal].pool = maxf(float(s.factions[loyal].pool), float(st.guards))
					w.event("faction_returns", p, "%s rises again in %s" % [loyal, p], { "faction": loyal, "major": true })
				change_owner(p, loyal, "revolt")
				continue
		var weights := {}
		var total := 0.0
		for near: Dictionary in w.map.within(p, w.rule("allegiance_reach", 6.0)):
			if near.id == p or not s.settlements.has(near.id):
				continue
			var o: String = s.settlements[near.id].owner
			# Holding relics is prestige: neighbours lean toward the side that has them.
			var size := float(data.settlements[near.id].get("size", 1.0)) * (1.0 + w.rule("relic_prestige", float(data.get("relic_rules", {}).get("prestige", 0.0))) * w.relics.held_by(o))
			weights[o] = float(weights.get(o, 0.0)) + size
			total += size
		if total <= 0.0:
			continue
		# A neutral owner (faction data "neutral": true) can be pulled to any side that isn't neutral itself.
		var neutral: bool = fdata(st.owner).get("neutral", false)
		var best := ""
		for o: String in weights:
			var pull: bool = enemies_of(st.owner).has(o) or (neutral and not fdata(o).get("neutral", false) and kind(o) == "kingdom")
			if o != st.owner and pull and (best == "" or float(weights[o]) > float(weights[best])):
				best = o
		if best == "":
			continue
		var pressure := float(weights[best]) / total
		if pressure < 0.5:
			continue
		var resist := stubborn if st.owner == loyal else stubborn * 0.3
		if best == loyal:
			resist *= 0.3
		var leader := w.agents.agent(w.ambition.keeper(p) if w.ambition.keeper(p) != "" else sd.get("leader", ""))
		var faithless := 0.0
		if not leader.is_empty() and leader.state != "dead":
			faithless = (1.0 - float(leader.traits.get("loyalty", 0.5))) * (1.0 - float(leader.traits.get("honor", 0.5)))
		var chance := w.rule("defect_chance", 0.15) * pressure * pressure * (1.0 - resist) * (1.0 + float(st.unrest) + faithless * 2.0)
		if neutral:
			chance *= w.rule("neutral_join_factor", 0.3)
		if w.rng.randf() < chance:
			change_owner(p, best, "betrayal" if faithless > 0.35 else "defection", leader.get("id", ""))


# --- Diplomacy (optional) -------------------------------------------------------------
## data "diplomacy": { "peace_after_days": 60, "peace_chance": 0.01, "war_chance": 0.002 }
## Wars wear factions down (each day and each town lost), so they make peace by themselves; factions listed as
## "rivals" of each other may start a war when the stronger one feels strong enough. No "diplomacy": wars only come
## and go from data "wars" and the script.
func _diplomacy_daily() -> void:
	var dip: Dictionary = data.get("diplomacy", {})
	if dip.is_empty():
		return
	s.war_since = s.get("war_since", {})
	for pair: Array in s.wars.duplicate():
		var key := "%s|%s" % pair
		if not s.war_since.has(key):
			s.war_since[key] = w.day()
		var days := w.day() - int(s.war_since[key])
		var warmth := 1.0 + (like(pair[0], pair[1]) + like(pair[1], pair[0])) - (hate(pair[0], pair[1]) + hate(pair[1], pair[0]))
		if days > int(dip.get("peace_after_days", 60)) and w.rng.randf() < float(dip.get("peace_chance", 0.01)) * (days / 60.0) * maxf(0.1, warmth):
			if make_peace(pair[0], pair[1], "weariness"):
				s.war_since.erase(key)
	for f: String in s.factions:
		var foes: Array = fdata(f).get("rivals", []).duplicate()
		for h: String in s.get("feelings", {}).get(f, {}).get("hates", {}):
			if not foes.has(h):
				foes.append(h)
		for r: String in foes:
			if enemies_of(f).has(r) or not s.factions.get(r, {}).get("alive", false) or not s.factions[f].alive:
				continue
			var mood := maxf(0.0, 1.0 + hate(f, r) * 3.0 - like(f, r))
			if float(s.factions[f].pool) * might(f) > float(s.factions[r].pool) * might(r) * 1.2 \
					and w.rng.randf() < float(dip.get("war_chance", 0.002)) * w.agents.lord_aggression(f) * mood * w.states.factor(f, "war_chance"):
				declare_war(f, r, "rival" if fdata(f).get("rivals", []).has(r) else "hatred")


func declare_war(a: String, b: String, because := "") -> bool:
	if not w.allows("war", { "a": a, "b": b }):
		return false
	if not enemies_of(a).has(b):
		s.wars.append([a, b])
		s.war_since = s.get("war_since", {})
		s.war_since["%s|%s" % [a, b]] = w.day()
		w.economy._use_day = -1
		w.event("war", "", "%s and %s go to war" % [a, b], { "a": a, "b": b, "major": true, "_because": because })
	return true


func make_peace(a: String, b: String, because := "") -> bool:
	if not w.allows("peace", { "a": a, "b": b }):
		return false
	s.wars = s.wars.filter(func(p): return not (p.has(a) and p.has(b)))
	if s.has("war_since"):
		s.war_since.erase("%s|%s" % [a, b])
		s.war_since.erase("%s|%s" % [b, a])
	w.economy._use_day = -1
	w.event("peace", "", "%s and %s make peace" % [a, b], { "a": a, "b": b, "major": true, "_because": because })
	return true


func daily() -> void:
	_diplomacy_daily()
	_kingdoms_daily()
	_sieges_daily()
	_allegiance_daily()
	_lairs_daily()
