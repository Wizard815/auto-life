class_name LifeGossip
extends LifeModule
## Word of mouth (owner, 2026-12-09: "is that info moving somewhere? talked to who? did a merchant hear something so
## the rumour can leave town, or the rumour never leaves the town so it doesn't spread").
##
## With data "gossip", news is carried by people instead of reaching every place at road speed on its own:
##   - What happens is known where it happens, and in places within "seen_days" (smoke on the horizon).
##   - Each place keeps its own talk: a short list of rumours, each with a heat that cools every day. Cold ones are
##     forgotten; major events (the chronicle's) are kept as legends.
##   - A rumour leaves a place only with someone going somewhere: groups (armies, caravans, bands, couriers: any
##     group kind, at each stop on their road), the background trade between markets (porters, carts, boats),
##     people moving house, and players (the game calls carry()). Each carries the newest rumours still worth telling (heat over pass_at) of the place it
##     came from, as they were when it left. A town nobody visits hears nothing; a besieged one only what the
##     besiegers bring; a busy road spreads news fast.
##   - Each rumour keeps who told whom: its chain of carriers and places (talk.heard_from() in LifeTalk).
##   - A rumour about someone (the event's "agent" or "by") makes them known in that region (LifeRenown.known):
##     renown travels with the word.
## Without "gossip" in the data, LifeWorld.news_at works as before (road speed).
##
## Step 2 (owner, 2026-12-09, L32-L34), each part on only when its data is there:
##   - "drift": a retelling changes a little, never a lot. Each telling may lose who did it (more on some roads than
##     others; never while the doer is famous where it is told), put it where the teller came from instead of where it
##     happened, and make it a bit bigger or smaller (stories mostly grow). Some facts are marked fixed when it happens
##     ("fix_chance"): those never change. The truth stays in the rumour (agent, by, place) and its chain, so a player
##     can trace a rumour back; what people say is in "who", "at" and "scale".
##   - "tales": folklore. Each week a rumour gathers "care" (its heat, and more each time it is heard again). Past
##     "min_days" old with care over "care", people may make a song of it (chance a week): it becomes a tale, its facts
##     fixed as this place tells them, never forgotten, and it is still carried on (each place may sing its own version).
##     So a great event is sung within a month or two, a smaller one a year or more later, or never.
##   - "renown_instant": an event at least this hot makes the one it is about known everywhere at once (L34: word of
##     mouth first, but something huge is known almost at once).
## Data "gossip.drift": { forget_who: { default: 0.08, <carrier kind>: n }, slip_place: 0.04, grow: 0.08, grow_up: 0.65,
##   grow_kinds: { <event kind>: n }, min_scale: 0.6, max_scale: 2.5, famous: 10 (renown here that keeps a name),
##   fix_chance: { who: 0.25, at: 0.4, scale: 0.0 }, fix_major: 0.5 (added for major events) }
## Data "gossip.tales": { min_days: 30, care: 6.0, chance: 0.1, heard_care: 0.5, heat: 0.5, keep: 20,
##   care_by_tier: [divides "care" per lore tier], chance_by_tier: [multiplies "chance" per lore tier],
##   kinds: { <event kind>: <tale kind> }, default: "tale" ("" for only the kinds listed), quiet: [event kinds never sung], text: "%s ... %s" (optional:
##   an event "tale" with the tale kind and the place) }
## Data "gossip.renown_instant": heat (off when missing), "gossip.instant_known": 0.6.
##
## Step 3, lore tiers (owner, 2026-12-09: "tiers to the gossip/rumor/lore so it can spread depending on the lore tier,
## and sometimes it can change tiers depending on a mutation or if someone that hears it likes it because of who
## they are"; "heroes need to spread more"). With data "gossip.lore", every rumour has a tier (0 = the lowest, named
## by the data: rumour, story, legend, myth). A deed starts at a tier by how big it is. A higher tier is passed on
## first (even when it is old), loses less heat on a trip, never cools below its floor (so it is never forgotten), and
## makes the one it is about better known. It climbs a tier when it grows in the telling, when it is made a song,
## and when the people who hear it like it (their traits match the kind of story; it is about their own side). It
## drops a tier when the name is lost, or when the listeners dislike it; a story of an enemy's win is told with the
## doer as the villain there.
## Data "gossip.lore": { tiers: [names], keep: [carry multiplier per tier], floor: [heat floor], renown: [multiplier],
##   start: { major: n, <event kind>: n, feat_tier: { "<feat tier>": n } }, grow_up: 1.5, song_up: 1, name_down: 1,
##   like_at: 0.3, warm: 0.3, tier_chance: 0.15, tastes: { <trait>: [event kinds] },
##   sides: { kinds: [event kinds], own: 0.4, enemy: -0.4 }, personal_like: 0.3 (per personality trait that likes it) }
##
## Step 3.2 (owner, 2026-12-09, L43-L44): personality and nameless deeds. With LifePersonality, the teller's traits
## shape a telling ("gossip": per_trip more news, lie more or less drift, boast their own deeds hotter and first) and
## the listeners' traits shape the liking ("likes"). A rumour whose name was lost no longer makes the doer known: the
## renown waits, unclaimed, for the region (agent.unclaimed). With data "gossip.claims", each week:
##   - the real doer, in a region holding unclaimed renown of theirs, may be recognised (chance, more for boasters):
##     the name comes back in that region's talk and the renown is theirs (they can climb the caste system with it);
##   - an impostor (personality "claim") may claim a nameless deed told where they are: the region's talk names them,
##     they gain renown for it ("fame" x (tier + 1)), and they are known wherever the story goes with their name;
##   - an impostor may be found out (chance a week, much more when the real doer is in the region): the claim's renown
##     is lost twice over, the real name comes out, and the doer gets their renown.
## Data "gossip.claims": { chance: 0.1, boast: 1.0, impostor: 0.03, kinds: [event kinds that can be claimed], fame: 3.0,
##   expose: 0.04, expose_doer: 0.25, text: { claimed: "%s ... %s", exposed: "%s ... %s" } (optional events) }.
## Signals: deed_claimed(agent_id, event_id, region), false_claim(agent_id, event_id, region), exposed(agent_id, event_id).
##
## Data "gossip": { seen_days: 0.3, cool: 0.05 (share a day, applied weekly), forget_at: 0.1, pass_at: 0.25, keep: 30, legends: 15,
##   per_trip: 6, trade_every: 3 (days between tellings on one trade road), heat: { default: 1.0, major: 3.0, <event kind>: n }, quiet: [event kinds nobody talks about],
##   carry: { default: 0.75, trade: 0.6, moved: 0.8, player: 0.9, <group kind>: n } (heat kept on a trip),
##   renown: 0.5 (how well a rumour at full heat makes its subject known), chain: 6 (links kept) }
## API: on(), knows(place, event_id), talk_at(place) -> [rumour], carry(from, to, by, kind), rumour(place, event_id),
##   tales_at(place) -> [rumour], tale(event_id) -> the world's record of a tale.
## A rumour: { id, hour, day, date, place, region, kind, text, faction, agent, by, major, heat, heard_day, from,
##   chain: [{ place, kind, by, day }] (the first link is where it happened),
##   who, at, scale (as told here), fixed: [facts that never change], care, tale: "" or the tale kind,
##   tier (lore), villain (told here as the villain) }.
## Signal tale_born(event_id, place, tale_kind).

signal tale_born(event_id: int, place: String, tale_kind: String)
signal deed_claimed(agent_id: String, event_id: int, region: String)
signal false_claim(agent_id: String, event_id: int, region: String)
signal exposed(agent_id: String, event_id: int)

const KEEP_KEYS := ["id", "hour", "day", "date", "place", "region", "kind", "text", "faction", "agent", "by", "major", "what",
	"feat", "tier", "epithet"]


func _cfg() -> Dictionary:
	return data.get("gossip", {})


func on() -> bool:
	return data.has("gossip")


func setup() -> void:
	if not s.has("gossip"):
		s.gossip = {}   # an event in an earlier module's setup may have made it already


func loaded() -> void:
	if not s.has("gossip"):
		s.gossip = {}
	_c.clear()


var _c := {}


## The settings, read once (they are looked up hundreds of times a day).
func _f(key: String, def: float) -> float:
	if not _c.has(key):
		_c[key] = float(_cfg().get(key, def))
	return _c[key]


func _list(place: String) -> Dictionary:
	if not s.has("gossip"):
		s.gossip = {}
	if not s.gossip.has(place):
		s.gossip[place] = {}
	return s.gossip[place]


## Something happened: known where it happened, and around it.
func happened(e: Dictionary) -> void:
	if not on() or str(e.get("place", "")) == "" or _cfg().get("quiet", []).has(e.kind):
		return
	var hc: Dictionary = _cfg().get("heat", {})
	var heat := float(hc.get(e.kind, hc.get("major", 3.0) if e.get("major", false) else hc.get("default", 1.0)))
	if heat <= 0.0:
		return
	var r := {}
	for k: String in KEEP_KEYS:
		if e.has(k):
			r[k] = e[k]
	r.heat = heat
	r.heard_day = w.day()
	r.from = ""
	r.chain = [{ "place": e.place, "kind": "saw", "by": "", "day": w.day() }]
	r.who = str(e.get("agent", "")) if str(e.get("agent", "")) != "" else str(e.get("by", ""))
	r.at = str(e.place)
	r.scale = 1.0
	r.care = 0.0
	r.tale = ""
	r.fixed = _fix(r)
	if r.has("tier"):
		r.feat_tier = r.tier   # the feat's own tier, kept apart from the lore tier
	r.tier = _start_tier(e)
	if _lore_on():
		r.heat = maxf(float(r.heat), _tier_f("floor", int(r.tier), 0.0))
	_instant(r, heat)
	_add(e.place, r)
	var seen := _f("seen_days", 0.3)
	if seen > 0.0:
		for n: Dictionary in w.map.within(e.place, seen):
			if n.id != e.place:
				var near := r.duplicate(true)
				near.heat = heat * 0.7
				near.from = e.place
				_add(n.id, near)


func _add(place: String, r: Dictionary) -> void:
	var talk := _list(place)
	var key := str(r.id)
	if talk.has(key):
		var had: Dictionary = talk[key]
		# Heard again from someone else: the talk warms up, people care more, and a lost name may come back.
		had.heat = maxf(float(had.heat), float(r.heat))
		_heard_again(had, r)
		return
	talk[key] = r
	_known(r, place)
	_trim(talk)


## The people a rumour is about are now known in this region.
func _known(r: Dictionary, place: String) -> void:
	var strength := minf(1.0, float(r.heat) * _f("renown", 0.5) * _tier_f("renown", int(r.get("tier", 0)), 1.0))
	if strength <= 0.0:
		return
	var reg := w.map.region_of(place)
	if reg == "":
		return
	for k: String in ["agent", "by"]:
		var id := str(r.get(k, ""))
		if id == "" or not s.agents.has(id):
			continue
		# Known by the name told here: a lost name leaves the renown unclaimed; an impostor's name makes them known.
		var told := str(r.get("who", id)) if k == "agent" or str(r.get("agent", "")) == "" else id
		if told == "":
			var doer: Dictionary = s.agents[id]
			if float(doer.get("fame", 0.0)) >= 1.0:
				if not doer.has("unclaimed"):
					doer.unclaimed = {}
				doer.unclaimed[reg] = maxf(float(doer.unclaimed.get(reg, 0.0)), strength)
			continue
		if not s.agents.has(told):
			continue
		var a: Dictionary = s.agents[told]
		if float(a.get("fame", 0.0)) < 1.0:
			continue
		if not a.has("known"):
			a.known = {}
		a.known[reg] = maxf(float(a.known.get(reg, 0.0)), strength)


func _trim(talk: Dictionary) -> void:
	var keep := int(_f("keep", 30))
	var legends := int(_f("legends", 15))
	var tales := int(_tc().get("keep", 20)) if not _tc().is_empty() else 0
	if talk.size() <= keep + legends + tales + 8:
		return   # trimmed in batches of a few, not on every new rumour
	# Keep the hottest ordinary rumours, the newest legends and the newest tales.
	var plain := []
	var great := []
	var sung := []
	for k: String in talk:
		var r: Dictionary = talk[k]
		if str(r.get("tale", "")) != "":
			sung.append([-int(r.id), k])
		else:
			(great if r.get("major", false) or int(r.get("tier", 0)) >= 2 else plain).append([-float(r.heat), int(r.id), k])
	plain.sort()
	great.sort_custom(func(a, b): return int(a[1]) > int(b[1]))
	sung.sort()
	for x: Array in plain.slice(keep):
		talk.erase(x[2])
	for x: Array in great.slice(legends):
		talk.erase(x[2])
	for x: Array in sung.slice(tales):
		talk.erase(x[1])


## Someone goes from one place to another and tells what they heard there (as it was when they left).
## kind: a group kind ("caravan", "army"...), "trade", "moved", "player", or the game's own. by: who (an id), or "".
func carry(from: String, to: String, by := "", kind := "traveller", left_day := -1) -> void:
	if not on() or from == to or not s.get("gossip", {}).has(from):
		return
	var cc: Dictionary = _cfg().get("carry", {})
	var keep := float(cc.get(kind, cc.get("default", 0.75)))
	var pass_at := _f("pass_at", 0.25)
	var talk: Array = s.gossip[from].values()   # in the order the place heard them
	var links := int(_f("chain", 6))
	var dest := _list(to)
	var teller: Dictionary = s.agents.get(by, {})
	var n := int(_f("per_trip", 6)) + (int(w.personality.sum(teller, "gossip", "per_trip")) if not teller.is_empty() else 0)
	var boast := w.personality.sum(teller, "gossip", "boast") if not teller.is_empty() else 0.0
	var window := n * 3
	# What a traveller passes on is the newest talk: look no further back than a few trips' worth. With lore tiers,
	# legends and myths (tier 2 and up) are told first, however old.
	var lore := _lore_on()
	var high := []
	var low := []
	var last := talk.size() - 1
	var stop := -1 if lore else maxi(-1, last - window)
	for i in range(last, stop, -1):
		var r: Dictionary = talk[i]
		var tier := int(r.get("tier", 0))
		if i <= last - window and tier < 2:
			continue
		if float(r.heat) < pass_at or (left_day >= 0 and int(r.heard_day) > left_day):
			continue
		if tier >= 2 or (boast > 0.0 and (str(r.get("agent", "")) == by or str(r.get("by", "")) == by)):
			high.append(r)   # legends first; and a boaster tells their own deeds first
		elif low.size() < n:
			low.append(r)
	if high.size() > 1:
		high.sort_custom(func(a, b): return int(a.tier) > int(b.tier))   # stable enough: myths, then legends
	for r: Dictionary in high + low:
		if n <= 0:
			break
		n -= 1
		var key := str(r.id)
		var k := minf(1.0, keep * _tier_f("keep", int(r.get("tier", 0)), 1.0))
		if dest.has(key):
			# They knew it already: the talk there warms up, nothing new to learn.
			dest[key].heat = maxf(float(dest[key].heat), float(r.heat) * k)
			_heard_again(dest[key], r)
			continue
		var told := r.duplicate()   # shallow: chain links are never changed once made, so they can be shared
		told.chain = (r.chain as Array).duplicate()
		told.heat = float(r.heat) * k
		if boast > 0.0 and (str(r.get("agent", "")) == by or str(r.get("by", "")) == by):
			told.heat = float(told.heat) * (1.0 + boast)
		told.heard_day = w.day()
		told.from = from
		told.chain.append({ "place": to, "kind": kind, "by": by, "day": w.day() })
		while told.chain.size() > links:
			told.chain.remove_at(1)   # keep where it happened, drop the oldest tellers after it
		_retell(told, from, to, kind, teller)
		_listened(told, to, by)
		_add(to, told)


## A group stepped from one stop to the next (LifeFactions).
func group_moved(g: Dictionary, from: String, to: String) -> void:
	if on():
		carry(from, to, str(g.get("agent", "")) if str(g.get("agent", "")) != "" else str(g.id), str(g.kind))


## Background trade arrived (LifeEconomy). The carters on a road tell what they heard once every "trade_every"
## days (3), however many loads they bring.
func traded(from: String, to: String, left_day: int) -> void:
	if not on():
		return
	if not s.has("gossip_trade"):
		s.gossip_trade = {}
	var key := from + "|" + to
	var every := int(_f("trade_every", 3))
	# Distance detail (docs/22): carters between two far-off towns pass news on only on the far region's turn (the day
	# its markets work), and then at most once per far_every days per road.
	if w.detail.on and w.detail.tier(from) == "far" and w.detail.tier(to) == "far":
		if w.detail.span(to) == 0:
			return
		every = maxi(every, w.detail.far_every)
	if w.day() - int(s.gossip_trade.get(key, -999)) < every:
		return
	s.gossip_trade[key] = w.day()
	carry(from, to, "", "trade", left_day)


func daily() -> void:
	if not on():
		return
	if w.day() % 7 != 3:
		return
	var cool := pow(1.0 - _f("cool", 0.05), 7.0)   # cooled once a week: cheaper, the same over a month
	var forget := _f("forget_at", 0.1)
	var tc := _tc()
	var singing := not tc.is_empty()
	var min_days := int(tc.get("min_days", 30))
	var care_at := float(tc.get("care", 6.0))
	var chance := float(tc.get("chance", 0.1))
	var floor_heat := float(tc.get("heat", 0.5))
	var day := w.day()
	var lore := _lore_on()
	if lore and (not _lc().get("tastes", {}).is_empty() or w.personality.on()):
		_tempers_now()
	if _cfg().has("claims"):
		_claims()
	for place: String in s.get("gossip", {}):
		var talk: Dictionary = s.gossip[place]
		for k: String in talk.keys():
			var r: Dictionary = talk[k]
			if singing:
				if str(r.get("tale", "")) != "":
					r.heat = maxf(float(r.heat) * cool, floor_heat)   # a song is never forgotten
					continue
				r.care = float(r.get("care", 0.0)) + float(r.heat)
				var tier := int(r.get("tier", 0))
				if day - int(r.day) >= min_days and float(r.care) >= care_at / _by_tier(tc, "care_by_tier", tier) \
						and w.rng.randf() < chance * _by_tier(tc, "chance_by_tier", tier) and _sing(place, r):
					continue
			var fl := _tier_f("floor", int(r.get("tier", 0)), 0.0) if lore else 0.0
			r.heat = maxf(float(r.heat) * cool, fl)
			if fl <= 0.0 and float(r.heat) < forget and not r.get("major", false):
				talk.erase(k)


# --- Step 2: getting it wrong, tales, instant renown ----------------------------------------

func _dc() -> Dictionary:
	return _cfg().get("drift", {})


func _tc() -> Dictionary:
	return _cfg().get("tales", {})


## Facts of a new rumour that are fixed from the start (nobody will ever tell them differently).
func _fix(r: Dictionary) -> Array:
	var dc := _dc()
	if dc.is_empty():
		return []
	var out := []
	var fc: Dictionary = dc.get("fix_chance", { "who": 0.25, "at": 0.4, "scale": 0.0 })
	var bonus := float(dc.get("fix_major", 0.5)) if r.get("major", false) else 0.0
	for fact: String in ["who", "at", "scale"]:
		if w.rng.randf() < float(fc.get(fact, 0.0)) + bonus:
			out.append(fact)
	return out


## One telling: a little changes, never a lot. "from" is where the teller heard it.
func _retell(r: Dictionary, from: String, to: String, kind: String, teller: Dictionary = {}) -> void:
	var dc := _dc()
	if dc.is_empty() or str(r.get("tale", "")) != "":
		return   # a song is sung the same way
	var fixed: Array = r.get("fixed", [])
	var rng := w.rng
	var lie := w.personality.product(teller, "gossip", "lie") if not teller.is_empty() else 1.0
	# Who did it: lost on the way, unless fixed or the doer is famous here.
	if str(r.get("who", "")) != "" and not fixed.has("who"):
		var fw: Dictionary = dc.get("forget_who", {})
		var lose := float(fw.get(kind, fw.get("default", 0.08))) * lie
		if rng.randf() < lose and w.renown.renown_at(str(r.who), to) < float(dc.get("famous", 10.0)):
			r.who = ""
			_tier_move(r, -int(_lc().get("name_down", 1)))
	# Where: the teller's own town, now and then.
	if not fixed.has("at") and from != str(r.get("at", "")) and rng.randf() < float(dc.get("slip_place", 0.04)) * lie:
		r.at = from
	# How big: a bit more or less each time, mostly more.
	if not fixed.has("scale"):
		var g := float(dc.get("grow_kinds", {}).get(r.kind, dc.get("grow", 0.08))) * lie
		var step := rng.randf() * g * (1.0 if rng.randf() < float(dc.get("grow_up", 0.65)) else -1.0)
		r.scale = clampf(float(r.get("scale", 1.0)) * (1.0 + step), float(dc.get("min_scale", 0.6)), float(dc.get("max_scale", 2.5)))
		# Grown in the telling: a raid becomes a battle, a brave deed a legend (once per line of tellings).
		if _lore_on() and not r.get("grew", false) and float(r.scale) >= float(_lc().get("grow_up", 1.5)):
			r.grew = true
			_tier_move(r, 1)


func _heard_again(had: Dictionary, r: Dictionary) -> void:
	if not _tc().is_empty():
		had.care = float(had.get("care", 0.0)) + float(r.heat) * float(_tc().get("heard_care", 0.5))
	if str(had.get("tale", "")) == "" and str(had.get("who", "")) == "" and str(r.get("who", "")) != "":
		had.who = r.who   # someone who knew the name told it again


## People here make a song of it: the rumour becomes a tale. Returns false for kinds nobody sings.
func _sing(place: String, r: Dictionary) -> bool:
	var tc := _tc()
	if tc.get("quiet", []).has(r.kind):
		return false
	var kind := str(tc.get("kinds", {}).get(r.kind, tc.get("default", "tale")))
	if kind == "":
		return false   # default "": only the kinds listed are sung
	r.tale = kind
	r.fixed = ["who", "at", "scale"]
	_tier_move(r, int(_lc().get("song_up", 1)))
	r.sung_day = w.day()
	r.heat = maxf(float(r.heat), float(tc.get("heat", 0.5)))
	if not s.has("tales"):
		s.tales = {}
	var key := str(r.id)
	if not s.tales.has(key):
		s.tales[key] = { "id": r.id, "kind": kind, "event_kind": r.kind, "place": r.get("place", ""), "first_sung": place,
			"day": w.day(), "after_days": w.day() - int(r.day), "who": r.get("who", ""), "scale": r.get("scale", 1.0), "places": 0 }
	s.tales[key].places = int(s.tales[key].places) + 1
	tale_born.emit(int(r.id), place, kind)
	if tc.has("text") and int(s.tales[key].places) == 1:
		w.event("tale", place, str(tc.text) % [kind, place], { "tale": kind, "about": r.id, "agent": r.get("who", "") })
	return true


var _all_regions: Array = []


## L34: something huge is known everywhere at once (renown_instant: the heat it takes).
func _instant(r: Dictionary, heat: float) -> void:
	if not _cfg().has("renown_instant") or heat < float(_cfg().renown_instant):
		return
	if _all_regions.is_empty():
		for id: String in w.map.places:
			var reg := w.map.region_of(id)
			if reg != "" and not _all_regions.has(reg):
				_all_regions.append(reg)
	var strength := float(_cfg().get("instant_known", 0.6))
	for k: String in ["agent", "by"]:
		var id := str(r.get(k, ""))
		if id == "" or not s.agents.has(id):
			continue
		var a: Dictionary = s.agents[id]
		if float(a.get("fame", 0.0)) < 1.0:
			continue
		if not a.has("known"):
			a.known = {}
		for reg: String in _all_regions:
			a.known[reg] = maxf(float(a.known.get(reg, 0.0)), strength)


# --- Step 3: lore tiers --------------------------------------------------------------------

## A per-tier number from a list in cfg (1.0 when missing).
func _by_tier(cfg: Dictionary, key: String, tier: int) -> float:
	var list: Array = cfg.get(key, [])
	return maxf(0.001, float(list[clampi(tier, 0, list.size() - 1)])) if not list.is_empty() else 1.0


func _lc() -> Dictionary:
	return _cfg().get("lore", {})


func _lore_on() -> bool:
	return on() and _cfg().has("lore")


func _top_tier() -> int:
	return maxi(0, _lc().get("tiers", ["rumour", "story", "legend", "myth"]).size() - 1)


## A per-tier number from data "lore" (a list, one per tier), or def.
func _tier_f(key: String, tier: int, def: float) -> float:
	if not _lore_on():
		return def
	var list: Array = _lc().get(key, [])
	return float(list[clampi(tier, 0, list.size() - 1)]) if not list.is_empty() else def


func _start_tier(e: Dictionary) -> int:
	if not _lore_on():
		return 0
	var st: Dictionary = _lc().get("start", {})
	var tier := int(st.get(e.kind, st.get("major", 1) if e.get("major", false) else 0))
	if e.has("tier") and st.has("feat_tier"):
		tier = maxi(tier, int(st.feat_tier.get(str(int(e.tier)), 0)))
	return clampi(tier, 0, _top_tier())


func _tier_move(r: Dictionary, by: int) -> void:
	if _lore_on() and by != 0:
		r.tier = clampi(int(r.get("tier", 0)) + by, 0, _top_tier())


## How much the people of a place like a story (-1..1): what kind of people they are (the traits of the named people
## who live there, and of the teller), and whose side it is about.
func liking(r: Dictionary, place: String, teller := "") -> float:
	var lc := _lc()
	var like := 0.0
	var tastes: Dictionary = lc.get("tastes", {})
	if not tastes.is_empty():
		var tr := _temper(place)
		var ta := w.agents.agent(teller)
		var tt: Dictionary = ta.get("traits", {}) if not ta.is_empty() else {}
		for tk: String in tastes:
			if tastes[tk].has(r.kind):
				var v := float(tr.get(tk, 0.5))
				if not tt.is_empty():
					v = (v + float(tt.get(tk, 0.5))) * 0.5
				like += (v - 0.5) * 2.0
	# Personalities: the teller's, and the share of the town's named people with each trait.
	var pl := float(lc.get("personal_like", 0.3))
	if w.personality.on():
		like += w.personality.likes(w.agents.agent(teller), r.kind) * pl
		var tr2 := _temper(place)
		for k: String in tr2:
			if k.begins_with("~") and w.personality._trait(k.substr(1)).get("likes", []).has(r.kind):
				like += float(tr2[k]) * pl
	var sides: Dictionary = lc.get("sides", {})
	var f := _side_of(r)
	if not sides.is_empty() and f != "" and sides.get("kinds", []).has(r.kind):
		var owner := w.factions.owner_of(place)
		if owner == f:
			like += float(sides.get("own", 0.4))
		elif owner != "" and w.factions.hostile(f, owner):
			like += float(sides.get("enemy", -0.4))
	return clampf(like, -1.0, 1.0)


## Whose side a story is about: its faction, else the side of the one it is about (a hero's deed is their side's).
func _side_of(r: Dictionary) -> String:
	var f := str(r.get("faction", ""))
	if f == "":
		var id := str(r.get("agent", "")) if str(r.get("agent", "")) != "" else str(r.get("by", ""))
		f = str(s.agents.get(id, {}).get("faction", ""))
	return "" if f == "free" else f


## The people of a place, as traits: the mean of its named people's. Worked out in the weekly tick and kept in the
## save (s.gossip_temper), so a loaded world tells stories the same way.
func _temper(place: String) -> Dictionary:
	return s.get("gossip_temper", {}).get(place, {})


func _tempers_now() -> void:
	var out := {}
	for place: String in s.get("notables", {}):
		var sum := {}
		var n := 0
		for id: String in s.notables[place]:
			var a: Dictionary = s.agents.get(id, {})
			if a.is_empty() or a.get("state", "") in ["dead", "faded"]:
				continue
			n += 1
			for k: String in a.get("traits", {}):
				sum[k] = float(sum.get(k, 0.0)) + float(a.traits[k])
			for id2: String in a.get("personality", []):
				sum["~" + id2] = float(sum.get("~" + id2, 0.0)) + 1.0   # the share with each personality trait
		if n > 0:
			for k: String in sum:
				sum[k] = snappedf(float(sum[k]) / n, 0.01)
			out[place] = sum
	s.gossip_temper = out


## The listeners at "to" take the story: warmer (or colder) by how much they like it, and it may climb (or drop) a
## tier; an enemy's win is told with the doer as the villain.
func _listened(r: Dictionary, to: String, teller: String) -> void:
	if not _lore_on():
		return
	var lc := _lc()
	var like := liking(r, to, teller)
	r.heat = maxf(0.0, float(r.heat) * (1.0 + float(lc.get("warm", 0.3)) * like))
	var f := _side_of(r)
	var owner := w.factions.owner_of(to)
	r.villain = f != "" and owner != "" and lc.get("sides", {}).get("kinds", []).has(r.kind) and w.factions.hostile(f, owner)
	var at := float(lc.get("like_at", 0.3))
	if absf(like) >= at and w.rng.randf() < float(lc.get("tier_chance", 0.15)) * absf(like) and str(r.get("tale", "")) == "":
		_tier_move(r, 1 if like > 0.0 else -1)


# --- Step 3.2: nameless deeds, claims and impostors ---------------------------------------------

func _cc() -> Dictionary:
	return _cfg().get("claims", {})


## The places of a region (worked out once).
var _region_places := {}


func _places_in(reg: String) -> Array:
	if _region_places.is_empty():
		for id: String in w.map.places:
			var r := w.map.region_of(id)
			if not _region_places.has(r):
				_region_places[r] = []
			_region_places[r].append(id)
	return _region_places.get(reg, [])


## The rumours of one event in a region's talk.
func _region_rumours(reg: String, event_id: String) -> Array:
	var out := []
	for p: String in _places_in(reg):
		var talk: Dictionary = s.gossip.get(p, {})
		if talk.has(event_id):
			out.append(talk[event_id])
	return out


func _claims() -> void:
	var cc := _cc()
	var rng := w.rng
	# Impostors found out first (their claims are in s.false_claims).
	var still := []
	for fc: Dictionary in s.get("false_claims", []):
		var imp: Dictionary = s.agents.get(fc.by, {})
		var doer: Dictionary = s.agents.get(fc.doer, {})
		if imp.is_empty() or imp.get("state", "") == "dead":
			continue
		var chance := float(cc.get("expose", 0.04))
		if not doer.is_empty() and doer.get("state", "") != "dead" and w.map.region_of(str(doer.get("at", ""))) == fc.region:
			chance = maxf(chance, float(cc.get("expose_doer", 0.25)))
		if rng.randf() < chance:
			_expose(fc, imp, doer)
		else:
			still.append(fc)
	s.false_claims = still
	for id: String in s.agents.keys():
		var a: Dictionary = s.agents[id]
		if a.get("state", "") in ["dead", "faded"]:
			continue
		var reg := w.map.region_of(str(a.get("at", a.get("home", ""))))
		# The real doer is recognised where their deed is told without a name.
		if a.has("unclaimed") and float(a.unclaimed.get(reg, 0.0)) > 0.0:
			var c := float(cc.get("chance", 0.1)) * (1.0 + float(cc.get("boast", 1.0)) * w.personality.sum(a, "gossip", "boast"))
			if rng.randf() < c:
				claim(id, reg)
		# An impostor takes a nameless deed told here.
		var lure := w.personality.sum(a, "claim")
		if lure > 0.0 and rng.randf() < float(cc.get("impostor", 0.03)) * lure * (0.5 + float(a.traits.get("ambition", 0.5))):
			_false_claim(a, reg)


## The real doer claims what is told of them without a name in a region (also for the game: a witness, a player
## telling who it was). Returns how much renown came back.
func claim(agent_id: String, reg: String) -> float:
	var a: Dictionary = s.agents.get(agent_id, {})
	if a.is_empty() or not a.has("unclaimed") or not a.unclaimed.has(reg):
		return 0.0
	var got := float(a.unclaimed[reg])
	a.unclaimed.erase(reg)
	if not a.has("known"):
		a.known = {}
	a.known[reg] = maxf(float(a.known.get(reg, 0.0)), got)
	var first := -1
	for p: String in _places_in(reg):
		for r: Dictionary in s.gossip.get(p, {}).values():
			if str(r.get("who", "x")) == "" and (str(r.get("agent", "")) == agent_id or str(r.get("by", "")) == agent_id):
				r.who = agent_id
				if first < 0:
					first = int(r.id)
	deed_claimed.emit(agent_id, first, reg)
	if _cc().get("text", {}).has("claimed"):
		w.event("deed_claimed", str(a.get("at", "")), str(_cc().text.claimed) % [a.get("name", agent_id), reg], { "agent": agent_id, "about": first })
	return got


func _false_claim(a: Dictionary, reg: String) -> void:
	var kinds: Array = _cc().get("kinds", ["feat", "epithet"])
	var talk: Dictionary = s.gossip.get(str(a.get("at", "")), {})
	for r: Dictionary in talk.values():
		var doer := str(r.get("agent", ""))
		if str(r.get("who", "x")) != "" or doer == "" or doer == a.id or not kinds.has(r.kind) or str(r.get("tale", "")) != "":
			continue
		var key := str(r.id)
		for x: Dictionary in _region_rumours(reg, key):
			if str(x.get("who", "x")) == "":
				x.who = a.id
		var gain := float(_cc().get("fame", 3.0)) * (1 + int(r.get("tier", 0)))
		a.fame = float(a.fame) + gain
		if not s.has("false_claims"):
			s.false_claims = []
		s.false_claims_made = int(s.get("false_claims_made", 0)) + 1
		s.false_claims.append({ "by": a.id, "doer": doer, "event": key, "region": reg, "fame": gain, "day": w.day() })
		w.agents.remember(a, "claims the deed of %s as their own" % [r.get("text", key)])
		false_claim.emit(a.id, int(r.id), reg)
		return


func _expose(fc: Dictionary, imp: Dictionary, doer: Dictionary) -> void:
	imp.fame = maxf(0.0, float(imp.fame) - float(fc.fame) * 2.0)
	for x: Dictionary in _region_rumours(fc.region, fc.event):
		if str(x.get("who", "")) == fc.by:
			x.who = fc.doer   # the truth comes out
	if not doer.is_empty() and doer.has("unclaimed") and doer.unclaimed.has(fc.region):
		claim(fc.doer, fc.region)
	w.agents.remember(imp, "was found out as a false claimant")
	exposed.emit(fc.by, int(fc.event))
	if _cc().get("text", {}).has("exposed"):
		w.event("impostor_exposed", str(imp.get("at", "")), str(_cc().text.exposed) % [imp.get("name", fc.by), doer.get("name", fc.doer)],
			{ "agent": fc.doer, "by": fc.by, "about": int(fc.event) })


# --- Reading ----------------------------------------------------------------------------

func knows(place: String, event_id: int) -> bool:
	return s.get("gossip", {}).get(place, {}).has(str(event_id))


func rumour(place: String, event_id: int) -> Dictionary:
	return s.get("gossip", {}).get(place, {}).get(str(event_id), {})


## What people here talk about, newest first.
func talk_at(place: String) -> Array:
	var out: Array = s.get("gossip", {}).get(place, {}).values()
	out.sort_custom(func(a, b): return int(a.hour) > int(b.hour))
	return out


## The rumours that reached a place, as news (LifeWorld.news_at with gossip on): oldest first, within max age.
func news_at(place: String, max_age_days: float) -> Array:
	var out := []
	for r: Dictionary in s.get("gossip", {}).get(place, {}).values():
		if (int(s.hour) - int(r.hour)) / 24.0 <= max_age_days:
			out.append(r)
	out.sort_custom(func(a, b): return int(a.hour) < int(b.hour))
	return out


## The tales sung here, oldest event first.
func tales_at(place: String) -> Array:
	var out: Array = s.get("gossip", {}).get(place, {}).values().filter(func(r): return str(r.get("tale", "")) != "")
	out.sort_custom(func(a, b): return int(a.hour) < int(b.hour))
	return out


## The world's record of a tale: { id, kind, event_kind, place, first_sung, day, after_days, who, scale, places }.
func tale(event_id: int) -> Dictionary:
	return s.get("tales", {}).get(str(event_id), {})
