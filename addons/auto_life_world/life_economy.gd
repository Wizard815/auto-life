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
var _produce_cache := {}


## What a market makes a day: its own "produce", plus what its place's biome adds (data "biomes": { <biome>: { produce:
## { good: n } } }, for a world whose biomes say what the land gives: timber from forest, fish from the coast).
func produce_of(id: String) -> Dictionary:
	if _produce_cache.has(id):
		return _produce_cache[id]
	var md: Dictionary = data.markets.get(id, {})
	var own: Dictionary = md.get("produce", {})
	var add: Dictionary = data.get("biomes", {}).get(w.map.biome_of(id), {}).get("produce", {})
	if add.is_empty():
		_produce_cache[id] = own
		return own
	var out := own.duplicate()
	for g: String in add:
		out[g] = float(out.get(g, 0.0)) + float(add[g]) * float(data.get("settlements", {}).get(id, {}).get("size", 1.0))
	_produce_cache[id] = out
	return out


## Goods this market deals in (fixed by the data, so worked out once).
func trades(id: String) -> Array:
	if not _trades_cache.has(id):
		_trades_cache[id] = _trades(id)
	return _trades_cache[id]


func _trades(id: String) -> Array:
	var md: Dictionary = data.markets[id]
	var out := []
	for key in ["produce", "consume", "stock"]:
		for g: String in (produce_of(id) if key == "produce" else md.get(key, {})):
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
	_st.clear()
	_fill_gaps()


## A save made before the data gained a market or a good: give the new ones their starting state, as setup() would
## (else the daily market pass finds no stock for them). A save that fits its data is left exactly as it is.
func _fill_gaps() -> void:
	if not s.has("markets"):
		return
	for id: String in data.get("markets", {}):
		var md: Dictionary = data.markets[id]
		if not s.markets.has(id):
			s.markets[id] = { "stock": {}, "price": {}, "shortage": {}, "incoming": {}, "made": {}, "history": {} }
		var m: Dictionary = s.markets[id]
		for k: String in ["stock", "price", "shortage", "incoming", "made", "history"]:
			if not m.has(k):
				m[k] = {}
		for g: String in trades(id):
			if not m.stock.has(g):
				m.stock[g] = float(md.get("stock", {}).get(g, target_stock(id, g)))
			if not m.price.has(g):
				m.price[g] = target_price(id, g)


## Each market's fixed facts from the data, worked out once (the day's numbers are made from these in one pass per
## market instead of one lookup chain per good): its goods, and per good what people use a day, how fast it spoils,
## the days of stock kept, what each workshop uses of it a day, and the workshops that make it.
var _st := {}


func _static(id: String) -> Dictionary:
	if _st.has(id):
		return _st[id]
	var md: Dictionary = data.markets[id]
	var goods: Array = trades(id)
	var index := {}
	var consume: Array[float] = []
	var spoil: Array[float] = []
	var cover: Array[float] = []
	var cover_rule: Array[bool] = []
	var ws_terms: Array = []
	var makers: Array = []
	var shops: Array = md.get("workshops", [])
	var gdata: Dictionary = data.get("goods", {})
	for g: String in goods:
		index[g] = consume.size()
		consume.append(float(md.get("consume", {}).get(g, 0.0)))
		var gd: Dictionary = gdata.get(g, {})
		spoil.append(float(gd.get("spoil", 0.0)))
		var by_rule := not gd.has("days_cover") and not md.has("days_cover")
		cover_rule.append(by_rule)
		cover.append(0.0 if by_rule else (float(gd.days_cover) if gd.has("days_cover") else float(md.days_cover)))
		var terms: Array[float] = []
		var made_by := []
		for ws: Dictionary in shops:
			var x := float(ws.get("in", {}).get(g, 0.0)) * float(ws.get("per_day", 1.0))
			if x != 0.0:
				terms.append(x)   # adding 0.0 changes nothing, so only the workshops that use it
			var outs: Dictionary = ws.get("out", {})
			if outs.has(g) and float(outs[g]) > 0.0:
				made_by.append([float(outs[g]), ws.get("in", {})])
		ws_terms.append(terms)
		makers.append(made_by)
	_st[id] = { "goods": goods, "index": index, "consume": consume, "spoil": spoil, "cover": cover,
		"cover_rule": cover_rule, "ws_terms": ws_terms, "makers": makers }
	return _st[id]


## Today's use and target stock of every good of a market, in one pass (the same sums, in the same order, as
## _daily_use and target_stock would make one good at a time).
var _filled := {}


func _fill(id: String) -> void:
	_filled[id] = true
	var st := _static(id)
	if not _use_cache.has(id):
		_use_cache[id] = {}
	if not _target_cache.has(id):
		_target_cache[id] = {}
	var urow: Dictionary = _use_cache[id]
	var trow: Dictionary = _target_cache[id]
	var goods: Array = st.goods
	var consume: Array[float] = st.consume
	var cover: Array[float] = st.cover
	var cover_rule: Array[bool] = st.cover_rule
	var ws_terms: Array = st.ws_terms
	var ruin := _ruin_factor(id)
	var ref := _refugees(id)
	war_mult(id, "")   # fills _war_cache for this place
	var war: bool = _war_cache[id]
	var wg: Dictionary = data.get("war_goods", {})
	if not _sm_cache.has("demand"):
		_sm_cache["demand"] = {}
	var sdem: Dictionary = _sm_cache["demand"]
	for i in goods.size():
		var g: String = goods[i]
		if not urow.has(g):
			# consume * season_mult * war_mult * ruin * refugees, as _daily_use, with the calls written out
			var sm: float = sdem[g] if sdem.has(g) else season_mult(g, "demand")
			var use: float = consume[i] * sm * (float(wg.get(g, 1.0)) if war else 1.0) * ruin * ref
			for x: float in ws_terms[i]:
				use += x
			urow[g] = use
		if not trow.has(g):
			trow[g] = maxf(MIN_TARGET, float(urow[g]) * (_r_cover if cover_rule[i] else cover[i]))


func _check_day() -> void:
	if _use_day != int(s.hour) / 24:
		_use_cache.clear()
		_target_cache.clear()
		_refugee_cache.clear()
		_war_cache.clear()
		_filled.clear()
		_sm_cache.clear()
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
	if not _filled.has(place) and s.markets.has(place):
		_fill(place)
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
	if not _filled.has(place) and s.markets.has(place):
		_fill(place)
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


var _sm_cache := {}


func season_mult(g: String, what: String) -> float:
	_check_day()
	if not _sm_cache.has(what):
		_sm_cache[what] = {}
	var row: Dictionary = _sm_cache[what]
	if row.has(g):
		return row[g]
	var gd: Dictionary = data.goods.get(g, {})
	var v := float(gd.seasons.get(_season, {}).get(what, 1.0)) if gd.has("seasons") else 1.0
	row[g] = v
	return v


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
	var st := _static(place)
	var gi: int = st.index.get(g, -1)
	if gi < 0:
		return p
	for mk: Array in st.makers[gi]:
		var out_qty: float = mk[0]
		var cost := 0.0
		var ins: Dictionary = mk[1]
		for i: String in ins:
			cost += float(m.price.get(i, _base.get(i, 1.0))) * float(ins[i])
		p = maxf(p, cost / out_qty * _r_markup)
	return p


# --- The day ----------------------------------------------------------------------

func daily() -> void:
	_deliver()
	var rec_every := int(w.rule("price_history_every", 5))
	var record := w.day() % rec_every == 0
	var states_on := w.states.on()
	var detail_on := w.detail.on
	for id: String in s.markets:
		# Distance detail (docs/22): a market in a region far from every watcher works every few days, that many at once.
		var span := w.detail.span(id) if detail_on else 1
		if span == 0:
			continue
		var kd := float(span)
		var md: Dictionary = data.markets[id]
		var m: Dictionary = s.markets[id]
		var owner_ok := not w.factions.is_occupied(id)
		var ruin_f := _ruin_factor(id)
		var states_f := w.states.factor(id, "produce") if states_on else 1.0
		var prod := produce_of(id)
		for g: String in prod:
			var made := float(prod[g]) * season_mult(g, "produce") * (1.0 if owner_ok else 0.5) * ruin_f * w.weather.yield_of(id, g) * states_f
			add_stock(id, g, made if span == 1 else made * kd)
		_workshops(id, md, m, kd)
		var st := _static(id)
		var goods_here: Array = st.goods
		var consume: Array[float] = st.consume
		var spoil: Array[float] = st.spoil
		var stock_d: Dictionary = m.stock
		var short_d: Dictionary = m.shortage
		if not _filled.has(id):
			_fill(id)
		var trow: Dictionary = _target_cache[id]
		var war: bool = _war_cache[id]
		var wg: Dictionary = data.get("war_goods", {})
		var sdem: Dictionary = _sm_cache["demand"] if _sm_cache.has("demand") else {}
		var mid := {}
		for i in goods_here.size():
			var g: String = goods_here[i]
			var sm: float = sdem[g] if sdem.has(g) else season_mult(g, "demand")
			var want: float = consume[i] * sm * (float(wg.get(g, 1.0)) if war else 1.0)
			var have := float(stock_d[g])
			if span == 1:
				short_d[g] = maxf(0.0, want - have)
				# Far more than the town wants leaves the sim (sold off-map, hoarded, wasted), so gluts can't pile up forever.
				stock_d[g] = minf(maxf(0.0, have - want) * (1.0 - spoil[i]), float(trow[g]) * _r_overstock)
			else:
				short_d[g] = maxf(0.0, want * kd - have) / kd   # still a per-day shortage
				stock_d[g] = minf(maxf(0.0, have - want * kd) * pow(1.0 - spoil[i], kd), float(trow[g]) * _r_overstock)
				mid[g] = (have + float(stock_d[g])) * 0.5
		if span == 1:
			_reprice(id, m, record, 1)
		else:
			# Priced on the stock half-way through the stretch, not on what is left after eating several days at once
			# (which would price every far town at its emptiest).
			var after := {}
			for g: String in mid:
				after[g] = stock_d[g]
				stock_d[g] = mid[g]
			_reprice(id, m, span >= rec_every or w.day() % rec_every < span, span)
			for g: String in after:
				stock_d[g] = after[g]
			mid.clear()
	_take_snapshot()
	_flows()


## Once a day: what each market can sell (spare) and would take in (room), shared by background trade and merchants
## so they don't each work it out again. Buying and shipping lower these numbers during the day.
var snap_spare := {}
var snap_room := {}


func _take_snapshot() -> void:
	snap_spare.clear()
	snap_room.clear()
	_check_day()
	for id: String in s.markets:
		var sp := {}
		var rm := {}
		var m: Dictionary = s.markets[id]
		var stock_d: Dictionary = m.stock
		var inc: Dictionary = m.incoming
		if not _filled.has(id):
			_fill(id)
		var urow: Dictionary = _use_cache[id]
		var trow: Dictionary = _target_cache[id]
		for g: String in stock_d:
			if not urow.has(g):
				daily_use(id, g)
				target_stock(id, g)
			var use: float = urow[g]
			var target: float = trow[g]
			var have := float(stock_d[g])
			# The same sums as spare() and room().
			var a := maxf(0.0, have - (0.6 * target if use > 0.0 else 0.0))
			if a >= 0.5:
				sp[g] = a
			var b := 0.0 if use <= 0.0 else maxf(0.0, target * 1.3 - have - float(inc.get(g, 0.0)))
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
	var owners := {}
	var hidden_on := w.hidden.on()
	for id: String in s.markets:
		owners[id] = w.factions.owner_of(id)
	for pair: Array in _pairs:
		var from: String = pair[0]
		var to: String = pair[1]
		var sells: Dictionary = snap_spare[from]
		var takes: Dictionary = snap_room[to]
		if sells.is_empty() or takes.is_empty() or besieged.has(from) or besieged.has(to):
			continue
		if hidden_on and not w.hidden.trade_open(from, to):
			continue   # porters and carts don't know the way to a hidden place
		var oa: String = owners[from]
		var ob: String = owners[to]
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
			var qty := minf(minf(float(sells[g]), float(takes[g])), cap * clampf(gap / float(_base.get(g, 1.0)), 0.0, 1.0) / (1.0 + days * 0.15))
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


func _workshops(id: String, md: Dictionary, m: Dictionary, days := 1.0) -> void:
	for ws: Dictionary in md.get("workshops", []):
		var batches := float(ws.get("per_day", 1.0)) * days
		for i: String in ws.get("in", {}):
			batches = minf(batches, float(m.stock.get(i, 0.0)) / float(ws.in[i]))
		if batches <= 0.0:
			continue
		for i: String in ws.get("in", {}):
			m.stock[i] = float(m.stock[i]) - float(ws.in[i]) * batches
		for o: String in ws.get("out", {}):
			m.stock[o] = float(m.stock.get(o, 0.0)) + float(ws.out[o]) * batches
			m.made[o] = float(ws.out[o]) * batches


var _flag_keys := {}


func _reprice(id: String, m: Dictionary, record: bool, span := 1) -> void:
	_check_day()
	var k := _r_smooth if span == 1 else 1.0 - pow(1.0 - _r_smooth, float(span))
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
		if not _flag_keys.has(g):
			_flag_keys[g] = ["flag_" + g, "news_" + g]
		var keys: Array = _flag_keys[g]
		var key: String = keys[0]
		var was: String = m.get(key, "")
		var flag := was
		if was != "high" and ratio > _r_spike:
			flag = "high"
		elif was == "high" and ratio < _r_calm:
			flag = ""
		if flag != was:
			var last_key: String = keys[1]
			if day - int(m.get(last_key, -9999)) < _r_news:
				continue
			m[key] = flag
			m[last_key] = day
			if flag == "high":
				w.event("price_high", id, "%s is dear in %s (%.1f, normal %.1f)" % [g, id, after, base_price(g)], { "good": g })
			else:
				w.event("price_normal", id, "%s is back to a normal price in %s" % [g, id], { "good": g })
