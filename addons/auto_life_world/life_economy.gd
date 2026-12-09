class_name LifeEconomy
extends LifeModule
## Goods, markets, workshops, seasons and prices.
##
## Each market (a town or village) keeps a stock of goods. Every day it:
##   1. produces (fields, fishing, forests: data "produce", scaled by the season),
##   2. runs workshops (recipes: inputs -> outputs, limited by what is in stock),
##   3. consumes (people eat and use things: data "consume", scaled by season and war),
##   4. re-prices every good.
## Price: a good is cheap when the stock is above what the town wants to keep (daily use * days_cover) and dear when
## below. Made goods never sell below what their inputs cost (a dear input makes everything made from it dear). Prices move only part of
## the way each day (rules.price_smoothing), so a shock takes days to show and days to settle.
##
## Goods move between markets two ways:
##   - background trade (ordinary porters, pack horses, coastal boats): every day, between markets within
##     rules.flow_reach days, goods flow from cheap to dear, more when the gap is bigger. A shipment takes the travel
##     time to arrive. It does NOT run between factions at war (embargo), past a lair or a fallen site on the way,
##     or over a closed link. So a cut supply spreads at travel speed, and dearer goods from further away fill in.
##   - named merchants (LifeAgents): real caravans with cargo that can be robbed, going where the profit is best.

const MIN_TARGET := 4.0


func setup() -> void:
	s.shipments = []
	s.markets = {}
	for id: String in data.get("markets", {}):
		var md: Dictionary = data.markets[id]
		var m := { "stock": {}, "price": {}, "shortage": {}, "incoming": {}, "made": {}, "history": {} }
		s.markets[id] = m
		for g: String in trades(id):
			m.stock[g] = 0.0
		for g: String in trades(id):
			# No starting stock given: start where the town is happy (its target), so prices start near normal.
			m.stock[g] = float(md.get("stock", {}).get(g, target_stock(id, g)))
		for g: String in trades(id):
			m.price[g] = target_price(id, g)


# --- Questions the rest of the world (and the game's UI) asks --------------------

func goods() -> Dictionary:
	return data.get("goods", {})


func base_price(g: String) -> float:
	return float(goods().get(g, {}).get("base", 1.0))


func has_market(place: String) -> bool:
	return s.markets.has(place)


var _trades_cache := {}


## Goods this market deals in (fixed by the data, so worked out once).
func trades(id: String) -> Array:
	if not _trades_cache.has(id):
		_trades_cache[id] = _trades(id)
	return _trades_cache[id]


func _trades(id: String) -> Array:
	var md: Dictionary = data.markets[id]
	var out := []
	for key in ["produce", "consume", "stock"]:
		for g: String in md.get(key, {}):
			if not out.has(g):
				out.append(g)
	for ws: Dictionary in md.get("workshops", []):
		for g: String in ws.get("in", {}).keys() + ws.get("out", {}).keys():
			if not out.has(g):
				out.append(g)
	for g: String in md.get("trades", []):
		if not out.has(g):
			out.append(g)
	return out


func price(place: String, g: String) -> float:
	return float(s.markets.get(place, {}).get("price", {}).get(g, 0.0))


func stock(place: String, g: String) -> float:
	return float(s.markets.get(place, {}).get("stock", {}).get(g, 0.0))


func add_stock(place: String, g: String, qty: float) -> void:
	var m: Dictionary = s.markets.get(place, {})
	if m.is_empty() or not m.stock.has(g):
		return
	m.stock[g] = maxf(0.0, float(m.stock[g]) + qty)


## daily_use and target_stock only change with the day (season, war, ruin), so they are worked out once per day
## per market and good (nested by place, then good).
var _use_cache := {}
var _target_cache := {}
var _use_day := -1


## Rules the price maths reads thousands of times a day, read once a day.
var _r_elastic := 0.7
var _r_min := 0.35
var _r_max := 5.0
var _r_markup := 1.25
var _base := {}
var _season := ""
var _r_smooth := 0.15
var _r_spike := 1.8
var _r_calm := 1.3
var _r_news := 30
var _r_keep := 80
var _r_cover := 10.0
var _r_overstock := 3.0


func loaded() -> void:
	_use_day = -1
	_pairs_version = -1


func _check_day() -> void:
	if _use_day != int(s.hour) / 24:
		_use_cache.clear()
		_target_cache.clear()
		_refugee_cache.clear()
		_war_cache.clear()
		_use_day = int(s.hour) / 24
		var ww := w
		_r_elastic = ww.rule("price_elasticity", 0.7)
		_r_min = ww.rule("price_min", 0.35)
		_r_max = ww.rule("price_max", 5.0)
		_r_markup = ww.rule("craft_markup", 1.25)
		_season = ww.season()
		_r_smooth = ww.rule("price_smoothing", 0.15)
		_r_spike = ww.rule("spike_ratio", 1.8)
		_r_calm = ww.rule("calm_ratio", 1.3)
		_r_news = int(ww.rule("price_news_days", 30))
		_r_keep = int(ww.rule("price_history_keep", 80))
		_r_cover = ww.rule("days_cover", 10.0)
		_r_overstock = ww.rule("overstock", 3.0)
		_base.clear()
		for g: String in data.get("goods", {}):
			_base[g] = float(data.goods[g].get("base", 1.0))


## How much of g this market goes through in a day (people + workshops).
func daily_use(place: String, g: String) -> float:
	_check_day()
	if not _use_cache.has(place):
		_use_cache[place] = {}
	var row: Dictionary = _use_cache[place]
	if not row.has(g):
		row[g] = _daily_use(place, g)
	return row[g]


## A ruined town works at a fraction, climbing back as it rebuilds; its neighbours take in refugees.
func _ruin_factor(place: String) -> float:
	var st: Dictionary = s.settlements.get(place, {})
	var until := int(st.get("ruined_until", -1))
	var day := int(s.hour) / 24
	if until <= day:
		return 1.0
	var from := int(st.get("ruined_from", day))
	return lerpf(0.2, 1.0, float(day - from) / maxf(1.0, float(until - from)))


var _refugee_cache := {}


func _refugees(place: String) -> float:
	_check_day()
	if _refugee_cache.has(place):
		return _refugee_cache[place]
	var extra := 0.0
	for near: Dictionary in w.map.within(place, w.rule("refugee_reach", 3.0)):
		if near.id != place and w.factions.is_ruined(near.id):
			extra += 0.25 * (1.0 - _ruin_factor(near.id))
	_refugee_cache[place] = 1.0 + extra
	return 1.0 + extra


func _daily_use(place: String, g: String) -> float:
	var md: Dictionary = data.markets[place]
	var use := float(md.get("consume", {}).get(g, 0.0)) * season_mult(g, "demand") * war_mult(place, g) * _ruin_factor(place) * _refugees(place)
	for ws: Dictionary in md.get("workshops", []):
		use += float(ws.get("in", {}).get(g, 0.0)) * float(ws.get("per_day", 1.0))
	return use


## What the market wants to keep on hand.
func target_stock(place: String, g: String) -> float:
	_check_day()
	if not _target_cache.has(place):
		_target_cache[place] = {}
	var row: Dictionary = _target_cache[place]
	if not row.has(g):
		# Per good first (a harvest crop is kept for a whole year), then per market, then the rule.
		var gd: Dictionary = data.goods.get(g, {})
		var cover := float(gd.days_cover) if gd.has("days_cover") else float(data.markets[place].get("days_cover", _r_cover))
		row[g] = maxf(MIN_TARGET, daily_use(place, g) * cover)
	return row[g]


## How much a merchant may buy here without leaving the town short.
func spare(place: String, g: String) -> float:
	var keep := 0.6 * target_stock(place, g) if daily_use(place, g) > 0.0 else 0.0
	return maxf(0.0, stock(place, g) - keep)


## How much more of g this market would take in before it's full (minus caravans already on the way).
func room(place: String, g: String) -> float:
	if daily_use(place, g) <= 0.0:
		return 0.0
	var m: Dictionary = s.markets[place]
	return maxf(0.0, target_stock(place, g) * 1.3 - stock(place, g) - float(m.incoming.get(g, 0.0)))


func season_mult(g: String, what: String) -> float:
	_check_day()
	var gd: Dictionary = data.goods.get(g, {})
	if not gd.has("seasons"):
		return 1.0
	return float(gd.seasons.get(_season, {}).get(what, 1.0))


var _war_cache := {}


## Towns whose owner is at war use more of the "war_goods" in data.rules.
func war_mult(place: String, g: String) -> float:
	_check_day()
	if not _war_cache.has(place):
		var owner := w.factions.owner_of(place)
		_war_cache[place] = owner != "" and w.factions.at_war(owner)
	if not _war_cache[place]:
		return 1.0
	return float(data.get("war_goods", {}).get(g, 1.0))


func target_price(place: String, g: String) -> float:
	_check_day()
	var m: Dictionary = s.markets[place]
	var base := float(_base.get(g, 1.0))
	var have_raw := float(m.stock.get(g, 0.0))
	# Nobody here uses it and nobody makes it: just a dealer's normal price, not a "shortage".
	if have_raw < 1.0 and daily_use(place, g) <= 0.0:
		return base
	var target := target_stock(place, g)
	var have := maxf(have_raw, target * 0.04)
	var p := base * clampf(pow(target / have, _r_elastic), _r_min, _r_max)
	# Makers don't sell under the cost of their inputs.
	var shops: Array = data.markets[place].get("workshops", [])
	for ws: Dictionary in shops:
		var outs: Dictionary = ws.get("out", {})
		if not outs.has(g):
			continue
		var out_qty := float(outs[g])
		if out_qty > 0.0:
			var cost := 0.0
			var ins: Dictionary = ws.get("in", {})
			for i: String in ins:
				cost += float(m.price.get(i, _base.get(i, 1.0))) * float(ins[i])
			p = maxf(p, cost / out_qty * _r_markup)
	return p


# --- The day ----------------------------------------------------------------------

func daily() -> void:
	_deliver()
	var record := w.day() % int(w.rule("price_history_every", 5)) == 0
	for id: String in s.markets:
		var md: Dictionary = data.markets[id]
		var m: Dictionary = s.markets[id]
		var owner_ok := not w.factions.is_occupied(id)
		var ruin_f := _ruin_factor(id)
		for g: String in md.get("produce", {}):
			var made := float(md.produce[g]) * season_mult(g, "produce") * (1.0 if owner_ok else 0.5) * ruin_f
			add_stock(id, g, made)
		_workshops(id, md, m)
		for g: String in trades(id):
			var want := float(md.get("consume", {}).get(g, 0.0)) * season_mult(g, "demand") * war_mult(id, g)
			var have := float(m.stock[g])
			m.shortage[g] = maxf(0.0, want - have)
			m.stock[g] = maxf(0.0, have - want) * (1.0 - float(goods().get(g, {}).get("spoil", 0.0)))
			# Far more than the town wants leaves the sim (sold off-map, hoarded, wasted), so gluts can't pile up forever.
			m.stock[g] = minf(float(m.stock[g]), target_stock(id, g) * _r_overstock)
		_reprice(id, m, record)
	_take_snapshot()
	_flows()


## Once a day: what each market can sell (spare) and would take in (room), shared by background trade and merchants
## so they don't each work it out again. Buying and shipping lower these numbers during the day.
var snap_spare := {}
var snap_room := {}


func _take_snapshot() -> void:
	snap_spare.clear()
	snap_room.clear()
	for id: String in s.markets:
		var sp := {}
		var rm := {}
		for g: String in s.markets[id].stock:
			var a := spare(id, g)
			if a >= 0.5:
				sp[g] = a
			var b := room(id, g)
			if b >= 0.5:
				rm[g] = b
		snap_spare[id] = sp
		snap_room[id] = rm


## Market pairs close enough for background trade (worked out once; closures are checked per shipment).
var _pairs: Array = []


func _flows() -> void:
	if _pairs.is_empty() or _pairs_version != w.map.version:
		_pairs.clear()
		_pairs_version = w.map.version
		var reach := w.rule("flow_reach", 8.0)
		for a: String in s.markets:
			for near: Dictionary in w.map.within(a, reach):
				if near.id != a and s.markets.has(near.id):
					var way := w.map.route(a, near.id)
					if not way.is_empty():
						_pairs.append([a, near.id, float(way.days), way.stops])
	var cap := w.rule("flow_per_pair", 6.0)
	var cost_day := w.rule("transport_per_day", 0.12)
	# Places ordinary traders won't pass today: lairs and fallen sites.
	var bad := {}
	for p: String in s.lairs:
		bad[p] = true
	for id: String in s.sites:
		if s.sites[id].state == "overrun":
			bad[w.sites.site_data(id).place] = true
	var besieged := {}
	for p: String in s.settlements:
		if s.settlements[p].get("besieged_by", "") != "":
			besieged[p] = true
	var enemies := {}
	for pair: Array in _pairs:
		var from: String = pair[0]
		var to: String = pair[1]
		var sells: Dictionary = snap_spare[from]
		var takes: Dictionary = snap_room[to]
		if sells.is_empty() or takes.is_empty() or besieged.has(from) or besieged.has(to):
			continue
		var oa := w.factions.owner_of(from)
		var ob := w.factions.owner_of(to)
		if oa != ob and oa != "" and ob != "":
			var key := oa + "|" + ob
			if not enemies.has(key):
				enemies[key] = w.factions.hostile(oa, ob)
			if enemies[key]:
				continue
		var stops: Array = pair[3]
		var blocked := false
		for i in range(1, stops.size() - 1):
			if bad.has(stops[i]):
				blocked = true
				break
		if blocked:
			continue
		var days: float = pair[2]
		var pf: Dictionary = s.markets[from].price
		var pt: Dictionary = s.markets[to].price
		for g: String in sells:
			if not takes.has(g):
				continue
			var gap := float(pt[g]) - float(pf[g]) - cost_day * days
			if gap <= 0.0:
				continue
			var qty := minf(minf(float(sells[g]), float(takes[g])), cap * clampf(gap / base_price(g), 0.0, 1.0) / (1.0 + days * 0.15))
			if qty < 0.5:
				continue
			sells[g] = float(sells[g]) - qty
			takes[g] = float(takes[g]) - qty
			add_stock(from, g, -qty)
			s.markets[to].incoming[g] = float(s.markets[to].incoming.get(g, 0.0)) + qty
			s.shipments.append({ "to": to, "good": g, "qty": qty, "day": w.day() + int(ceil(days)), "from": from, "left": w.day() })


var _pairs_version := -1


## A lair or a fallen site on the road (not at either end) stops ordinary traders.
func _blocked(stops: Array) -> bool:
	for i in range(1, stops.size() - 1):
		var p: String = stops[i]
		if s.lairs.has(p):
			return true
		for id: String in w.sites.sites_at(p):
			if s.sites[id].state == "overrun":
				return true
	return false


func _deliver() -> void:
	var keep := []
	for sh: Dictionary in s.shipments:
		if int(sh.day) > w.day():
			keep.append(sh)
			continue
		var m: Dictionary = s.markets[sh.to]
		m.incoming[sh.good] = maxf(0.0, float(m.incoming.get(sh.good, 0.0)) - float(sh.qty))
		add_stock(sh.to, sh.good, float(sh.qty))
		if sh.has("from"):
			w.gossip.traded(sh.from, sh.to, int(sh.left))
	s.shipments = keep


func _workshops(id: String, md: Dictionary, m: Dictionary) -> void:
	for ws: Dictionary in md.get("workshops", []):
		var batches := float(ws.get("per_day", 1.0))
		for i: String in ws.get("in", {}):
			batches = minf(batches, float(m.stock.get(i, 0.0)) / float(ws.in[i]))
		if batches <= 0.0:
			continue
		for i: String in ws.get("in", {}):
			m.stock[i] = float(m.stock[i]) - float(ws.in[i]) * batches
		for o: String in ws.get("out", {}):
			m.stock[o] = float(m.stock.get(o, 0.0)) + float(ws.out[o]) * batches
			m.made[o] = float(ws.out[o]) * batches


func _reprice(id: String, m: Dictionary, record: bool) -> void:
	_check_day()
	var k := _r_smooth
	var day := int(s.hour) / 24
	for g: String in m.price:
		var before := float(m.price[g])
		var after := before + (target_price(id, g) - before) * k
		m.price[g] = after
		if record:
			if not m.history.has(g):
				m.history[g] = []
			m.history[g].append([day, snappedf(after, 0.01)])
			if m.history[g].size() > _r_keep:
				m.history[g].pop_front()
		# Tell the world about big swings. Dear above spike_ratio; normal again only below calm_ratio (a gap, so a price
		# hovering near the line doesn't flip back and forth); and at most one such news per good and town every
		# price_news_days.
		var ratio := after / float(_base.get(g, 1.0))
		var key := "flag_" + g
		var was: String = m.get(key, "")
		var flag := was
		if was != "high" and ratio > _r_spike:
			flag = "high"
		elif was == "high" and ratio < _r_calm:
			flag = ""
		if flag != was:
			var last_key := "news_" + g
			if day - int(m.get(last_key, -9999)) < _r_news:
				continue
			m[key] = flag
			m[last_key] = day
			if flag == "high":
				w.event("price_high", id, "%s is dear in %s (%.1f, normal %.1f)" % [g, id, after, base_price(g)], { "good": g })
			else:
				w.event("price_normal", id, "%s is back to a normal price in %s" % [g, id], { "good": g })
